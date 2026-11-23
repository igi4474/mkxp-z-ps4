# mkxp-z PS4 test game (RGSS3, no RTP needed). Every line it prints goes to klog as "<mkxp-z> | [testgame] ...".
# Part 1 runs checks for features that go through GL shaders / audio / files and shows the results.
# Part 2 is interactive: d-pad/left stick moves the square, Cross = sound, Circle = flash,
# Triangle = transition, hold L1+R1 for one second = quit.

def log(s)
  puts "[testgame] #{s}"
  $stdout.flush
end

$results = []
def check(name)
  yield
  $results << [name, true]
  log "PASS #{name}"
rescue Exception => e
  $results << [name, false]
  log "FAIL #{name}: #{e.class}: #{e.message} @ #{e.backtrace && e.backtrace.first}"
end

W = Graphics.width
H = Graphics.height
log "start: RUBY_VERSION=#{RUBY_VERSION} screen=#{W}x#{H} frame_rate=#{Graphics.frame_rate}"
log "platform: #{(System.platform rescue '?')} mkxp-z #{(System::VERSION rescue '?')}"

bg = Sprite.new
bg.bitmap = Bitmap.new(W, H)
bg.bitmap.gradient_fill_rect(0, 0, W, H, Color.new(20, 40, 120), Color.new(120, 20, 60), true)

title = Sprite.new
title.z = 10
title.bitmap = Bitmap.new(W, 48)
title.bitmap.font.size = 30
title.bitmap.font.bold = true
title.bitmap.draw_text(0, 4, W, 40, "mkxp-z on PS4", 1)

info = Sprite.new
info.z = 10
info.y = 48
info.bitmap = Bitmap.new(W, H - 48)

Graphics.update
log "first frame drawn"

# --- part 1: checks --------------------------------------------------------------------------
fx = Sprite.new
fx.z = 5
fx.x = W - 100
fx.y = 60
fx.bitmap = Bitmap.new(64, 64)
fx.bitmap.gradient_fill_rect(0, 0, 64, 64, Color.new(255, 0, 0), Color.new(0, 0, 255))

check("Bitmap#hue_change")   { fx.bitmap.hue_change(90) }
check("Bitmap#blur")         { fx.bitmap.blur }
check("Bitmap#radial_blur")  { fx.bitmap.radial_blur(20, 4) }
check("Bitmap#stretch_blt")  { b = Bitmap.new(32, 32); b.fill_rect(0, 0, 32, 32, Color.new(0, 255, 0)); fx.bitmap.stretch_blt(Rect.new(16, 16, 32, 32), b, b.rect, 160) }
check("Bitmap#get_pixel")    { c = fx.bitmap.get_pixel(1, 1); raise "alpha #{c.alpha}" unless c.alpha > 0 }
check("Font outline/shadow") { b = Bitmap.new(200, 32); b.font.outline = true; b.font.shadow = true; b.draw_text(0, 0, 200, 32, "Aa ÄÖÜ ß 日本") }
check("Bitmap#text_size")    { r = info.bitmap.text_size("Hello"); raise "width #{r.width}" unless r.width > 0 }
check("Sprite tone/color")   { fx.tone = Tone.new(40, -40, 0, 100); fx.color = Color.new(255, 255, 255, 40) }
check("Sprite zoom/angle")   { fx.zoom_x = 1.5; fx.zoom_y = 1.5; fx.angle = 15; fx.ox = 32; fx.oy = 32 }
check("Sprite wave")         { fx.wave_amp = 6; fx.wave_length = 60 }
check("Sprite flash")        { fx.flash(Color.new(255, 255, 255), 30) }
check("Sprite blend_type")   { s = Sprite.new; s.bitmap = Bitmap.new(8, 8); s.blend_type = 1; s.dispose }
check("Viewport tone")       { v = Viewport.new(0, 0, 100, 100); v.tone = Tone.new(0, 0, 0, 255); v.dispose }
check("Plane")               { $plane = Plane.new; $plane.bitmap = Bitmap.new(32, 32); $plane.bitmap.fill_rect(0, 0, 16, 16, Color.new(255, 255, 255, 40)); $plane.z = 1 }
check("Window")              { w = Window.new(0, 0, 200, 80); w.dispose }
check("Graphics.snap_to_bitmap") { b = Graphics.snap_to_bitmap; raise "size" unless b.width == W; b.dispose }
check("Graphics.transition") { Graphics.freeze; info.bitmap.fill_rect(0, 0, 10, 10, Color.new(0, 0, 0)); Graphics.transition(20) }
check("Graphics.brightness") { Graphics.brightness = 200; Graphics.update; Graphics.brightness = 255 }
check("save_data/load_data") { save_data({"ps4" => [1, 2.5, "x"]}, "ps4test.rvdata2"); raise "mismatch" unless load_data("ps4test.rvdata2")["ps4"] == [1, 2.5, "x"] }
check("Audio.se_play")       { Audio.se_play("Audio/SE/beep", 80, 100) }
check("Audio.bgm_play")      { Audio.bgm_play("Audio/BGM/tune", 60, 100) }
check("Marshal/Zlib")        { raise "zlib" unless Zlib::Inflate.inflate(Zlib::Deflate.deflate("abc" * 100)) == "abc" * 100 }

fails = $results.count { |r| !r[1] }
log "CHECKS DONE: #{$results.size - fails}/#{$results.size} passed"

def draw_info(bmp, lines)
  bmp.clear
  bmp.font.size = 16
  lines.each_with_index do |(text, color), i|
    bmp.font.color = color || Color.new(255, 255, 255)
    bmp.draw_text(12, i * 18, bmp.width - 24, 18, text)
  end
end

green = Color.new(120, 255, 120)
red = Color.new(255, 110, 110)
base_lines = []
$results.each_slice(2) do |pair|
  text = pair.map { |n, ok| "#{ok ? 'OK ' : 'FAIL'} #{n}" }.join("   |   ")
  base_lines << [text, pair.all? { |_, ok| ok } ? green : red]
end
base_lines << ["#{$results.size - fails}/#{$results.size} checks passed", fails == 0 ? green : red]

# --- part 2: interactive ---------------------------------------------------------------------
box = Sprite.new
box.z = 20
box.bitmap = Bitmap.new(40, 40)
box.bitmap.fill_rect(0, 0, 40, 40, Color.new(255, 220, 0))
box.bitmap.fill_rect(8, 8, 24, 24, Color.new(255, 140, 0))
box.ox = 20
box.oy = 20
box.x = W / 2
box.y = H - 40

buttons = { A: "Square", B: "Circle", C: "Cross", X: "Triangle", Y: "L3", Z: "R3", L: "L1", R: "R1" }
quit_hold = 0
last_status = nil
start = Time.now
frames = 0
loop do
  Graphics.update
  Input.update
  frames += 1
  $plane.ox += 1
  fx.angle = (fx.angle + 1) % 360
  fx.update

  case Input.dir8
  when 1 then box.x -= 3; box.y += 3
  when 2 then box.y += 4
  when 3 then box.x += 3; box.y += 3
  when 4 then box.x -= 4
  when 6 then box.x += 4
  when 7 then box.x -= 3; box.y -= 3
  when 8 then box.y -= 4
  when 9 then box.x += 3; box.y -= 3
  end
  box.x = [[box.x, 20].max, W - 20].min
  box.y = [[box.y, 68].max, H - 20].min
  box.update

  if Input.trigger?(:C)
    Audio.se_play("Audio/SE/beep", 80, 100)
    log "Cross pressed"
  end
  box.flash(Color.new(255, 255, 255), 20) if Input.trigger?(:B)
  if Input.trigger?(:X)
    Graphics.freeze
    box.x = W / 2
    box.y = H - 40
    Graphics.transition(30)
  end

  held = buttons.select { |k, _| Input.press?(k) }.values
  if Input.press?(:L) && Input.press?(:R)
    quit_hold += 1
    break if quit_hold >= 60
  else
    quit_hold = 0
  end

  if frames % 60 == 0
    fps = frames / (Time.now - start)
    log format("frame %d, %.1f fps", Graphics.frame_count, fps) if frames % 600 == 0
  end
  status = "dir8=#{Input.dir8} held: #{held.empty? ? '-' : held.join(' ')}"
  status_fps = frames % 30 == 0 ? format("  %.1f fps", frames / (Time.now - start)) : nil
  if status != last_status || status_fps
    @fps_text = status_fps if status_fps
    draw_info(info.bitmap, base_lines + [["", nil], [status, nil], ["Cross: sound  Circle: flash  Triangle: transition  hold L1+R1: quit#{@fps_text}", Color.new(200, 200, 255)]])
    last_status = status
  end
end

log "quit requested (L1+R1)"
Audio.bgm_stop
exit
