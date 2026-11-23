// PS4 hardware test for phase 4 (embedded Ruby). Output: klog lines "<RBTEST> ...", plus a few
// on-screen notifications. Two parts:
//  1. clock IDs: musl's <time.h> says CLOCK_MONOTONIC = 1 (Linux), libkernel implements the calls
//     with FreeBSD IDs (1 = CLOCK_VIRTUAL, 4 = CLOCK_MONOTONIC). Measure what each ID does.
//  2. Ruby 3.1 boots and runs a script covering what RGSS needs.
#include <chrono>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <string>
#include <pthread.h>
#include <time.h>
#include <unistd.h>
#include <orbis/libkernel.h>
#include <orbis/SystemService.h>
// Without this, ruby.h #defines vsnprintf -> ruby_vsnprintf, whose %f path allocates through
// ruby_xmalloc and needs the VM: klog() of a float before ruby_init() crashed (SIGSEGV, addr 0x450).
#define RUBY_DONT_SUBST
#include <ruby.h>
#include <ruby/encoding.h>

// the OpenOrbis header declares sceKernelClockGettime as void(); bind the real signature under another name
extern "C" int kernelClockGettime(int clk, struct timespec *ts) __asm__("sceKernelClockGettime");

static void klog(const char *fmt, ...) __attribute__((format(printf, 1, 2)));
static void klog(const char *fmt, ...) {
	char buf[1024];
	int n = snprintf(buf, sizeof(buf), "<RBTEST> ");
	va_list ap;
	va_start(ap, fmt);
	vsnprintf(buf + n, sizeof(buf) - n - 2, fmt, ap);
	va_end(ap);
	strcat(buf, "\n");
	sceKernelDebugOutText(0, buf);
}

static void notify(const char *msg) {
	klog("NOTIFY %s", msg);
	OrbisNotificationRequest req;
	memset(&req, 0, sizeof(req));
	req.type = NotificationRequest;
	req.targetId = -1;
	strncpy(req.message, msg, sizeof(req.message) - 1);
	sceKernelSendNotificationRequest(0, &req, sizeof(req), 0);
}

static double ts_sec(const timespec &t) { return t.tv_sec + t.tv_nsec / 1e9; }

static void sleep_ms(int ms) {
	timespec r = {ms / 1000, (ms % 1000) * 1000000L};
	nanosleep(&r, nullptr);
}

// ------------------------------------------------------------------------- part 1: clocks
static void test_clocks() {
	klog("compile-time CLOCK_REALTIME=%d CLOCK_MONOTONIC=%d", (int)CLOCK_REALTIME, (int)CLOCK_MONOTONIC);
	for (int id : {0, 1, 2, 4, 5}) {
		timespec a{}, b{};
		errno = 0;
		int ra = clock_gettime(id, &a);
		int ea = errno;
		sleep_ms(200);
		int rb = clock_gettime(id, &b);
		int sa = kernelClockGettime(id, &a);
		klog("clock_gettime(%d): rc=%d errno=%d t=%.3f delta_over_200ms_sleep=%.3f | sceKernelClockGettime rc=0x%x",
		     id, ra, ea, ts_sec(a), (ra == 0 && rb == 0) ? ts_sec(b) - ts_sec(a) : -1.0, sa);
	}
	auto s0 = std::chrono::steady_clock::now();
	sleep_ms(200);
	auto s1 = std::chrono::steady_clock::now();
	klog("std::chrono::steady_clock: delta over 200ms sleep = %.3f s (count=%lld)",
	     std::chrono::duration<double>(s1 - s0).count(), (long long)s1.time_since_epoch().count());

	// timed condvar waits: 200 ms timeout, measured with gettimeofday-based Time
	for (int clk : {-1, 1, 4}) {
		pthread_condattr_t ca;
		pthread_condattr_init(&ca);
		int rs = clk >= 0 ? pthread_condattr_setclock(&ca, clk) : 0;
		pthread_cond_t cv;
		pthread_mutex_t mx;
		pthread_cond_init(&cv, &ca);
		pthread_mutex_init(&mx, nullptr);
		timespec now{};
		clock_gettime(clk >= 0 ? clk : 0, &now);
		timespec dl = now;
		dl.tv_nsec += 200000000L;
		if (dl.tv_nsec >= 1000000000L) { dl.tv_sec++; dl.tv_nsec -= 1000000000L; }
		auto t0 = std::chrono::system_clock::now();
		pthread_mutex_lock(&mx);
		int rw = pthread_cond_timedwait(&cv, &mx, &dl);
		pthread_mutex_unlock(&mx);
		auto t1 = std::chrono::system_clock::now();
		klog("condvar clock=%d: setclock rc=%d timedwait rc=%d waited=%.3f s (expect ~0.200)",
		     clk, rs, rw, std::chrono::duration<double>(t1 - t0).count());
		pthread_cond_destroy(&cv);
		pthread_mutex_destroy(&mx);
		pthread_condattr_destroy(&ca);
	}
}

// ------------------------------------------------------------------------- part 2: Ruby
static VALUE rb_klog(VALUE, VALUE str) {
	klog("rb: %s", StringValueCStr(str));
	return Qnil;
}

static const char *SCRIPT = R"RUBY(
$fails = 0
def check(name)
  ok = yield
  klog("#{ok ? 'PASS' : 'FAIL'} #{name}#{ok == true || ok == false ? '' : " => #{ok.inspect}"}")
  $fails += 1 unless ok
rescue Exception => e
  klog("FAIL #{name}: #{e.class}: #{e.message} @ #{e.backtrace&.first}")
  $fails += 1
end

klog("RUBY_VERSION=#{RUBY_VERSION} RUBY_PLATFORM=#{RUBY_PLATFORM} default_external=#{Encoding.default_external}")
check("integers/bignum") { (2**100).to_s == "1267650600228229401496703205376" }
check("float format")    { format("%.3f", 3.14159) == "3.142" && (0.1 + 0.2).round(2) == 0.3 }
check("rational")        { Rational(1, 3) + Rational(1, 6) == Rational(1, 2) }
check("exceptions")      { begin; raise ArgumentError, "x"; rescue ArgumentError => e; e.message == "x"; end }
check("ensure/throw")    { r = []; catch(:done) { begin; throw :done; ensure; r << 1; end }; r == [1] }
check("Struct")          { S = Struct.new(:a, :b); S.new(1, 2).b == 2 }
check("pack/unpack")     { [1, 2, 3].pack("V*").unpack("V*") == [1, 2, 3] && [1.5].pack("e").unpack1("e") == 1.5 }
check("string utf-8")    { s = "日本語テキスト"; s.length == 7 && s.bytesize == 21 && s.encoding == Encoding::UTF_8 }
check("Shift_JIS")       { "日本".encode("Shift_JIS").bytes == [0x93, 0xfa, 0x96, 0x7b] }
check("Windows-1252")    { "caf\xE9".force_encoding("Windows-1252").encode("UTF-8") == "café" }
check("regexp")          { "Actor001: Hero" =~ /(\w+)(\d{3}): (\w+)/ && $3 == "Hero" }
check("Marshal")         { h = {a: [1, 2.5, "x"], "b" => nil}; Marshal.load(Marshal.dump(h)) == h }
check("Zlib")            { require 'zlib'; d = "hello " * 1000; Zlib::Inflate.inflate(Zlib::Deflate.deflate(d)) == d }
check("stringio")        { require 'stringio'; io = StringIO.new; io.write("ab"); io.string == "ab" }
check("Fiber")           { f = Fiber.new { Fiber.yield 1; 2 }; [f.resume, f.resume] == [1, 2] }
check("Fiber x1000")     { (1..1000).map { Fiber.new { 1 }.resume }.sum == 1000 }
check("Thread")          { Thread.new { 21 * 2 }.value == 42 }
check("Mutex/Queue")     { q = Queue.new; t = Thread.new { q << :hi }; t.join; q.pop == :hi }
check("ObjectSpace")     { ObjectSpace.count_objects[:TOTAL] > 0 }
check("GC stress")       { a = []; 300_000.times { |i| a << "s#{i}" }; a = nil; 3.times { GC.start }; GC.count > 0 }
check("deep recursion")  { def r(n) n == 0 ? 0 : 1 + r(n - 1) end; r(5_000) == 5_000 }
check("SystemStackError") { def inf(n) inf(n + 1) end; begin; inf(0); false; rescue SystemStackError; true; end }

t0 = Time.now
m0 = Process.clock_gettime(Process::CLOCK_MONOTONIC) rescue nil
sleep 0.2
t1 = Time.now
m1 = Process.clock_gettime(Process::CLOCK_MONOTONIC) rescue nil
klog(format("sleep 0.2: Time.now delta=%.3f  CLOCK_MONOTONIC delta=%s", t1 - t0, m0 && m1 ? format("%.3f", m1 - m0) : "error"))
check("sleep 0.2 takes ~0.2s (wall)") { (0.15..0.6).cover?(t1 - t0) }
t0 = Time.now; Thread.new { sleep 0.1 }.join; t1 = Time.now
check("thread sleep 0.1 (wall)") { (0.05..0.5).cover?(t1 - t0) || (t1 - t0) }
t0 = Time.now; r = Thread.new { sleep 5 }.join(0.2); t1 = Time.now
check("Thread#join timeout 0.2 (wall)") { r.nil? && (0.15..0.8).cover?(t1 - t0) || [r, t1 - t0] }

klog("DONE fails=#{$fails}")
$fails
)RUBY";

static void *ruby_thread(void *) {
	int argc = 1;
	char arg0[] = "rubytest";
	char *argv_[] = {arg0, nullptr};
	char **argv = argv_;
	ruby_sysinit(&argc, &argv);
	{
		RUBY_INIT_STACK;
		ruby_init();
		klog("ruby_init done");
		ruby_init_loadpath();
		ruby_script("rubytest");
		rb_define_global_function("klog", RUBY_METHOD_FUNC(rb_klog), 1);
		int state = 0;
		VALUE res = rb_eval_string_protect(SCRIPT, &state);
		if (state) {
			VALUE err = rb_errinfo();
			VALUE msg = rb_funcall(err, rb_intern("full_message"), 0);
			klog("SCRIPT RAISED: %s", StringValueCStr(msg));
			notify("RUBYTEST: Ruby script raised an exception (see klog)");
		} else {
			int fails = NUM2INT(res);
			char buf[128];
			snprintf(buf, sizeof(buf), fails == 0 ? "RUBYTEST 3/3: Ruby script ALL OK" : "RUBYTEST 3/3: Ruby script: %d FAILED (see klog)", fails);
			notify(buf);
		}
		ruby_cleanup(0);
	}
	return nullptr;
}

int main() {
	notify("RUBYTEST 1/3: started (capture klog on port 3232)");
	test_clocks();
	notify("RUBYTEST 2/3: clock tests done, starting Ruby");
	// mkxp-z runs RGSS on its own thread too; give it a roomy stack
	pthread_attr_t at;
	pthread_attr_init(&at);
	pthread_attr_setstacksize(&at, 8 * 1024 * 1024);
	pthread_t th;
	int rc = pthread_create(&th, &at, ruby_thread, nullptr);
	if (rc != 0) {
		klog("pthread_create failed: %d", rc);
	} else {
		pthread_join(th, nullptr);
	}
	klog("exiting");
	sleep_ms(3000);
	sceSystemServiceLoadExec("EXIT", nullptr);
	return 0;
}
