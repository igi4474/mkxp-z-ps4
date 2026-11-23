class Inner; def select(i) "Inner#select(#{i})" end; end
class Outer
  def initialize; @w = Inner.new; end
  def method_missing(n, *a) @w.send(n, *a) end
  def respond_to_missing?(n, all) @w.respond_to?(n, all) end
  def internal_select_call
    select([], nil, nil, 0)   # private fcall of Kernel#select from inside (caches Kernel#select for Outer)
  end
end
class Sub < Outer; end
o = Sub.new
def try(o, label)
  r = begin; o.select(0); rescue Exception => e; "#{e.class}: #{e.message}"; end
  puts "#{label}: #{r}"
end
try(o, "1 explicit call, cold cache")
o.internal_select_call
try(o, "2 explicit call after an internal fcall")
3.times { o.internal_select_call; try(o, "3 interleaved") }
GC.start; try(o, "4 after GC")
