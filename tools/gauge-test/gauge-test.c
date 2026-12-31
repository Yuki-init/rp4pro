// SPDX-License-Identifier: GPL-2.0
/*
 * Host test for drivers/power/supply/rp4pro_gauge_math.h: replays battery
 * starts with a known charge and checks what the gauge makes of them.
 * Built by run.sh; -DOLD builds it against the header before the settle time.
 */
#include <stdio.h>
#include <stdlib.h>
#include "rp4pro_gauge_math.h"

static const struct rp4g_ocv_pt T[] = {
	{4333000,100},{4210000,95},{4152000,90},{4098000,85},{4046000,80},{4000000,75},{3945000,70},
	{3906000,65},{3869000,60},{3835000,55},{3806000,50},{3780000,45},{3761000,40},{3743000,35},
	{3730000,30},{3715000,25},{3700000,20},{3681000,15},{3658000,10},{3622000,5},{3556000,0} };
#define N (int)(sizeof(T) / sizeof(T[0]))
#define R 116000
#define Q 5000000000LL	/* nAh */

static int pct2uv(double p)
{
	for (int i = 1; i < N; i++)
		if (p >= T[i].pct)
			return T[i].uv + (p - T[i].pct) / (T[i-1].pct - T[i].pct) * (T[i-1].uv - T[i].uv);
	return T[N-1].uv;
}

/* load in uA (positive = into the battery) at time t */
typedef int (*load_fn)(int t);
static int boot(int t) { return t < 10 ? -2374000 : t < 40 ? -900000 - (t * 7919 % 5) * 100000 : -600000; }
static int boot_chg(int t) { return t < 10 ? -1100000 : 1170000; }
static int idle(int t) { (void)t; return -90000; }
static int spiky(int t) { return (t / 10) % 2 ? -2000000 : -300000; }

static int run(const char *name, double start, load_fn load, int secs, int tol)
{
	struct rp4g_cal c = { 1000, RP4G_REF_RFG_UOHM };
	struct rp4g_state s = { .q_full_nah = Q };
	double truth = start / 100 * Q, car = 0;
	int ring[6], n = 0, idx = 0, pct = -1, worst = 0;

	for (int t = 4; t <= secs; t++) {
		int i = load(t);

		truth += i / 3.6; car += i / 3.6 / RP4G_CAR_LSB_NAH;
		if (t != 4 && (t - 4) % 10)
			continue;
		int v = pct2uv(truth * 100 / Q) + (int)((long long)i * R / 1000000), ocv;
		for (int k = 0; k < (t == 4 ? 6 : 1); k++) {
			ring[idx] = v; idx = (idx + 1) % 6; if (n < 6) n++;
		}
		if (t == 4)
			continue;	/* the driver's first call only looks */
		struct rp4g_in in = { .car = (u32)(s32)car, .v_uv = v, .i_ua = i, .dt_s = 10,
				      .chg = i > 0 ? RP4G_CHARGING : RP4G_DISCHARGING };
#ifdef OLD
		long long sum = 0;
		for (int k = 0; k < n; k++) sum += ring[k];
		ocv = rp4g_ocv_uv(sum / n, i, R);
#else
		(void)ring;
		ocv = rp4g_ocv_push(&s, rp4g_ocv_uv(v, i, R));
#endif
		rp4g_step(&s, &c, &in, rp4g_ocv2bp(T, N, ocv));
		pct = rp4g_report_pct(&s, in.chg);
		int e = abs(pct - (int)(truth * 100 / Q + .5));
		if (e > worst) worst = e;
	}
	int real = (int)(truth * 100 / Q + .5), ok = worst <= tol;

	printf("%-4s %-34s real %3d%%  gauge %3d%%  worst error %2d\n", ok ? "ok" : "FAIL", name, real, pct, worst);
	return !ok;
}

int main(void)
{
	int bad = 0;

	bad += run("start on battery at 21%", 21, boot, 1800, 1);
	bad += run("start on battery at 45%", 45, boot, 1800, 1);
	bad += run("start on battery at 90%", 90, boot, 1800, 1);
	bad += run("start on battery at 3%", 3, boot, 200, 1);
	bad += run("start on a charger at 15%", 15, boot_chg, 3600, 1);
	bad += run("module loaded while idle at 35%", 35, idle, 3600, 1);
	bad += run("load jumping 0.3-2 A at 60%", 60, spiky, 3600, 1);
	printf("%d of 7 failed\n", bad);
	return bad != 0;
}
