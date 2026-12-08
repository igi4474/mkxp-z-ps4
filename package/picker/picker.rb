# mkxp-z PS4: game picker. Runs as mkxp-z's customScript (RGSS3 mode, 960x540) when the app starts
# without a launch file (see src/ps4/ps4.h in the mkxp-z patches).
#
# Lists every RPG Maker XP/VX/VX Ace game in /data/mkxp-z/games/<folder>/ (plus the older single
# /data/mkxp-z/game/), sorted by last played. Starting one writes /data/mkxp-z/launch.json and
# restarts the app, which then runs that game.

module PickerScan
  ROOT    = ENV['PICKER_ROOT'] || '/data/mkxp-z' # override only for PC tests
  GAMES   = ROOT + '/games'
  LEGACY  = ROOT + '/game'
  RTP_DIR = ROOT + '/rtp'
  HISTORY = ROOT + '/picker-history.txt'
  LAUNCH  = ROOT + '/launch.json'

  Game = Struct.new(:path, :folder, :title, :name, :engine, :rgss, :rtps, :problem, :warning, :last)

  ENGINES = [ # [name, rgss version, archive, scripts file]
    ['VX Ace', 3, 'game.rgss3a', 'scripts.rvdata2'],
    ['VX',     2, 'game.rgss2a', 'scripts.rvdata'],
    ['XP',     1, 'game.rgssad', 'scripts.rxdata'],
  ]

  def self.to_utf8(bytes)
    s = bytes.dup.force_encoding('UTF-8')
    s = s.sub("﻿", '') if s.valid_encoding?
    return s if s.valid_encoding?
    bytes.dup.force_encoding('Shift_JIS').encode('UTF-8', invalid: :replace, undef: :replace, replace: '?')
  rescue StandardError
    bytes.dup.force_encoding('ASCII-8BIT').encode('UTF-8', invalid: :replace, undef: :replace, replace: '?')
  end

  # {"game" => {"title" => ..., ...}} with lower-case section and key names
  def self.read_ini(path)
    ini = {}
    section = ''
    to_utf8(File.binread(path)).each_line do |line|
      line = line.strip
      next if line.empty? || line.start_with?(';', '#')
      if line =~ /\A\[(.+)\]\z/
        section = $1.strip.downcase
      elsif (i = line.index('='))
        (ini[section] ||= {})[line[0, i].strip.downcase] = line[(i + 1)..-1].strip
      end
    end
    ini
  end

  # case-insensitive lookup of a file in a folder (the PS4 file system is case-sensitive)
  def self.find_ci(dir, name)
    Dir.entries(dir).find { |e| e.downcase == name }
  rescue StandardError
    nil
  end

  def self.history
    h = {}
    File.foreach(HISTORY) do |l|
      t, p = l.chomp.split("\t", 2)
      h[p] = t.to_i if p
    end if File.file?(HISTORY)
    h
  rescue StandardError
    {}
  end

  def self.save_history(path)
    h = history
    h[path] = Time.now.to_i
    File.open(HISTORY, 'w') { |f| h.each { |p, t| f.puts("#{t}\t#{p}") } }
  rescue StandardError => e
    System.puts("[picker] can't write history: #{e.class}: #{e.message}") if defined?(System)
  end

  def self.renderable?(s) # the bundled font has Latin/Greek/Cyrillic, no CJK
    s =~ /\A[ -ɏͰ-ӿ‐-‧]*\z/ ? true : false
  end

  def self.inspect_game(path, hist)
    folder = File.basename(path)
    g = Game.new(path, folder, nil, folder, nil, 0, [], nil, nil, hist[path])
    entries = (Dir.entries(path) rescue [])
    if entries.reject { |e| e.start_with?('.') }.empty?
      g.problem = 'Empty folder'
      return g
    end
    ini_name = entries.find { |e| e.downcase == 'game.ini' }
    ini = ini_name ? (read_ini(File.join(path, ini_name)) rescue {}) : {}
    sec = ini['game'] || {}
    g.title = sec['title'] unless sec['title'].to_s.empty?
    g.name = g.title if g.title && renderable?(g.title)

    data = find_ci(path, 'data')
    ENGINES.each do |name, rgss, archive, scripts|
      if entries.any? { |e| e.downcase == archive } ||
         (data && find_ci(File.join(path, data), scripts))
        g.engine, g.rgss = name, rgss
        break
      end
    end
    unless g.engine
      g.problem = ini_name ? 'No game data found (Game.rgss*a or Data/Scripts.*)' :
                             'Not an RPG Maker game (no Game.ini)'
      return g
    end

    names = g.rgss == 1 ? %w[rtp1 rtp2 rtp3].map { |k| sec[k] } : [sec['rtp']]
    names = names.compact.map(&:strip).reject(&:empty?)
    missing = []
    names.each do |n|
      dir = File.join(RTP_DIR, n)
      if File.directory?(dir) then g.rtps << dir else missing << n end
    end
    unless missing.empty?
      g.warning = "Uses RTP #{missing.join(', ')}, not found in #{RTP_DIR}/#{missing.first} " \
                  '(fine if the game includes all its graphics/sounds)'
    end
    g
  end

  def self.scan
    hist = history
    dirs = []
    dirs += Dir.entries(GAMES).reject { |e| e.start_with?('.') }.map { |e| File.join(GAMES, e) }
                .select { |p| File.directory?(p) } if File.directory?(GAMES)
    dirs << LEGACY if File.directory?(LEGACY)
    games = dirs.map { |p| inspect_game(p, hist) }
    games.sort_by { |g| [g.problem ? 1 : 0, -(g.last || 0), g.name.downcase] }
  end

  def self.json_str(s)
    '"' + s.to_s.gsub(/[\\"]/) { |c| "\\" + c }.gsub(/[\u0000-\u001f]/) { |c| format('\\u%04x', c.ord) } + '"'
  end

  def self.launch_json(g)
    j = "{\"gameFolder\": #{json_str(g.path)}, \"rgssVersion\": #{g.rgss}"
    j += ", \"RTP\": [#{g.rtps.map { |r| json_str(r) }.join(', ')}]" unless g.rtps.empty?
    j + '}'
  end

  def self.write_launch(g)
    File.open(LAUNCH, 'w') do |f|
      f.write(launch_json(g))
      f.flush
      f.fsync rescue nil
    end
  end
end

# ------------------------------------------------------------------------------------- UI
module Picker
  W = 960
  H = 540
  ROW_H = 62
  LIST_Y = 92
  VISIBLE = 6

  C_BG1   = Color.new(18, 22, 34)
  C_BG2   = Color.new(34, 40, 62)
  C_SEL   = Color.new(70, 110, 200, 200)
  C_TEXT  = Color.new(240, 240, 245)
  C_DIM   = Color.new(160, 165, 180)
  C_WARN  = Color.new(255, 196, 90)
  C_BAD   = Color.new(255, 110, 110)

  def self.run
    Graphics.frame_rate = 60
    @bg = Sprite.new
    @bg.bitmap = Bitmap.new(W, H)
    @bg.bitmap.gradient_fill_rect(0, 0, W, H, C_BG1, C_BG2, true)
    @fg = Sprite.new
    @fg.bitmap = Bitmap.new(W, H)
    @fg.z = 10
    @sel = 0
    @top = 0
    @mode = :list
    @msg = nil
    refresh
    loop do
      Graphics.update
      Input.update
      handle_input
    end
  end

  def self.refresh
    @games = PickerScan.scan
    @sel = [[@sel, @games.size - 1].min, 0].max
    System.puts("[picker] #{@games.size} folders found") if defined?(System)
    @games.each do |g|
      System.puts("[picker]   #{g.path}: #{g.engine || '-'} #{g.problem || g.warning || 'ok'}") if defined?(System)
    end
    draw
  end

  def self.handle_input
    case @mode
    when :list
      if @games.empty?
        refresh if Input.trigger?(Input::X)
        ask_quit if Input.trigger?(Input::B)
        return
      end
      old = @sel
      @sel = (@sel + 1) % @games.size if Input.repeat?(Input::DOWN)
      @sel = (@sel - 1) % @games.size if Input.repeat?(Input::UP)
      @sel = [@sel + VISIBLE, @games.size - 1].min if Input.repeat?(Input::RIGHT)
      @sel = [@sel - VISIBLE, 0].max if Input.repeat?(Input::LEFT)
      draw if @sel != old
      if Input.trigger?(Input::C) then start(@games[@sel])
      elsif Input.trigger?(Input::X) then refresh
      elsif Input.trigger?(Input::B) then ask_quit
      end
    when :quit
      if Input.trigger?(Input::C) then PS4.quit
      elsif Input.trigger?(Input::B) then @mode = :list; draw
      end
    when :message
      if Input.trigger?(Input::C) || Input.trigger?(Input::B)
        @mode = :list
        draw
      end
    when :stuck # relaunch failed: the launch file is written, the next app start runs the game
      PS4.quit if Input.trigger?(Input::C) || Input.trigger?(Input::B)
    end
  end

  def self.ask_quit
    @mode = :quit
    @msg = ['Quit mkxp-z?', 'Cross: quit     Circle: back']
    draw
  end

  def self.start(g)
    if g.problem
      @mode = :message
      @msg = ["Can't start #{g.name}", g.problem, 'Press Cross']
      draw
      return
    end
    PickerScan.save_history(g.path)
    begin
      PickerScan.write_launch(g)
    rescue StandardError => e
      @mode = :message
      @msg = ["Can't write #{PickerScan::LAUNCH}", "#{e.class}: #{e.message}", 'Press Cross']
      draw
      return
    end
    @mode = :starting
    @msg = ["Starting #{g.name} ...", '']
    draw
    3.times { Graphics.update }
    rc = PS4.relaunch # returns only if the restart failed
    @mode = :stuck
    @msg = ["Couldn't restart automatically (error 0x#{(rc & 0xffffffff).to_s(16)}).",
            "Close mkxp-z and open it again: #{g.name} will start.", 'Cross: close mkxp-z']
    draw
  end

  def self.text(b, x, y, w, h, s, color, size, align = 0)
    b.font.size = size
    b.font.color = color
    b.draw_text(x, y, w, h, s.to_s, align)
  end

  def self.fmt_time(t)
    Time.at(t).strftime('%Y-%m-%d %H:%M')
  end

  def self.draw
    b = @fg.bitmap
    b.clear
    text(b, 40, 22, 600, 40, 'mkxp-z', C_TEXT, 34)
    n = @games.count { |g| !g.problem }
    text(b, 0, 28, W - 40, 32, "#{n} game#{n == 1 ? '' : 's'}", C_DIM, 20, 2)
    b.fill_rect(40, 72, W - 80, 2, C_DIM)

    if @games.empty?
      ['No games found.', '',
       'Copy each game folder (the one with Game.ini) to',
       "#{PickerScan::GAMES}/<game name>/   over FTP.",
       '', 'RTPs (if a game needs one) go to', "#{PickerScan::RTP_DIR}/<RTP name>/  e.g. RPGVXAce"].each_with_index do |l, i|
        text(b, 60, 110 + i * 34, W - 120, 32, l, i == 0 ? C_TEXT : C_DIM, 22)
      end
    else
      @top = @sel if @sel < @top
      @top = @sel - VISIBLE + 1 if @sel >= @top + VISIBLE
      @games[@top, VISIBLE].each_with_index do |g, i|
        idx = @top + i
        y = LIST_Y + i * ROW_H
        b.fill_rect(40, y, W - 80, ROW_H - 6, C_SEL) if idx == @sel
        text(b, 56, y + 2, W - 260, 32, g.name, g.problem ? C_DIM : C_TEXT, 26)
        text(b, 0, y + 2, W - 56, 32, g.engine || '?', C_DIM, 20, 2)
        info = if g.problem then [g.problem, C_BAD]
               elsif g.warning then [g.warning, C_WARN]
               else [(g.last ? "Last played #{fmt_time(g.last)}" : 'Never played') +
                     (g.name != g.folder ? "   (#{g.folder})" : ''), C_DIM]
               end
        text(b, 56, y + 30, W - 112, 24, info[0], info[1], 17)
      end
      if @games.size > VISIBLE
        text(b, 0, LIST_Y + VISIBLE * ROW_H, W - 40, 22, "#{@sel + 1} / #{@games.size}", C_DIM, 17, 2)
      end
    end

    b.fill_rect(40, H - 52, W - 80, 2, C_DIM)
    text(b, 40, H - 46, W - 80, 32, 'Cross: start     Circle: quit     Triangle: refresh     Left/Right: page',
         C_DIM, 19, 1)

    if @msg && @mode != :list
      bw = 720
      bh = 40 + @msg.size * 34
      bx = (W - bw) / 2
      by = (H - bh) / 2
      b.fill_rect(bx - 2, by - 2, bw + 4, bh + 4, C_DIM)
      b.fill_rect(bx, by, bw, bh, C_BG1)
      @msg.each_with_index do |l, i|
        text(b, bx + 20, by + 20 + i * 34, bw - 40, 32, l, i == 0 ? C_TEXT : C_DIM, i == 0 ? 24 : 20, 1)
      end
    end
  end
end

Picker.run if defined?(Graphics) && defined?(PS4)
