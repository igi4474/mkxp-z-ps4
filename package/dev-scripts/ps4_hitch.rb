# mkxp-z PS4: TEMPORARY frame-hitch probe (session 5). Logs frames > 50 ms with the GC share,
# plus a summary every 600 frames. Remove once hitches are understood.
module PS4Hitch
  @last = nil
  @gc_time = GC.stat(:time) rescue 0
  @gc_count = GC.count
  @major = GC.stat(:major_gc_count)
  @frames = 0
  # debug: /data/mkxp-z/debug-gc-stress -> MINOR GC every 30 frames (~0.5 s): exercises the
  # generational/write-barrier paths (a full GC marks everything and would hide such bugs)
  @gc_stress = File.exist?('/data/mkxp-z/debug-gc-stress') rescue false
  @stress_runs = 0
  @win_start = nil
  @worst = 0.0
  @slow = 0
  def self.now() Process.clock_gettime(Process::CLOCK_MONOTONIC) end
  def self.tick
    t = now
    @win_start ||= t
    if @last
      ms = (t - @last) * 1000.0
      @worst = ms if ms > @worst
      if ms > 50
        @slow += 1
        gt = GC.stat(:time); gc = GC.count; mj = GC.stat(:major_gc_count)
        scene = (defined?(SceneManager) && SceneManager.scene) ? SceneManager.scene.class.name : '-'
        System.puts("[hitch] #{ms.round} ms, GC #{gt - @gc_time} ms (#{gc - @gc_count} runs, #{mj - @major} major), scene #{scene}")
      end
    end
    if @gc_stress && @frames % 30 == 29
      GC.start(full_mark: false, immediate_sweep: true)
      @stress_runs += 1
      System.puts("[gcstress] #{@stress_runs} forced minor GCs") if @stress_runs % 120 == 1
    end
    # heap check: reports write-barrier misses (old -> young not remembered) and references to
    # dead objects on stderr (-> klog), then aborts with [BUG] if it found anything
    if @gc_stress && @frames % 300 == 150
      t = now
      GC.verify_internal_consistency
      @verifies = (@verifies || 0) + 1
      System.puts("[gcverify] #{@verifies} heap checks OK (#{((now - t) * 1000).round} ms)") if @verifies % 10 == 1
    end
    @gc_time = GC.stat(:time); @gc_count = GC.count; @major = GC.stat(:major_gc_count)
    @frames += 1
    if @frames % 600 == 0
      st = GC.stat
      secs = t - @win_start
      System.puts("[hitch] 600 frames in #{secs.round(1)} s (#{(600 / secs).round(1)} fps), worst #{@worst.round} ms, #{@slow} slow; " \
                  "GC total #{st[:count]} (#{st[:major_gc_count]} major) #{st[:time]} ms, live #{st[:heap_live_slots]}, pages #{st[:heap_allocated_pages]}")
      @win_start = t; @worst = 0.0; @slow = 0
    end
    @last = now
  end
end
class << Graphics
  alias_method :ps4_hitch_update, :update
  def update(*a)
    ps4_hitch_update(*a)
    PS4Hitch.tick
  end
end
# transitions / waits are long on purpose: don't count them as hitches
class << Graphics
  [:transition, :wait, :fadeout, :fadein, :freeze].each do |m|
    next unless method_defined?(m)
    alias_method :"ps4_hitch_#{m}", m
    define_method(m) do |*a, &b|
      r = send(:"ps4_hitch_#{m}", *a, &b)
      PS4Hitch.reset
      r
    end
  end
end
module PS4Hitch
  def self.reset() @last = now end
end
# slow asset loads (>= 15 ms): images, audio, data files
module PS4Hitch
  def self.gct() GC.stat(:time) rescue 0 end
  def self.load_log(kind, name, t0, g0 = nil)
    ms = ((now - t0) * 1000).round
    return if ms < 15
    gc = g0 ? ", GC #{gct - g0} ms" : ""
    System.puts("[load] #{kind} #{name} #{ms} ms#{gc}")
  end
end
class Bitmap
  alias_method :ps4_hitch_initialize, :initialize
  def initialize(*a)
    t0 = PS4Hitch.now
    r = ps4_hitch_initialize(*a)
    PS4Hitch.load_log("bitmap", a[0], t0) if a[0].is_a?(String)
    r
  end
end
class << Audio
  [:bgm_play, :bgs_play, :me_play, :se_play].each do |m|
    next unless method_defined?(m)
    alias_method :"ps4_hitch_#{m}", m
    define_method(m) do |*a, &b|
      t0 = PS4Hitch.now
      r = send(:"ps4_hitch_#{m}", *a, &b)
      PS4Hitch.load_log(m, a[0], t0)
      r
    end
  end
end
module Kernel
  alias_method :ps4_hitch_load_data, :load_data
  def load_data(*a)
    t0 = PS4Hitch.now; g0 = PS4Hitch.gct
    r = ps4_hitch_load_data(*a)
    PS4Hitch.load_log("data", a[0], t0, g0)
    r
  end
  private :load_data, :ps4_hitch_load_data
end
