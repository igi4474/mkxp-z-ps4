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
  FPS_POS = [['off', 'Off'], ['tl', 'Top left'], ['tr', 'Top right'], ['bl', 'Bottom left'],
             ['br', 'Bottom right']]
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
    @s['fps'] = 'tl' if @s['fps'] == 'on'
    fps_visible(@s['fps'] != 'off')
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
      @fps.bitmap = Bitmap.new(104, 34)
      @fps.z = 0x7ffffff0
      @fps_frames = 0
      @fps_t = clock
      fps_draw('--')
    elsif !on && @fps
      @fps.bitmap.dispose
      @fps.dispose
      @fps = nil
    end
  end

  def self.clock() Process.clock_gettime(Process::CLOCK_MONOTONIC) end

  def self.fps_draw(n)
    b = @fps.bitmap
    b.clear
    b.fill_rect(2, 0, b.width - 4, b.height, Color.new(0, 0, 0, 200)) # rounded-ish dark plate
    b.fill_rect(0, 2, b.width, b.height - 4, Color.new(0, 0, 0, 200))
    b.font.bold = true
    b.font.size = 24
    v = n.to_i
    b.font.color = v >= 55 || n == '--' ? Color.new(140, 255, 150) : v >= 30 ? Color.new(255, 220, 90) : Color.new(255, 110, 110)
    b.draw_text(0, 0, 58, b.height, n.to_s, 2)
    b.font.size = 16
    b.font.color = Color.new(230, 230, 230)
    b.draw_text(62, 2, 40, b.height, 'FPS', 0)
    b.font.bold = false
  end

  def self.fps_tick
    return unless @fps
    m = 6
    @fps.x = %w[tl bl].include?(@s['fps']) ? m : Graphics.width - @fps.bitmap.width - m
    @fps.y = %w[tl tr].include?(@s['fps']) ? m : Graphics.height - @fps.bitmap.height - m
    @fps_frames += 1
    t = clock
    return if t - @fps_t < 0.5
    fps_draw((@fps_frames / (t - @fps_t)).round)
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
     [:fps, "FPS counter: #{(FPS_POS.assoc(@s['fps']) || FPS_POS[0])[1]}"],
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
    when :fps then @s['fps'] = cycle(FPS_POS, @s['fps'], d)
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

  # ---------------------------------------------------------------- drawing (same style as the picker)
  C_PANEL  = Color.new(24, 26, 46, 240)
  C_SHADOW = Color.new(0, 0, 0, 120)
  C_ACCENT = Color.new(120, 160, 255)
  C_SEL    = Color.new(90, 125, 230, 230)
  C_TEXT   = Color.new(244, 244, 250)
  C_DIM    = Color.new(165, 170, 192)
  C_WARN   = Color.new(255, 196, 90)
  C_QUIT   = Color.new(255, 170, 150)
  GLYPH_C  = { cross: Color.new(120, 150, 255), circle: Color.new(255, 100, 110), dpad: Color.new(165, 170, 192),
               pad: Color.new(165, 170, 192) }

  def self.round_rect(b, x, y, w, h, color, r = 8)
    b.fill_rect(x + r, y, w - 2 * r, h, color)
    b.fill_rect(x, y + r, r, h - 2 * r, color)
    b.fill_rect(x + w - r, y + r, r, h - 2 * r, color)
    r.times do |i|
      dy = r - i - 0.5
      dx = (r - Math.sqrt([r * r - dy * dy, 0].max)).round
      [y + i, y + h - 1 - i].each do |yy|
        b.fill_rect(x + dx, yy, r - dx, 1, color)
        b.fill_rect(x + w - r, yy, r - dx, 1, color)
      end
    end
  end

  def self.glyph(b, kind, cx, cy)
    c = GLYPH_C[kind]
    case kind
    when :cross
      (-5..5).each { |i| b.fill_rect(cx + i - 1, cy + i - 1, 3, 3, c); b.fill_rect(cx + i - 1, cy - i - 1, 3, 3, c) }
    when :circle
      (-7..7).each do |dy|
        o = Math.sqrt(49 - dy * dy).round
        n = dy.abs < 4 ? Math.sqrt(16 - dy * dy).round : -1
        if n < 0 then b.fill_rect(cx - o, cy + dy, 2 * o + 1, 1, c)
        else b.fill_rect(cx - o, cy + dy, o - n, 1, c); b.fill_rect(cx + n + 1, cy + dy, o - n, 1, c)
        end
      end
    when :dpad
      b.fill_rect(cx - 2, cy - 7, 5, 15, c); b.fill_rect(cx - 7, cy - 2, 15, 5, c)
    when :pad # touchpad: rounded bar
      round_rect(b, cx - 9, cy - 5, 19, 11, c, 3)
    end
  end

  # one row of [[glyph, label], ...] centred in the panel
  def self.hints(b, list, px, pw, y, color)
    b.font.size = @fsize - 3
    b.font.bold = false
    widths = list.map { |g, l| (g ? 22 : 0) + b.text_size(l).width + 22 }
    x = px + (pw - widths.sum + 22) / 2
    list.each_with_index do |(g, l), i|
      if g
        glyph(b, g, x + 8, y + (@line - 6) / 2)
        x += 22
      end
      b.font.color = color
      b.draw_text(x, y, widths[i], @line - 6, l, 0)
      x += widths[i] - (g ? 22 : 0)
    end
  end

  def self.draw
    b = @spr.bitmap
    b.clear
    w = b.width
    h = b.height
    b.fill_rect(0, 0, w, h, Color.new(0, 0, 0, 140))
    list = items
    pw = [w - 40, 460].min
    ph = @line * (list.size + 3) + 30
    px = (w - pw) / 2
    py = [(h - ph) / 2, 4].max
    round_rect(b, px + 4, py + 6, pw, ph, C_SHADOW, 12)
    round_rect(b, px, py, pw, ph, C_PANEL, 12)
    round_rect(b, px, py, pw, 5, C_ACCENT, 2)
    b.font.bold = true
    b.font.size = @fsize + 4
    b.font.color = C_TEXT
    b.draw_text(px, py + 10, pw, @line, 'Paused', 1)
    b.font.bold = false
    list.each_with_index do |(key, label), i|
      y = py + 16 + @line * (i + 1)
      round_rect(b, px + 14, y, pw - 28, @line - 2, C_SEL, 6) if i == @idx
      b.font.size = @fsize
      b.font.color = key == :quit || key == :list ? C_QUIT : C_TEXT
      lbl = [:buttons, :screen, :music, :sound, :fps].include?(key) && i == @idx ? "<   #{label}   >" : label
      b.draw_text(px + 20, y, pw - 40, @line - 2, lbl, 1)
    end
    ok, back = @s['buttons'] == 'circle' ? [:circle, :cross] : [:cross, :circle]
    fy = py + ph - 2 * (@line - 6) - 10
    b.fill_rect(px + 20, fy - 8, pw - 40, 1, Color.new(62, 66, 96, 240)) # opaque: fill_rect replaces pixels
    if @confirm
      b.font.size = @fsize - 3
      b.font.color = C_WARN
      b.draw_text(px + 10, fy, pw - 20, @line - 6,
                  "#{@confirm == :quit ? 'Quit mkxp-z' : 'Quit to the game list'}? Unsaved progress is lost.", 1)
      hints(b, [[ok, 'Yes'], [back, 'No']], px, pw, fy + @line - 6, C_TEXT)
    elsif @error
      b.font.size = @fsize - 3
      b.font.color = C_WARN
      b.draw_text(px + 10, fy, pw - 20, @line - 6, @error, 1)
    else
      hints(b, [[ok, 'Select'], [:dpad, 'Change']], px, pw, fy, C_DIM)
      hints(b, [[back, 'Resume'], [:pad, 'Resume']], px, pw, fy + @line - 6, C_DIM)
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
