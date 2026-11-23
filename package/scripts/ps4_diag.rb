# mkxp-z PS4: temporary Ruby speed diagnostics (session 5). Logs to klog via System.puts.
module PS4Diag
  def self.log(s) System.puts("[diag] #{s}") end
  def self.t
    a = Process.clock_gettime(Process::CLOCK_MONOTONIC); yield
    ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - a) * 1000).round(1)
  end
  def self.gc(tag)
    st = GC.stat
    log("#{tag} GC count=#{st[:count]} minor=#{st[:minor_gc_count]} major=#{st[:major_gc_count]} " \
        "pages=#{st[:heap_allocated_pages]} live=#{st[:heap_live_slots]} free=#{st[:heap_free_slots]} " \
        "malloc=#{st[:malloc_increase_bytes]}/#{st[:malloc_increase_bytes_limit]} " \
        "oldmalloc=#{st[:oldmalloc_increase_bytes]}/#{st[:oldmalloc_increase_bytes_limit]} " \
        "time=#{st[:time].inspect} stress=#{GC.stress.inspect}")
  end
  def self.run
    gc("start")
    log("loop 1e6: #{t { i = 0; while i < 1_000_000; i += 1; end }} ms")
    log("alloc 1e5 strings: #{t { 100_000.times { 'x' * 10 } }} ms")
    code = (1..150).map { |i| "def m#{i}(a, b)\n  x = a + b * #{i}\n  [x, \"s#{i}\", :k#{i}]\nend\n" }.join
    log("eval code size #{code.bytesize}")
    c0 = GC.count
    log("eval GC on : #{t { Module.new.module_eval(code) }} ms, #{GC.count - c0} GCs")
    log("GC.start: #{t { GC.start }} ms")
    GC.disable
    log("eval GC off: #{t { Module.new.module_eval(code) }} ms")
    GC.enable
    log("parse only : #{t { RubyVM::InstructionSequence.compile(code) }} ms") rescue log("no ISeq.compile")
    gc("end")
  rescue Exception => e
    log("error #{e.class}: #{e.message}")
  end
end
PS4Diag.run
