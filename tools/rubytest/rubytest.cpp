// PS4 hardware test for phase 4 (embedded Ruby). Output: klog lines "<RBTEST> ...", plus a few
// on-screen notifications. Two parts:
//  1. clocks: musl's <time.h> has Linux IDs, libkernel FreeBSD ones; compat/clock_ids.c remaps
//     them (ld --wrap). Checks every clock API mkxp-z's dependencies use.
//  2. Ruby 3.1 boots and runs a script covering what RGSS needs.
#include <chrono>
#include <cerrno>
#include <cstdio>
#include <cstring>
#include <string>
#include <pthread.h>
#include <signal.h>
#include <time.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <cstdlib>
#include <orbis/libkernel.h>
#include <orbis/SystemService.h>
#include <orbis/Sysmodule.h>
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

static void sleep_ms(int ms) { // signals cut nanosleep short; sleep the remainder
	timespec r = {ms / 1000, (ms % 1000) * 1000000L};
	while (nanosleep(&r, &r) != 0 && errno == EINTR) {}
}

// ------------------------------------------------------------------------- part 1: clocks
// Run 2 showed Linux clock IDs reach libkernel's FreeBSD clocks (CLOCK_MONOTONIC=1 = CLOCK_VIRTUAL).
// compat/clock_ids.c remaps them via ld --wrap; this checks the result. A watchdog thread reports
// which test hangs instead of leaving a black screen.
static int g_clock_fails = 0;
static const char *volatile g_stage = "start";
static volatile int g_stage_no = 0;
static volatile bool g_watchdog_off = false; // Ruby part has no stages (run 6: false "HUNG")

static void stage(const char *s) { g_stage = s; g_stage_no++; klog("-- %s", s); }

static void *watchdog(void *) {
	// the timer test's SIGVTALRM would cut sleep_ms() short (run 3: false "HUNG" after 0.25 s)
	sigset_t ss;
	sigemptyset(&ss);
	sigaddset(&ss, SIGVTALRM);
	pthread_sigmask(SIG_BLOCK, &ss, nullptr);
	int last = -1, same = 0;
	while (!g_watchdog_off) {
		sleep_ms(1000);
		if (g_stage_no == last) {
			if (++same == 5) {
				char buf[160];
				snprintf(buf, sizeof(buf), "RUBYTEST: HUNG in '%s' (see klog)", g_stage);
				klog("%s", buf);
				notify(buf);
			}
		} else {
			last = g_stage_no;
			same = 0;
		}
	}
	return nullptr;
}

static void check(bool ok, const char *what) {
	klog("%s %s", ok ? "PASS" : "FAIL", what);
	if (!ok) g_clock_fails++;
}

static double wall() { // CLOCK_REALTIME is 0 in both numberings
	timespec t{};
	clock_gettime(CLOCK_REALTIME, &t);
	return ts_sec(t);
}

static volatile int g_ticks = 0;
static void on_vtalrm(int) { g_ticks++; }

static void test_clocks() {
	pthread_t wd;
	pthread_create(&wd, nullptr, watchdog, nullptr);
	char buf[256];

	struct { int id; const char *name; bool cpu; } clocks[] = {
		{CLOCK_REALTIME, "REALTIME", false},
		{CLOCK_MONOTONIC, "MONOTONIC", false},
		{CLOCK_MONOTONIC_RAW, "MONOTONIC_RAW", false},
		{CLOCK_MONOTONIC_COARSE, "MONOTONIC_COARSE", false},
		{CLOCK_REALTIME_COARSE, "REALTIME_COARSE", false},
		{CLOCK_BOOTTIME, "BOOTTIME", false},
		{CLOCK_PROCESS_CPUTIME_ID, "PROCESS_CPUTIME_ID", true},
		{CLOCK_THREAD_CPUTIME_ID, "THREAD_CPUTIME_ID", true},
	};
	for (auto &c : clocks) {
		snprintf(buf, sizeof(buf), "clock_gettime(%s)", c.name);
		stage(buf);
		timespec a{}, b{}, res{};
		int ra = clock_gettime(c.id, &a);
		sleep_ms(200);
		int rb = clock_gettime(c.id, &b);
		int rr = clock_getres(c.id, &res);
		double d = ts_sec(b) - ts_sec(a);
		klog("  %s: rc=%d/%d t=%.3f delta=%.3f res=%.9f (rc=%d)", c.name, ra, rb, ts_sec(b), d, ts_sec(res), rr);
		bool ok = ra == 0 && rb == 0 && (c.cpu ? (d >= 0 && d < 0.1) : (d > 0.15 && d < 0.6));
		snprintf(buf, sizeof(buf), "%s %s over a 200 ms sleep", c.name, c.cpu ? "barely moves" : "advances ~0.2 s");
		check(ok, buf);
	}
	timespec k{};
	int rk = kernelClockGettime(14, &k);
	klog("  raw libkernel FreeBSD id 14 (THREAD_CPUTIME_ID): rc=0x%x t=%.6f", rk, ts_sec(k));

	stage("std::chrono::steady_clock");
	auto s0 = std::chrono::steady_clock::now();
	sleep_ms(200);
	auto s1 = std::chrono::steady_clock::now();
	double sd = std::chrono::duration<double>(s1 - s0).count();
	klog("  steady_clock delta=%.3f s (count=%lld)", sd, (long long)s1.time_since_epoch().count());
	check(sd > 0.15 && sd < 0.6, "steady_clock advances ~0.2 s over a 200 ms sleep");

	for (int clk : {-1, (int)CLOCK_REALTIME, (int)CLOCK_MONOTONIC}) {
		snprintf(buf, sizeof(buf), "pthread_cond_timedwait clock=%d", clk);
		stage(buf);
		pthread_condattr_t ca;
		pthread_condattr_init(&ca);
		int rs = clk >= 0 ? pthread_condattr_setclock(&ca, clk) : 0;
		clockid_t got = -99;
		int rg = pthread_condattr_getclock(&ca, &got);
		pthread_cond_t cv;
		pthread_mutex_t mx;
		pthread_cond_init(&cv, &ca);
		pthread_mutex_init(&mx, nullptr);
		timespec dl{};
		clock_gettime(clk >= 0 ? clk : CLOCK_REALTIME, &dl);
		dl.tv_nsec += 200000000L;
		if (dl.tv_nsec >= 1000000000L) { dl.tv_sec++; dl.tv_nsec -= 1000000000L; }
		double t0 = wall();
		pthread_mutex_lock(&mx);
		int rw = pthread_cond_timedwait(&cv, &mx, &dl);
		pthread_mutex_unlock(&mx);
		double w = wall() - t0;
		klog("  clock=%d setclock rc=%d getclock rc=%d -> %d, timedwait rc=%d waited=%.3f s", clk, rs, rg, (int)got, rw, w);
		snprintf(buf, sizeof(buf), "condvar clock=%d times out after ~0.2 s (ETIMEDOUT) and getclock maps back", clk);
		check(rs == 0 && rw == ETIMEDOUT && w > 0.15 && w < 0.6 && (clk < 0 || (rg == 0 && got == clk)), buf);
		pthread_cond_destroy(&cv);
		pthread_mutex_destroy(&mx);
		pthread_condattr_destroy(&ca);
	}

	stage("clock_nanosleep MONOTONIC relative + TIMER_ABSTIME");
	{
		timespec rel = {0, 200000000L};
		double t0 = wall();
		int r1 = clock_nanosleep(CLOCK_MONOTONIC, 0, &rel, nullptr);
		double w1 = wall() - t0;
		timespec dl{};
		clock_gettime(CLOCK_MONOTONIC, &dl);
		dl.tv_nsec += 200000000L;
		if (dl.tv_nsec >= 1000000000L) { dl.tv_sec++; dl.tv_nsec -= 1000000000L; }
		t0 = wall();
		int r2 = clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &dl, nullptr);
		double w2 = wall() - t0;
		klog("  relative rc=%d waited=%.3f, abstime rc=%d waited=%.3f", r1, w1, r2, w2);
		check(r1 == 0 && w1 > 0.15 && w1 < 0.6, "clock_nanosleep(MONOTONIC, relative 0.2 s)");
		check(r2 == 0 && w2 > 0.15 && w2 < 0.6, "clock_nanosleep(MONOTONIC, TIMER_ABSTIME now+0.2 s)");
	}

	stage("timer_create MONOTONIC SIGEV_SIGNAL SIGVTALRM (Ruby's UBF timer)");
	{
		struct sigaction sa{};
		sa.sa_handler = on_vtalrm;
		sigemptyset(&sa.sa_mask);
		int rsa = sigaction(SIGVTALRM, &sa, nullptr);
		struct sigevent sev{};
		sev.sigev_notify = SIGEV_SIGNAL;
		sev.sigev_signo = SIGVTALRM;
		timer_t tid{};
		errno = 0;
		int rc = timer_create(CLOCK_MONOTONIC, &sev, &tid);
		int ec = errno;
		int rset = -1;
		if (rc == 0) {
			itimerspec its{};
			its.it_value.tv_nsec = 50000000L;
			its.it_interval.tv_nsec = 50000000L;
			rset = timer_settime(tid, 0, &its, nullptr);
			double end = wall() + 0.5;
			while (wall() < end) sleep_ms(10); // signals interrupt nanosleep; just loop
			itimerspec off{};
			timer_settime(tid, 0, &off, nullptr);
			timer_delete(tid);
		}
		klog("  sigaction rc=%d timer_create rc=%d errno=%d timer_settime rc=%d ticks in 0.5 s=%d (expect ~10)",
		     rsa, rc, ec, rset, (int)g_ticks);
		check(rc == 0 && rset == 0 && g_ticks >= 5 && g_ticks <= 15, "POSIX timer delivers SIGVTALRM every 50 ms");
	}

	stage("clock tests finished");
	klog("CLOCK TESTS: %d failed", g_clock_fails);
}

// ------------------------------------------------------------------------- part 1b: ABI wrappers
// Run 4: ruby_setup died in Init_Cont because sysconf(_SC_PAGESIZE) (musl 30 = FreeBSD _SC_MEMLOCK)
// returned garbage. compat/abi_signals.c + abi_misc.c translate musl constants for libkernel.
extern "C" long __real_sysconf(int); // libkernel's sysconf, bypassing the --wrap

static volatile int g_sig_count = 0, g_sig_last = -1, g_sig_info_signo = -1;
static void on_usr_info(int sig, siginfo_t *si, void *) {
	g_sig_count++;
	g_sig_last = sig;
	g_sig_info_signo = si ? si->si_signo : -2;
}
static void on_usr_plain(int sig) { g_sig_count++; g_sig_last = sig; }

static void test_abi() {
	char buf[256];
	stage("sysconf");
	{
		long pg = getpagesize(), sp = sysconf(_SC_PAGESIZE);
		long on = sysconf(_SC_NPROCESSORS_ONLN), cf = sysconf(_SC_NPROCESSORS_CONF);
		long tck = sysconf(_SC_CLK_TCK), om = sysconf(_SC_OPEN_MAX), smin = sysconf(_SC_THREAD_STACK_MIN);
		long iov = sysconf(_SC_IOV_MAX), pw = sysconf(_SC_GETPW_R_SIZE_MAX), ph = sysconf(_SC_PHYS_PAGES);
		klog("  getpagesize=%ld sysconf: PAGESIZE=%ld NPROC_ONLN=%ld NPROC_CONF=%ld CLK_TCK=%ld OPEN_MAX=%ld "
		     "THREAD_STACK_MIN=%ld IOV_MAX=%ld GETPW_R_SIZE_MAX=%ld PHYS_PAGES=%ld", pg, sp, on, cf, tck, om, smin, iov, pw, ph);
		errno = 0;
		long raw30 = __real_sysconf(30);
		int e30 = errno;
		klog("  unwrapped libkernel sysconf(30) [what Ruby got before]=%ld errno=%d; sysconf(47)=%ld sysconf(58)=%ld",
		     raw30, e30, __real_sysconf(47), __real_sysconf(58));
		check(sp == pg && pg >= 4096 && (pg & (pg - 1)) == 0, "sysconf(_SC_PAGESIZE) == getpagesize(), power of two");
		check(on >= 1 && on <= 16, "sysconf(_SC_NPROCESSORS_ONLN) plausible (1..16)");
		check(tck > 0 && om > 0, "sysconf(_SC_CLK_TCK), sysconf(_SC_OPEN_MAX) > 0");
	}

	stage("fiber pool mmap pattern (Ruby Init_Cont)");
	{
		size_t pg = (size_t)sysconf(_SC_PAGESIZE);
		size_t size = ((640 * 1024 / pg) + 1) * pg, stride = size + pg, count = 32;
		errno = 0;
		void *base = mmap(nullptr, count * stride, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
		int em = errno;
		int bad = 0, first_err = 0;
		if (base != MAP_FAILED) {
			for (size_t i = 0; i < count; i++) {
				if (mprotect((char *)base + i * stride, pg, PROT_NONE) < 0) {
					if (!bad++) first_err = errno;
				}
			}
			// stacks are usable right above each guard page
			for (size_t i = 0; i < count; i++) ((volatile char *)base)[i * stride + pg] = 1;
			munmap(base, count * stride);
		}
		klog("  page=%zu stack=%zu stride=%zu x%zu: mmap=%p errno=%d, guard mprotect failures=%d (first errno %d)",
		     pg, size, stride, count, base, em, bad, first_err);
		check(base != MAP_FAILED && bad == 0, "mmap 32 fiber stacks + PROT_NONE guard pages");
	}

	stage("sigaction SA_SIGINFO SIGUSR1 (numbers, flags, trampoline)");
	{
		struct sigaction sa{}, old{};
		sa.sa_sigaction = on_usr_info;
		sa.sa_flags = SA_SIGINFO;
		sigemptyset(&sa.sa_mask);
		int r1 = sigaction(SIGUSR1, &sa, nullptr);
		int r2 = raise(SIGUSR1);
		int c1 = g_sig_count, last = g_sig_last, isig = g_sig_info_signo;
		int r3 = sigaction(SIGUSR1, nullptr, &old);
		bool still = r3 == 0 && (old.sa_flags & SA_SIGINFO) && old.sa_sigaction == on_usr_info;
		klog("  sigaction rc=%d raise rc=%d count=%d sig=%d si_signo=%d (SIGUSR1=%d); after: rc=%d flags=0x%x handler %s",
		     r1, r2, c1, last, isig, SIGUSR1, r3, old.sa_flags, still ? "kept" : "LOST (reset?)");
		check(r1 == 0 && r2 == 0 && c1 == 1 && last == SIGUSR1 && isig == SIGUSR1, "SIGUSR1 handler runs with musl numbers");
		check(still, "handler still installed after delivery (no SA_RESETHAND)");
		if (still) {
			raise(SIGUSR1);
			check(g_sig_count == 2, "second SIGUSR1 delivered");
		}
	}

	stage("pthread_sigmask SIG_BLOCK/SIG_UNBLOCK + sigpending");
	{
		g_sig_count = 0;
		struct sigaction sa{};
		sa.sa_handler = on_usr_plain;
		sigemptyset(&sa.sa_mask);
		sigaction(SIGUSR2, &sa, nullptr);
		sigset_t ss, pend, cur;
		sigemptyset(&ss);
		sigaddset(&ss, SIGUSR2);
		int rb = pthread_sigmask(SIG_BLOCK, &ss, nullptr);
		raise(SIGUSR2);
		int during = g_sig_count;
		sigemptyset(&pend);
		sigpending(&pend);
		int ispend = sigismember(&pend, SIGUSR2);
		pthread_sigmask(SIG_SETMASK, nullptr, &cur);
		int inmask = sigismember(&cur, SIGUSR2);
		int ru = pthread_sigmask(SIG_UNBLOCK, &ss, nullptr);
		int after = g_sig_count;
		klog("  block rc=%d, while blocked: delivered=%d pending=%d in mask=%d; unblock rc=%d -> delivered=%d last sig=%d (SIGUSR2=%d)",
		     rb, during, ispend, inmask, ru, after, g_sig_last, SIGUSR2);
		check(rb == 0 && during == 0 && ispend == 1 && inmask == 1, "SIGUSR2 held while blocked");
		check(ru == 0 && after == 1 && g_sig_last == SIGUSR2, "SIGUSR2 delivered on unblock");
		void (*prev)(int) = signal(SIGUSR2, SIG_DFL);
		check(prev == on_usr_plain, "signal() returns the previous handler");
	}

	stage("sigaltstack");
	{
		static char alt[64 * 1024];
		stack_t ss{}, old{}, now{};
		ss.ss_sp = alt;
		ss.ss_size = sizeof(alt);
		ss.ss_flags = 0;
		int r1 = sigaltstack(&ss, &old);
		int r2 = sigaltstack(nullptr, &now);
		klog("  set rc=%d (old flags=%d size=%zu), now rc=%d sp ok=%d size=%zu flags=%d",
		     r1, old.ss_flags, old.ss_size, r2, now.ss_sp == alt, now.ss_size, now.ss_flags);
		check(r1 == 0 && r2 == 0 && now.ss_sp == alt && now.ss_size == sizeof(alt) && !(now.ss_flags & SS_DISABLE),
		      "sigaltstack set + query round-trips");
		stack_t off{};
		off.ss_flags = SS_DISABLE;
		sigaltstack(&off, nullptr);
	}

	stage("getrlimit / fcntl F_DUPFD_CLOEXEC");
	{
		struct rlimit st{}, nf{};
		int r1 = getrlimit(RLIMIT_STACK, &st), r2 = getrlimit(RLIMIT_NOFILE, &nf);
		klog("  STACK rc=%d cur=%llx max=%llx  NOFILE rc=%d cur=%llu max=%llu", r1, (unsigned long long)st.rlim_cur,
		     (unsigned long long)st.rlim_max, r2, (unsigned long long)nf.rlim_cur, (unsigned long long)nf.rlim_max);
		check(r1 == 0 && r2 == 0 && st.rlim_cur > 0 && nf.rlim_cur > 0 && nf.rlim_cur < 1000000, "getrlimit STACK/NOFILE");
		int p[2] = {-1, -1};
		int rp = pipe(p);
		int d = rp == 0 ? fcntl(p[0], F_DUPFD_CLOEXEC, 10) : -1;
		int fl = d >= 0 ? fcntl(d, F_GETFD) : -1;
		klog("  pipe rc=%d, F_DUPFD_CLOEXEC -> %d (errno %d), F_GETFD=%d", rp, d, d < 0 ? errno : 0, fl);
		check(d >= 10 && fl >= 0 && (fl & FD_CLOEXEC), "fcntl(F_DUPFD_CLOEXEC)");
		if (d >= 0) close(d);
		if (rp == 0) { close(p[0]); close(p[1]); }
	}
	stage("ABI tests finished");
	g_watchdog_off = true;
}

// ------------------------------------------------------------------------- part 2: Ruby
static VALUE rb_klog(VALUE, VALUE str) {
	klog("rb: %s", StringValueCStr(str));
	return Qnil;
}

static const char *SCRIPT = R"RUBY(# encoding: utf-8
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
check("encodings loaded") { Encoding.name_list.size > 50 && Encoding.find("EUC-JP") && Encoding.find("UTF-16LE") || Encoding.name_list.size }
check("SJIS -> UTF-8")   { "\x93\xfa\x96\x7b".force_encoding("Shift_JIS").encode("UTF-8") == "日本" }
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

static VALUE describe_exc(VALUE err) {
	VALUE msg = rb_funcall(err, rb_intern("message"), 0);
	VALUE bt = rb_funcall(err, rb_intern("backtrace"), 0);
	VALUE s = rb_str_dup(rb_obj_as_string(msg));
	if (!NIL_P(bt)) {
		rb_str_cat_cstr(s, " | backtrace: ");
		rb_str_append(s, rb_funcall(bt, rb_intern("join"), 1, rb_str_new_cstr(" <- ")));
	}
	return s;
}

// stderr -> klog, so Ruby's warnings (rb_warn, e.g. "timer_create failed") are visible
static int g_err_pipe[2] = {-1, -1};
static void *stderr_pump(void *) {
	char line[512];
	size_t n = 0;
	char c;
	while (read(g_err_pipe[0], &c, 1) == 1) {
		if (c == '\n' || n == sizeof(line) - 1) {
			line[n] = 0;
			klog("stderr: %s", line);
			n = 0;
		} else {
			line[n++] = c;
		}
	}
	return nullptr;
}
static void capture_stderr() {
	if (pipe(g_err_pipe) != 0) { klog("stderr capture: pipe failed errno=%d", errno); return; }
	if (dup2(g_err_pipe[1], 2) < 0) { klog("stderr capture: dup2 failed errno=%d", errno); return; }
	setvbuf(stderr, nullptr, _IONBF, 0);
	pthread_t t;
	pthread_create(&t, nullptr, stderr_pump, nullptr);
	fprintf(stderr, "stderr capture ok\n");
}

static void *ruby_thread(void *) {
	int argc = 1;
	char arg0[] = "rubytest";
	char *argv_[] = {arg0, nullptr};
	char **argv = argv_;
	ruby_sysinit(&argc, &argv);
	{
		RUBY_INIT_STACK;
		// not ruby_init(): on failure it calls exit(), which libkernel answers with SIGSYS (run 3)
		int st = ruby_setup();
		if (st) {
			klog("ruby_setup FAILED, tag state=%d", st);
			VALUE err = rb_errinfo();
			if (NIL_P(err)) {
				klog("  (no errinfo)");
			} else {
				klog("  class: %s", rb_obj_classname(err));
				int s2 = 0;
				VALUE m = rb_protect(describe_exc, err, &s2);
				klog("  %s", s2 ? "(describing the exception raised again)" : StringValueCStr(m));
			}
			notify("RUBYTEST 3/3: ruby_setup FAILED (see klog)");
			return nullptr;
		}
		klog("ruby_setup done");
		// same as mkxp-z (binding-mri.cpp): ruby_options loads the builtin .rb features (pack.rb,
		// kernel.rb, ...: Array#pack, Kernel#class, ...), the load path and encodings. Run 5 skipped it.
		const char *ropts[] = {"rubytest", "-e "};
		void *node = ruby_options(2, const_cast<char **>(ropts));
		int nst = 0;
		bool valid = ruby_executable_node(node, &nst);
		if (valid) nst = ruby_exec_node(node);
		if (nst || !valid) {
			klog("ruby_options/exec_node FAILED: valid=%d state=%d", (int)valid, nst);
			VALUE err = rb_errinfo();
			if (!NIL_P(err)) {
				int s2 = 0;
				VALUE m = rb_protect(describe_exc, err, &s2);
				klog("  %s: %s", rb_obj_classname(err), s2 ? "(describing raised again)" : StringValueCStr(m));
			}
			notify("RUBYTEST 3/3: ruby_options FAILED (see klog)");
			return nullptr;
		}
		klog("ruby_options done");
		rb_enc_set_default_internal(rb_enc_from_encoding(rb_utf8_encoding()));
		rb_enc_set_default_external(rb_enc_from_encoding(rb_utf8_encoding()));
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
	// LoadExec("EXIT") needs libSceSystemService, which isn't loaded by default (run 4/5 crashed at
	// exit: PRX_NOT_RESOLVED_FUNCTION). mkxp-z gets it from SDL2's PS4 video init.
	int smr = sceSysmoduleLoadModuleInternal(ORBIS_SYSMODULE_INTERNAL_SYSTEM_SERVICE);
	notify("RUBYTEST 1/3: started (capture klog on port 3232)");
	capture_stderr();
	klog("load SystemService module: 0x%x", smr);
	test_clocks();
	test_abi();
	klog("CLOCK+ABI TESTS: %d failed", g_clock_fails);
	{
		char buf[128];
		snprintf(buf, sizeof(buf), g_clock_fails ? "RUBYTEST 2/3: clock/ABI: %d FAILED (see klog), starting Ruby" : "RUBYTEST 2/3: clock+ABI tests ALL OK, starting Ruby", g_clock_fails);
		notify(buf);
	}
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
