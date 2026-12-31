// SPDX-License-Identifier: GPL-2.0
/*
 * Runs the kernel's rp4pro-dualchg.c (included below, unchanged) against a
 * simulated USB-C source, MT6360, SGM41513, battery and board sensor.  Time is
 * simulated in ms.  It shows what the driver decides, not what the chips do.
 */
#include "shim.h"
#include DUALCHG_C

unsigned long jiffies = 1000000;
static struct {
	/* source */ int src_mv, src_ma, online; bool src_9v, gone_9v_after; unsigned nego_ms; bool ignores;
	/* port */ bool only5v; int want_mv; unsigned long nego_at; unsigned negos, eagain;
	/* MT6360 */ bool mt_stuck_mivr, mt_fault; int mt_aicr;
	/* SGM */ bool sgm_on, sgm_i2c_dead; int ichg, vreg, iin; u8 reg09, reg09_live; unsigned kicks; unsigned long kicked;
	int vbat, temp; bool temp_bad;
	int max_sgm_ichg, max_iin_total; bool sgm_ran_at_sleep;
} w;
static bool verbose;
static int fails, checks;
static struct device_node nodes[4];
static struct power_supply_desc batd = { POWER_SUPPLY_TYPE_BATTERY }, oth = { 0 };
static struct power_supply psy[4] = { { .desc = &oth, .which = 0 }, { .desc = &oth, .which = 1 }, { .desc = &oth, .which = 2 }, { .desc = &batd, .which = 3 } };
static struct platform_device pdev;
static struct { void (*fn)(void *); void *d; } act[16]; static int nact;

void logline(const char *lvl, const char *fmt, ...)
{
	va_list a; char b[1500];
	va_start(a, fmt); vsnprintf(b, sizeof b, fmt, a); va_end(a);
	if (verbose) printf("  [%8.1f] %s%s", (jiffies - 1000000) / 1000.0, lvl, b);
}
void *devm_kzalloc(struct device *d, size_t n, int f) { (void)d; (void)f; return calloc(1, n); }
int devm_add_action_or_reset(struct device *d, void (*fn)(void *), void *data) { (void)d; act[nact].fn = fn; act[nact++].d = data; return 0; }

static int target(void) { return w.src_9v && !w.only5v ? 9000 : 5000; }
static void world(void)	/* one ms */
{
	jiffies++;
	if (w.online && w.nego_at && time_after_eq(jiffies, w.nego_at)) {
		w.nego_at = 0;
		if (!w.ignores) { w.src_mv = w.want_mv; w.negos++; if (dc_global) dc_kick_work(dc_global); }	/* TCPM announces it */
	}
	/* the chip's own 40 s watchdog */
	if (w.sgm_on && jiffies - w.kicked > 40000) { w.sgm_on = false; w.reg09 |= 0x80; }
	if (w.sgm_on && w.online) {
		w.max_sgm_ichg = max(w.max_sgm_ichg, w.ichg);
		w.max_iin_total = max(w.max_iin_total, w.iin + w.mt_aicr);
	}
}
static int port_hook(void *ctx, bool only)
{
	bool changed = w.only5v != only;
	(void)ctx;
	if (w.eagain && changed) { w.eagain--; w.only5v = true; return -EAGAIN; }
	w.only5v = only;
	if (w.online && !w.nego_at && (only ? w.src_mv > 5000 : changed) && target() != w.src_mv) { w.want_mv = target(); w.nego_at = jiffies + w.nego_ms; }
	return 0;
}
static void run_ms(unsigned long n) { while (n--) { world(); if (dc_global && dc_global->work.on && time_after_eq(jiffies, dc_global->work.at)) { dc_global->work.on = false; dc_global->work.fn(&dc_global->work.work); } } }
void msleep(unsigned int ms) { while (ms--) world(); }

int power_supply_get_property(struct power_supply *p, enum power_supply_property q, union power_supply_propval *v)
{
	bool nine = w.src_mv > 8500;
	switch (p->which * 100 + q) {
	case 0 + POWER_SUPPLY_PROP_ONLINE: v->intval = w.online; return 0;
	case 0 + POWER_SUPPLY_PROP_CURRENT_MAX: v->intval = w.online ? w.src_ma * 1000 : 0; return 0;
	case 0 + POWER_SUPPLY_PROP_VOLTAGE_MAX: v->intval = w.online ? w.src_mv * 1000 : 0; return 0;
	case 100 + POWER_SUPPLY_PROP_ONLINE: v->intval = !!w.online; return 0;
	case 100 + POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT: v->intval = w.mt_aicr = w.online ? min(w.src_ma, 1500) * 1000 : 500000; return 0;
	case 100 + POWER_SUPPLY_PROP_CONSTANT_CHARGE_CURRENT: v->intval = 1500000; return 0;
	case 100 + POWER_SUPPLY_PROP_STATUS: v->intval = 1; return w.mt_fault ? -EIO : 0;
	case 100 + POWER_SUPPLY_PROP_INPUT_VOLTAGE_LIMIT: v->intval = nine && !w.mt_stuck_mivr ? 7800000 : 4400000; return 0;
	case 200 + POWER_SUPPLY_PROP_CONSTANT_CHARGE_CURRENT: v->intval = w.ichg; return 0;
	case 200 + POWER_SUPPLY_PROP_CONSTANT_CHARGE_VOLTAGE: v->intval = w.vreg; return 0;
	case 200 + POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT: v->intval = w.iin; return 0;
	case 300 + POWER_SUPPLY_PROP_VOLTAGE_NOW: v->intval = w.vbat; return 0;
	}
	return -EINVAL;
}
struct power_supply *power_supply_get_by_reference(struct fwnode_handle *f, const char *p) { (void)f; return &psy[strstr(p, "tcpm") ? 0 : strstr(p, "sgm") ? 2 : 1]; }
struct power_supply *power_supply_get_by_name(const char *n) { (void)n; return &psy[3]; }
static struct thermal_zone_device tzd;
struct thermal_zone_device *thermal_zone_get_zone_by_name(const char *n) { (void)n; return &tzd; }
int thermal_zone_get_temp(struct thermal_zone_device *t, int *mc) { (void)t; *mc = w.temp; return w.temp_bad ? -EIO : 0; }
struct fwnode_handle *fwnode_find_reference(struct fwnode_handle *f, const char *p, int i) { (void)f; (void)i; return &nodes[strstr(p, "tcpm") ? 0 : 1].fw; }
struct device_node *of_parse_phandle(struct device_node *n, const char *p, int i) { (void)n; (void)p; (void)i; return &nodes[2]; }

#define I2C do { if (w.sgm_i2c_dead) return -EIO; } while (0)
struct rp4pro_sgm41513 *rp4pro_sgm41513_get(struct device_node *n) { return (void *)n; }
void rp4pro_sgm41513_put(struct rp4pro_sgm41513 *s) { (void)s; }
int rp4pro_sgm41513_set_ichg(struct rp4pro_sgm41513 *s, int v) { (void)s; I2C; return w.ichg = min(v, 480000); }
int rp4pro_sgm41513_set_vreg(struct rp4pro_sgm41513 *s, int v) { (void)s; I2C; return w.vreg = v; }
int rp4pro_sgm41513_set_iindpm(struct rp4pro_sgm41513 *s, int v) { (void)s; I2C; return w.iin = v; }
int rp4pro_sgm41513_set_watchdog(struct rp4pro_sgm41513 *s, unsigned v) { (void)s; (void)v; I2C; return 0; }
int rp4pro_sgm41513_kick_watchdog(struct rp4pro_sgm41513 *s) { (void)s; I2C; w.kicked = jiffies; w.kicks++; return 0; }
int rp4pro_sgm41513_set_safety_timer(struct rp4pro_sgm41513 *s, bool v) { (void)s; (void)v; I2C; return 0; }
int rp4pro_sgm41513_enable_charging(struct rp4pro_sgm41513 *s) { (void)s; I2C; w.sgm_on = true; return 0; }
int rp4pro_sgm41513_make_safe(struct rp4pro_sgm41513 *s) { (void)s; I2C; w.sgm_on = false; return 0; }
int rp4pro_sgm41513_read_faults(struct rp4pro_sgm41513 *s, u8 *r) { (void)s; I2C; *r = w.reg09 | w.reg09_live; w.reg09 = 0; return 0; }
int rp4pro_sgm41513_get_status(struct rp4pro_sgm41513 *s, struct rp4pro_sgm41513_status *st)
{
	(void)s; I2C; memset(st, 0, sizeof *st);
	st->charge_enabled = w.sgm_on; st->power_good = st->vbus_good = !!w.online; st->chrg_stat = w.sgm_on ? 2 : 0;
	return 0;
}

static void ok(bool c, const char *what) { checks++; if (!c) { fails++; printf("  FAIL %s (%s, %d mV, SGM %d, reason %s)\n", what, dc_state_name[dc_global->state], w.src_mv, w.sgm_on, dc_global->hv_reason ?: "-"); } else if (verbose) printf("  ok   %s\n", what); }
static void plug(bool nine, int ma) { w.online = 1; w.src_9v = nine; w.src_ma = ma; w.src_mv = 5000; w.nego_at = 0; if (target() > 5000) { w.want_mv = target(); w.nego_at = jiffies + w.nego_ms; } dc_kick_work(dc_global); }
static void unplug(void) { w.online = 0; w.src_mv = 0; w.nego_at = 0; dc_kick_work(dc_global); }
static void pm(unsigned long e) { dc_global->pm_nb.notifier_call(&dc_global->pm_nb, e, NULL); }
static void start(const char *name)
{
	if (dc_global) { while (nact) { nact--; act[nact].fn(act[nact].d); } rp4pro_dualchg_unregister_pd(&w); }
	printf("%s\n", name);
	memset(&w, 0, sizeof w); w.nego_ms = 200; w.vbat = 3850000; w.temp = 36000; w.only5v = false;
	dc_enable = dc_pd_9v = true; dc_pd_only5v = true; nact = 0;
	pdev.dev.of_node = &nodes[3]; pdev.dev.fw = &nodes[3].fw;
	rp4pro_dualchg_register_pd(&nodes[0].fw, port_hook, &w);
	if (!w.only5v) { puts("  FAIL port not at 5 V before the driver ran"); fails++; }
	if (the_driver->probe(&pdev)) { puts("probe failed"); exit(2); }
	run_ms(100);
}
#define BULK (dc_global->state == DC_BULK && w.sgm_on)

int main(int argc, char **argv)
{
	verbose = argc > 1; (void)argv;
	start("9 V charger: both chips, limits kept");
	plug(true, 3000); run_ms(60000);
	ok(w.src_mv == 9000, "9 V used"); ok(BULK, "second chip on");
	run_ms(600000); ok(BULK && w.src_mv == 9000, "stable for 10 minutes");
	ok(w.max_sgm_ichg <= 500000 && w.max_iin_total <= 2000000, "current limits kept");
	w.vbat = 4110000; run_ms(25000); ok(!w.sgm_on && dc_global->state == DC_TAPER, "second chip off at 4.10 V");
	ok(w.src_mv == 9000, "still 9 V for the main chip");

	start("second chip switched off by parameter: 9 V alone");
	ops_enable->set("N", &kp_enable); plug(true, 3000); run_ms(60000);
	ok(w.src_mv == 9000 && !w.sgm_on && !w.kicks, "9 V, second chip never on");
	ops_pd_9v->set("N", &kp_pd_9v); run_ms(2000); ok(w.src_mv == 5000, "pd_9v=N goes to 5 V within 2 s");

	start("old fault stored in the second chip");
	ops_enable->set("N", &kp_enable); plug(true, 3000); run_ms(60000); w.reg09 = 0x10;
	ops_enable->set("Y", &kp_enable); run_ms(60000);
	ok(BULK && w.src_mv == 9000 && !dc_global->faults_total, "does not stop charging");
	start("fault still there at the start");
	w.reg09_live = 0x10; plug(true, 3000); run_ms(60000);
	ok(!w.sgm_on && !w.kicks && dc_global->faults_total, "second chip never switched on");

	start("sleep at 9 V");
	plug(true, 3000); run_ms(60000); ok(BULK && w.src_mv == 9000, "running at 9 V");
	pm(PM_SUSPEND_PREPARE); ok(w.src_mv == 5000, "5 V before sleeping"); ok(!w.sgm_on, "second chip off");
	dc_pm_suspend(&pdev.dev); run_ms(3600000); ok(w.src_mv == 5000 && !w.sgm_on, "still so after an hour asleep");
	dc_pm_resume(&pdev.dev); pm(PM_POST_SUSPEND); run_ms(30000);
	ok(w.src_mv == 9000 && BULK, "9 V and second chip back after waking"); ok(!dc_global->hv_shorts, "sleep not counted as an unstable charger");
	for (int i = 0; i < 6; i++) { pm(PM_SUSPEND_PREPARE); run_ms(5000); pm(PM_POST_SUSPEND); run_ms(20000); }
	ok(w.src_mv == 9000 && !dc_global->hv_block, "six short sleeps do not block 9 V");

	start("plugged in while asleep");
	run_ms(5000); pm(PM_SUSPEND_PREPARE); plug(true, 3000); run_ms(600000);
	ok(w.src_mv == 5000 && !w.sgm_on, "5 V only while asleep");
	pm(PM_POST_SUSPEND); run_ms(30000); ok(w.src_mv == 9000, "9 V after waking");

	start("sleep: port busy at first, and a charger that never answers");
	plug(true, 3000); run_ms(60000); w.eagain = 2; pm(PM_SUSPEND_PREPARE); ok(w.src_mv == 5000, "retried until 5 V");
	pm(PM_POST_SUSPEND); run_ms(30000); w.ignores = true;
	{ unsigned long t = jiffies; pm(PM_SUSPEND_PREPARE); ok(jiffies - t <= 2200, "sleep delayed by 2.2 s at most"); }
	ok(!w.sgm_on, "second chip off anyway");

	start("faults at 9 V fall back to 5 V");
	plug(true, 3000); run_ms(60000); w.temp = 51000; run_ms(25000); ok(w.src_mv == 5000 && !w.sgm_on, "board 51 C");
	w.temp = 36000; run_ms(120000); ok(w.src_mv == 5000, "stays at 5 V until unplugged");
	unplug(); run_ms(45000); plug(true, 3000); run_ms(30000); ok(w.src_mv == 9000, "9 V again after replugging");
	w.temp_bad = true; run_ms(25000); ok(w.src_mv == 5000 && !w.sgm_on, "board sensor lost"); w.temp_bad = false;
	unplug(); run_ms(45000); plug(true, 3000); run_ms(30000); w.mt_stuck_mivr = true; run_ms(45000);
	ok(w.src_mv == 5000, "main chip not following"); ok(dc_global->hv_lock, "third fault within an hour locks 9 V");
	w.mt_stuck_mivr = false; unplug(); run_ms(45000); plug(true, 3000); run_ms(60000); ok(w.src_mv == 5000, "locked after replugging");

	start("battery too high, second chip faults, dead I2C");
	plug(true, 3000); run_ms(60000); w.vbat = 4370000; run_ms(25000); ok(w.src_mv == 5000 && !w.sgm_on, "battery 4.37 V");
	start("(second chip fault)");
	plug(true, 3000); run_ms(60000); w.reg09 = 0x20; run_ms(12000); ok(!w.sgm_on && w.src_mv == 5000, "charge fault: off and 5 V");
	start("(I2C dead)");
	plug(true, 3000); run_ms(60000); w.sgm_i2c_dead = true; run_ms(60000); ok(!w.sgm_on, "chip's own watchdog switches it off"); ok(w.src_mv == 5000, "5 V");

	start("replugged by hand: not an unstable charger");
	for (int i = 0; i < 8; i++) { plug(true, 3000); run_ms(9000 + i * 4000); unplug(); run_ms(2300 + i * 2000); }
	plug(true, 3000); run_ms(15000); ok(w.src_mv == 9000 && !dc_global->hv_falls_total, "eight short plug-ins: still 9 V");
	unplug(); run_ms(500); pm(PM_SUSPEND_PREPARE); run_ms(100); pm(PM_POST_SUSPEND); run_ms(500); plug(true, 3000); run_ms(15000);
	ok(w.src_mv == 9000 && !dc_global->hv_shorts, "unplugged just before a sleep: not counted");
	start("unstable charger: the source drops out for 0.9 s");
	for (int i = 0; i < 2; i++) { plug(true, 3000); run_ms(8000); ok(w.src_mv == 9000, "9 V at first"); unplug(); run_ms(900); }
	plug(true, 3000); run_ms(15000); ok(w.src_mv == 5000 && dc_global->hv_block, "twice: 5 V");
	start("unstable charger: 9 V turns into 5 V, still connected");
	for (int i = 0; i < 2; i++) { plug(true, 3000); run_ms(8000); w.src_mv = 5000; dc_kick_work(dc_global); run_ms(1000); }
	run_ms(15000); ok(w.src_mv == 5000 && dc_global->hv_block, "twice: 5 V");

	start("other sources");
	plug(false, 3000); run_ms(60000); ok(w.src_mv == 5000 && BULK, "5 V 3 A: both chips");
	unplug(); run_ms(12000); ok(!w.sgm_on, "off when unplugged");
	plug(false, 1500); run_ms(60000); ok(!w.sgm_on, "5 V 1.5 A: main chip alone");
	unplug(); run_ms(45000); plug(false, 500); run_ms(60000); ok(!w.sgm_on, "computer port: main chip alone");
	unplug(); run_ms(45000); w.temp = 47000; plug(true, 3000); run_ms(60000); ok(!w.sgm_on && w.src_mv == 9000, "board 47 C: 9 V, main chip alone");

	start("restart and unload");
	plug(true, 3000); run_ms(60000); dc_global->reboot_nb.notifier_call(&dc_global->reboot_nb, 1, NULL); run_ms(1000);
	ok(!w.sgm_on && w.src_mv == 5000, "off and 5 V at restart");
	printf("%d checks, %d failed\n", checks, fails);
	return fails != 0;
}
