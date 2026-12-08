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
    g.name = g.title if g.title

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
      g.warning = "RTP #{missing.join(', ')} not in #{RTP_DIR}/ (only needed if the game lacks its own files)"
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
  W = 960   # half of 1080p: scales 2x exactly
  H = 540
  LIST_X = 48
  LIST_Y = 104
  ROW_H = 66
  ROW_GAP = 8
  VISIBLE = 5
  FONTS = ['WenQuanYi Micro Hei', 'Liberation Sans'] # picker/Fonts/wqymicrohei.ttf has CJK

  C_BG_TOP  = Color.new(14, 18, 32)
  C_BG_BOT  = Color.new(38, 30, 70)
  C_CARD    = Color.new(255, 255, 255, 18)
  C_CARD_HI = Color.new(255, 255, 255, 46)
  C_LINE    = Color.new(255, 255, 255, 40)
  C_TEXT    = Color.new(244, 244, 250)
  C_DIM     = Color.new(165, 170, 192)
  C_WARN    = Color.new(255, 196, 90)
  C_BAD     = Color.new(255, 112, 112)
  C_ACCENT  = Color.new(120, 160, 255)
  C_SHADOW  = Color.new(0, 0, 0, 110)
  ENGINE_COLORS = { 'XP' => Color.new(230, 140, 60), 'VX' => Color.new(80, 180, 110),
                    'VX Ace' => Color.new(90, 140, 240) }
  # DualShock face-button colours
  C_CROSS = Color.new(120, 150, 255); C_CIRCLE = Color.new(255, 100, 110)
  C_TRI   = Color.new(80, 210, 160)

  def self.run
    Graphics.resize_screen(W, H)
    Graphics.frame_rate = 60
    Font.default_name = FONTS
    Font.default_outline = false rescue nil
    Font.default_shadow = false rescue nil
    # fill_rect REPLACES pixels (no blending), so each translucent layer is its own sprite
    @bg = Sprite.new
    @bg.bitmap = Bitmap.new(W, H)
    @bg.bitmap.gradient_fill_rect(0, 0, W, H, C_BG_TOP, C_BG_BOT, true)
    @deco = Sprite.new
    @deco.bitmap = Bitmap.new(W, H)
    @deco.z = 5
    draw_decoration(@deco.bitmap)
    @fg = Sprite.new
    @fg.bitmap = Bitmap.new(W, H)
    @fg.z = 10
    @dlg = Sprite.new
    @dlg.bitmap = Bitmap.new(W, H)
    @dlg.z = 20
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
    @msg = { title: 'Quit mkxp-z?', lines: [], buttons: [[:cross, 'Quit'], [:circle, 'Back']] }
    draw
  end

  def self.start(g)
    if g.problem
      @mode = :message
      @msg = { title: "Can't start #{g.name}", lines: [[g.problem, C_BAD]], buttons: [[:cross, 'OK']] }
      draw
      return
    end
    PickerScan.save_history(g.path)
    begin
      PickerScan.write_launch(g)
    rescue StandardError => e
      @mode = :message
      @msg = { title: "Can't write #{PickerScan::LAUNCH}", lines: [["#{e.class}: #{e.message}", C_BAD]],
               buttons: [[:cross, 'OK']] }
      draw
      return
    end
    @mode = :starting
    @msg = { title: 'Starting', lines: [[g.name, C_TEXT], ["#{g.engine}  -  loading can take a minute", C_DIM]],
             buttons: [] }
    draw
    3.times { Graphics.update }
    rc = PS4.relaunch # returns only if the restart failed
    @mode = :stuck
    @msg = { title: "Couldn't restart automatically",
             lines: [["Error 0x#{(rc & 0xffffffff).to_s(16)}", C_DIM],
                     ["Close mkxp-z and open it again: #{g.name} will start.", C_TEXT]],
             buttons: [[:cross, 'Close mkxp-z']] }
    draw
  end

  # ---------------------------------------------------------------- drawing helpers
  def self.text(b, x, y, w, h, s, color, size, align = 0, bold = false)
    b.font.size = size
    b.font.bold = bold
    b.font.color = color
    b.draw_text(x, y, w, h, s.to_s, align)
  end

  def self.round_rect(b, x, y, w, h, color, r = 8)
    b.fill_rect(x + r, y, w - 2 * r, h, color)
    b.fill_rect(x, y + r, r, h - 2 * r, color)
    b.fill_rect(x + w - r, y + r, r, h - 2 * r, color)
    r.times do |i| # rounded corners, one row of each at a time
      dy = r - i - 0.5
      dx = (r - Math.sqrt([r * r - dy * dy, 0].max)).round
      b.fill_rect(x + dx, y + i, r - dx, 1, color)
      b.fill_rect(x + w - r, y + i, r - dx, 1, color)
      b.fill_rect(x + dx, y + h - 1 - i, r - dx, 1, color)
      b.fill_rect(x + w - r, y + h - 1 - i, r - dx, 1, color)
    end
  end

  # filled circle (or ring, with hole > 0), one fill_rect per row span
  def self.disc(b, cx, cy, rad, color, hole = 0)
    (-rad..rad).each do |dy|
      outer = Math.sqrt(rad * rad - dy * dy).round
      inner = dy.abs < hole ? Math.sqrt(hole * hole - dy * dy).round : -1
      if inner < 0
        b.fill_rect(cx - outer, cy + dy, outer * 2 + 1, 1, color)
      else
        b.fill_rect(cx - outer, cy + dy, outer - inner, 1, color)
        b.fill_rect(cx + inner + 1, cy + dy, outer - inner, 1, color)
      end
    end
  end

  # DualShock glyphs, ~20 px
  def self.glyph(b, kind, cx, cy)
    case kind
    when :cross
      (-6..6).each do |i|
        b.fill_rect(cx + i - 1, cy + i - 1, 3, 3, C_CROSS)
        b.fill_rect(cx + i - 1, cy - i - 1, 3, 3, C_CROSS)
      end
    when :circle then disc(b, cx, cy, 8, C_CIRCLE, 5)
    when :triangle
      (0..12).each do |i|
        half = (i * 0.55).round
        if i >= 11 then b.fill_rect(cx - half, cy - 6 + i, half * 2 + 1, 1, C_TRI)
        else
          b.fill_rect(cx - half - 1, cy - 6 + i, 3, 1, C_TRI)
          b.fill_rect(cx + half - 1, cy - 6 + i, 3, 1, C_TRI)
        end
      end
    when :dpad
      b.fill_rect(cx - 3, cy - 9, 7, 19, C_DIM)
      b.fill_rect(cx - 9, cy - 3, 19, 7, C_DIM)
    end
  end

  # [[kind, label], ...] centered at y
  def self.hints(b, list, y)
    b.font.size = 19
    widths = list.map { |_, l| 26 + b.text_size(l).width + 28 }
    x = (W - widths.sum + 28) / 2
    list.each_with_index do |(kind, label), i|
      glyph(b, kind, x + 10, y + 12)
      text(b, x + 26, y, widths[i], 24, label, C_DIM, 19)
      x += widths[i]
    end
  end

  def self.draw_decoration(b)
    # soft radial glows: concentric discs, each smaller one a bit more opaque
    [[790, 70, 260, [120, 130, 255]], [120, 500, 300, [255, 110, 190]]].each do |cx, cy, r, (cr, cg, cb)|
      16.times { |k| disc(b, cx, cy, r - k * r / 16, Color.new(cr, cg, cb, 2 + k)) }
    end
    b.fill_rect(0, 86, W, 1, C_LINE)
    b.fill_rect(0, H - 54, W, 1, C_LINE)
  end

  def self.fmt_time(t)
    Time.at(t).strftime('%Y-%m-%d %H:%M')
  end

  def self.draw
    b = @fg.bitmap
    b.clear
    # header
    text(b, LIST_X, 20, 300, 48, 'mkxp-z', C_TEXT, 40, 0, true)
    text(b, LIST_X + 150, 36, 300, 28, 'for PS4', C_ACCENT, 20)
    n = @games.count { |g| !g.problem }
    text(b, 0, 34, W - LIST_X, 28, "#{n} game#{n == 1 ? '' : 's'}", C_DIM, 20, 2)

    if @games.empty?
      round_rect(b, LIST_X, LIST_Y + 10, W - 2 * LIST_X, 300, C_CARD, 12)
      text(b, LIST_X + 30, LIST_Y + 34, 600, 36, 'No games yet', C_TEXT, 28, 0, true)
      ['Copy each game folder (the one with Game.ini) over FTP to',
       "      #{PickerScan::GAMES}/<game name>/",
       'Games that need an RTP: put it in',
       "      #{PickerScan::RTP_DIR}/<RTP name>/   (e.g. RPGVXAce)",
       'Then press Triangle to refresh.'].each_with_index do |l, i|
        text(b, LIST_X + 30, LIST_Y + 86 + i * 40, W - 2 * LIST_X - 60, 32, l, i.odd? ? C_TEXT : C_DIM, 21)
      end
    else
      @top = @sel if @sel < @top
      @top = @sel - VISIBLE + 1 if @sel >= @top + VISIBLE
      cw = W - 2 * LIST_X - 16
      @games[@top, VISIBLE].each_with_index do |g, i|
        idx = @top + i
        y = LIST_Y + i * (ROW_H + ROW_GAP)
        sel = idx == @sel
        ec = ENGINE_COLORS[g.engine] || C_DIM
        round_rect(b, LIST_X + 3, y + 4, cw, ROW_H, C_SHADOW, 10) if sel
        round_rect(b, LIST_X, y, cw, ROW_H, sel ? C_CARD_HI : C_CARD, 10)
        round_rect(b, LIST_X, y, 6, ROW_H, sel ? ec : Color.new(ec.red, ec.green, ec.blue, 90), 3)
        title_c = g.problem ? C_DIM : C_TEXT
        text(b, LIST_X + 24, y + 6, cw - 190, 32, g.name, title_c, 25, 0, sel)
        if g.engine
          b.font.size = 16
          bw = b.text_size(g.engine).width + 22
          round_rect(b, LIST_X + cw - bw - 16, y + 12, bw, 24, Color.new(ec.red, ec.green, ec.blue, 200), 12)
          text(b, LIST_X + cw - bw - 16, y + 12, bw, 24, g.engine, Color.new(255, 255, 255), 16, 1, true)
        end
        info = if g.problem then [g.problem, C_BAD]
               elsif g.warning then [g.warning, C_WARN]
               else [g.last ? "Last played #{fmt_time(g.last)}" : 'Never played', C_DIM]
               end
        sub = info[0]
        sub += "    -    #{g.folder}" if !g.problem && !g.warning && g.name != g.folder
        text(b, LIST_X + 24, y + 38, cw - 40, 22, sub, info[1], 16)
      end
      if @games.size > VISIBLE # scroll bar
        track = VISIBLE * (ROW_H + ROW_GAP) - ROW_GAP
        bx = W - LIST_X + 2
        b.fill_rect(bx, LIST_Y, 4, track, C_LINE)
        th = [track * VISIBLE / @games.size, 24].max
        ty = LIST_Y + (track - th) * @top / [@games.size - VISIBLE, 1].max
        b.fill_rect(bx, ty, 4, th, C_ACCENT)
      end
    end

    hints(b, [[:cross, 'Start'], [:circle, 'Quit'], [:triangle, 'Refresh'], [:dpad, 'Choose']], H - 40)
    @dlg.bitmap.clear
    draw_dialog(@dlg.bitmap) if @msg && @mode != :list
  end

  def self.draw_dialog(b)
    b.fill_rect(0, 0, W, H, Color.new(0, 0, 0, 120))
    lines = @msg[:lines]
    bw = 640
    bh = 86 + lines.size * 34 + (@msg[:buttons].empty? ? 0 : 48)
    bx = (W - bw) / 2
    by = (H - bh) / 2
    round_rect(b, bx + 4, by + 6, bw, bh, C_SHADOW, 14)
    round_rect(b, bx, by, bw, bh, Color.new(30, 32, 56), 14)
    round_rect(b, bx, by, bw, 6, C_ACCENT, 3)
    text(b, bx + 24, by + 24, bw - 48, 36, @msg[:title], C_TEXT, 27, 1, true)
    lines.each_with_index do |(l, c), i|
      text(b, bx + 24, by + 70 + i * 34, bw - 48, 30, l, c, 21, 1)
    end
    return if @msg[:buttons].empty?
    saved = b.font.size
    yy = by + bh - 44
    b.font.size = 19
    widths = @msg[:buttons].map { |_, l| 26 + b.text_size(l).width + 28 }
    x = bx + (bw - widths.sum + 28) / 2
    @msg[:buttons].each_with_index do |(kind, label), i|
      glyph(b, kind, x + 10, yy + 12)
      text(b, x + 26, yy, widths[i], 24, label, C_TEXT, 19)
      x += widths[i]
    end
    b.font.size = saved
  end
end

Picker.run if defined?(Graphics) && defined?(PS4)
