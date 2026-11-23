# mkxp-z PS4: TEMPORARY frame-hitch probe (session 5). Logs frames > 50 ms with the GC share,
# plus a summary every 600 frames. Remove once hitches are understood.
module PS4Hitch
  @last = nil
  @gc_time = GC.stat(:time) rescue 0
  @gc_count = GC.count
  @major = GC.stat(:major_gc_count)
  @frames = 0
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
