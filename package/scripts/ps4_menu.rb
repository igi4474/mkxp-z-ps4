# mkxp-z PS4: in-game menu (preload script, works in XP / VX / VX Ace games).
# Touchpad click opens it and pauses the game. Settings:
#   /data/mkxp-z/settings.ini               screen, music/sound volume, FPS (all games)
#   /data/mkxp-z/settings/<game folder>.ini button layout (per game)
# Game folders are never written to.

module PS4Menu
  ROOT       = ENV['PICKER_ROOT'] || '/data/mkxp-z' # override only for PC tests
  GLOBAL_INI = ROOT + '/settings.ini'
  GAME_DIR   = ROOT + '/settings'

  SCREENS = [['fit_smooth', 'Fit (smooth)'], ['fit_sharp', 'Fit (sharp)'],
             ['integer', 'Integer scale'], ['stretch', 'Stretch']]
  LAYOUTS = [['cross', 'Cross confirm, Circle cancel'], ['circle', 'Circle confirm, Cross cancel']]
  DEFAULTS = { 'screen' => 'fit_smooth', 'music' => '100', 'sound' => '100', 'fps' => 'off',
               'buttons' => 'cross' }

  def self.log(s) System.puts("[menu] #{s}") rescue nil end

  def self.game_key
    File.basename(Dir.pwd).gsub(/[^\w.\- ]/, '_')
  end

  def self.read_ini(path)
    h = {}
    File.foreach(path) do |l|
      k, v = l.chomp.split('=', 2)
      h[k.strip] = v.strip if k && v
    end if File.file?(path)
    h
  rescue StandardError
    {}
  end

  def self.write_ini(path, h)
    File.open(path, 'w') { |f| h.each { |k, v| f.puts("#{k}=#{v}") } }
  rescue StandardError => e
    log("can't write #{path}: #{e.class}: #{e.message}")
  end

  def self.load_settings
    @s = DEFAULTS.dup
    @s.merge!(read_ini(GLOBAL_INI))
    g = read_ini("#{GAME_DIR}/#{game_key}.ini")
    @s['buttons'] = g['buttons'] if g['buttons']
  end

  def self.save_settings
    write_ini(GLOBAL_INI, @s.reject { |k, _| k == 'buttons' })
    Dir.mkdir(GAME_DIR) unless File.directory?(GAME_DIR)
    write_ini("#{GAME_DIR}/#{game_key}.ini", 'buttons' => @s['buttons'])
  rescue StandardError => e
    log("can't save settings: #{e.class}: #{e.message}")
  end

  def self.music() @s['music'].to_i end
  def self.sound() @s['sound'].to_i end

  def self.apply
    case @s['screen']
    when 'fit_sharp' then g_set(true, 0, false)
    when 'integer'   then g_set(true, 0, true)
    when 'stretch'   then g_set(false, 1, false)
    else                  g_set(true, 1, false)
    end
    Audio.bgm_set_volume(music) rescue nil
    if @s['buttons'] == 'circle'
      PS4.set_face_buttons(:B, :C, :A, :X)   # Cross, Circle, Square, Triangle
    else
      PS4.set_face_buttons(:C, :B, :A, :X)   # mkxp-z default
    end
    fps_visible(@s['fps'] == 'on')
  rescue StandardError => e
    log("apply: #{e.class}: #{e.message}")
  end

  def self.g_set(aspect, smooth, integer)
    Graphics.fixed_aspect_ratio = aspect
    Graphics.smooth_scaling = smooth
    Graphics.integer_scaling = integer
  end

  # ---------------------------------------------------------------- FPS counter
  def self.fps_visible(on)
    if on && !@fps
      @fps = Sprite.new
      @fps.bitmap = Bitmap.new(90, 22)
      @fps.z = 0x7ffffff0
      @fps_frames = 0
      @fps_t = clock
      fps_draw('-- FPS')
    elsif !on && @fps
      @fps.bitmap.dispose
      @fps.dispose
      @fps = nil
    end
  end

  def self.clock() Process.clock_gettime(Process::CLOCK_MONOTONIC) end

  def self.fps_draw(s)
    b = @fps.bitmap
    b.clear
    b.fill_rect(0, 0, b.width, b.height, Color.new(0, 0, 0, 140))
    b.font.size = 16
    b.font.color = Color.new(255, 255, 255)
    b.draw_text(0, 0, b.width - 6, b.height, s, 2)
  end

  def self.fps_tick
    return unless @fps
    @fps.x = Graphics.width - @fps.bitmap.width
    @fps_frames += 1
    t = clock
    return if t - @fps_t < 1.0
    fps_draw("#{(@fps_frames / (t - @fps_t)).round} FPS")
    @fps_frames = 0
    @fps_t = t
  end

  # ---------------------------------------------------------------- per frame
  def self.frame
    fps_tick
    open_menu if touchpad?
  rescue StandardError => e
    log("frame: #{e.class}: #{e.message}")
  end

  def self.touchpad?
    Input::Controller.triggerex?(:START) # the PS4 SDL driver reports a touchpad click as START
  rescue StandardError
    false
  end

  # ---------------------------------------------------------------- the menu
  def self.items
    [[:resume, 'Resume'],
     [:buttons, "Buttons: #{LAYOUTS.assoc(@s['buttons'])[1]}"],
     [:screen, "Screen: #{(SCREENS.assoc(@s['screen']) || SCREENS[0])[1]}"],
     [:music, "Music volume: #{music}%"],
     [:sound, "Sound volume: #{sound}%"],
     [:fps, "Show FPS: #{@s['fps'] == 'on' ? 'On' : 'Off'}"],
     [:list, 'Quit to game list'],
     [:quit, 'Quit mkxp-z']]
  end

  def self.open_menu
    log('open')
    w = Graphics.width
    h = Graphics.height
    @line = h >= 480 ? 30 : 26
    @fsize = h >= 480 ? 21 : 19
    @spr = Sprite.new
    @spr.bitmap = Bitmap.new(w, h)
    @spr.z = 0x7ffffff8
    @idx = 0
    @confirm = nil
    draw
    loop do
      Graphics.ps4menu_update
      Input.update
      fps_tick
      break if menu_input == :close
    end
    save_settings
    @spr.bitmap.dispose
    @spr.dispose
    @spr = nil
    log('close')
  end

  def self.menu_input
    if @confirm
      if Input.trigger?(Input::C)
        do_quit(@confirm)
      elsif Input.trigger?(Input::B) || touchpad?
        @confirm = nil
        draw
      end
      return nil
    end
    return :close if Input.trigger?(Input::B) || touchpad?
    n = items.size
    if Input.repeat?(Input::DOWN) then @idx = (@idx + 1) % n; draw
    elsif Input.repeat?(Input::UP) then @idx = (@idx - 1) % n; draw
    elsif Input.repeat?(Input::LEFT) then change(-1)
    elsif Input.repeat?(Input::RIGHT) then change(1)
    elsif Input.trigger?(Input::C)
      case items[@idx][0]
      when :resume then return :close
      when :list, :quit then @confirm = items[@idx][0]; draw
      else change(1)
      end
    end
    nil
  end

  def self.cycle(list, cur, d)
    keys = list.map(&:first)
    keys[((keys.index(cur) || 0) + d) % keys.size]
  end

  def self.change(d)
    case items[@idx][0]
    when :buttons then @s['buttons'] = cycle(LAYOUTS, @s['buttons'], d)
    when :screen then @s['screen'] = cycle(SCREENS, @s['screen'], d)
    when :music then @s['music'] = [[music + d * 10, 0].max, 100].min.to_s
    when :sound then @s['sound'] = [[sound + d * 10, 0].max, 100].min.to_s
    when :fps then @s['fps'] = @s['fps'] == 'on' ? 'off' : 'on'
    else return
    end
    apply
    draw
  end

  def self.do_quit(what)
    save_settings
    if what == :quit
      log('quit')
      PS4.quit
    end
    log('quit to game list')
    rc = PS4.relaunch # returns only on failure
    @confirm = nil
    @error = "Couldn't restart (error 0x#{(rc & 0xffffffff).to_s(16)}): use Quit mkxp-z."
    draw
  end

  def self.draw
    b = @spr.bitmap
    b.clear
    w = b.width
    h = b.height
    b.fill_rect(0, 0, w, h, Color.new(0, 0, 0, 150))
    list = items
    pw = [w - 40, 440].min
    ph = @line * (list.size + 3) + 24
    px = (w - pw) / 2
    py = [(h - ph) / 2, 4].max
    b.fill_rect(px - 2, py - 2, pw + 4, ph + 4, Color.new(150, 160, 190))
    b.fill_rect(px, py, pw, ph, Color.new(20, 24, 38, 245))
    b.font.size = @fsize + 3
    b.font.color = Color.new(255, 255, 255)
    b.draw_text(px, py + 8, pw, @line, 'Paused', 1)
    list.each_with_index do |(key, label), i|
      y = py + 12 + @line * (i + 1)
      b.fill_rect(px + 10, y, pw - 20, @line - 2, Color.new(70, 110, 200, 210)) if i == @idx
      b.font.size = @fsize
      b.font.color = key == :quit || key == :list ? Color.new(255, 190, 170) : Color.new(240, 240, 245)
      lbl = [:buttons, :screen, :music, :sound, :fps].include?(key) && i == @idx ? "< #{label} >" : label
      b.draw_text(px + 20, y, pw - 40, @line - 2, lbl, 1)
    end
    ok, back = @s['buttons'] == 'circle' ? %w[Circle Cross] : %w[Cross Circle]
    foot = if @confirm
             ["#{@confirm == :quit ? 'Quit mkxp-z' : 'Quit to the game list'}? Unsaved progress is lost.",
              "#{ok}: yes     #{back}: no"]
           elsif @error then [@error, '']
           else ["#{ok}: select     Left/Right: change", "#{back} or touchpad: resume"]
           end
    b.font.size = @fsize - 3
    b.font.color = @confirm || @error ? Color.new(255, 196, 90) : Color.new(170, 175, 190)
    foot.each_with_index do |l, i|
      b.draw_text(px + 10, py + ph - 2 * (@line - 6) - 8 + i * (@line - 6), pw - 20, @line - 6, l, 1)
    end
  end
end

# hooks ---------------------------------------------------------------------------------
class << Graphics
  alias_method :ps4menu_update, :update
  def update
    ps4menu_update
    PS4Menu.frame
  end
end

class << Audio
  # volumes from the menu: Sound for SE, Music for ME/BGS (BGM uses Audio.bgm_set_volume)
  [[:se_play, :sound], [:me_play, :music], [:bgs_play, :music]].each do |m, kind|
    next unless method_defined?(m)
    alias_method :"ps4menu_#{m}", m
    define_method(m) do |name, vol = 100, *rest|
      send(:"ps4menu_#{m}", name, (vol * PS4Menu.send(kind) / 100.0).round, *rest)
    end
  end
end

if defined?(PS4)
  PS4Menu.load_settings
  PS4Menu.apply
end
