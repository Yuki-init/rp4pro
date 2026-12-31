/* SPDX-License-Identifier: GPL-2.0 */
/* Just enough of the kernel API to compile rp4pro-dualchg.c on the laptop. */
#include <errno.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
typedef uint8_t u8; typedef uint32_t u32;
#define ARRAY_SIZE(a) (sizeof(a) / sizeof((a)[0]))
#define min(a, b) ((a) < (b) ? (a) : (b))
#define max(a, b) ((a) > (b) ? (a) : (b))
#define container_of(p, t, m) ((t *)((char *)(p) - offsetof(t, m)))
#define offsetof(t, m) __builtin_offsetof(t, m)
#define READ_ONCE(x) (x)
#define WRITE_ONCE(x, v) ((x) = (v))
#define xchg(p, v) ({ __typeof__(*(p)) o_ = *(p); *(p) = (v); o_; })
#define EPROBE_DEFER 517
#define IS_ERR(p) ((unsigned long)(p) >= (unsigned long)-4095)
#define IS_ERR_OR_NULL(p) (!(p) || IS_ERR(p))
#define PTR_ERR(p) ((int)(long)(p))
#define EXPORT_SYMBOL_GPL(x)
#define MODULE_DESCRIPTION(x)
#define MODULE_LICENSE(x)
#define MODULE_PARM_DESC(a, b)
#define MODULE_DEVICE_TABLE(a, b)
#define GFP_KERNEL 0
#define HZ 1000
extern unsigned long jiffies;
#define msecs_to_jiffies(m) ((unsigned long)(m))
#define jiffies_to_msecs(j) ((unsigned int)(j))
#define time_before(a, b) ((long)((a) - (b)) < 0)
#define time_before_eq(a, b) ((long)((a) - (b)) <= 0)
#define time_after_eq(a, b) ((long)((a) - (b)) >= 0)
void msleep(unsigned int ms);
/* locks: a mutex taken twice is a deadlock in the kernel, so it aborts here */
struct mutex { int held; };
#define DEFINE_MUTEX(n) struct mutex n
#define mutex_init(m) ((m)->held = 0)
#define mutex_lock(m) do { if ((m)->held++) { puts("DEADLOCK"); abort(); } } while (0)
#define mutex_unlock(m) do { if (--(m)->held) { puts("BAD UNLOCK"); abort(); } } while (0)
struct fwnode_handle { int id; };
struct device_node { struct fwnode_handle fw; };
struct device { struct device *parent; struct device_node *of_node; struct fwnode_handle *fw; void *drv; };
#define dev_fwnode(d) ((d)->fw)
#define dev_get_drvdata(d) ((d)->drv)
struct platform_device { struct device dev; };
#define platform_set_drvdata(p, d) ((p)->dev.drv = (d))
#define platform_get_drvdata(p) ((p)->dev.drv)
void logline(const char *lvl, const char *fmt, ...) __attribute__((format(printf, 2, 3)));
#define dev_info(d, ...) ((void)(d), logline("", __VA_ARGS__))
#define dev_warn(d, ...) ((void)(d), logline("W ", __VA_ARGS__))
#define dev_crit(d, ...) ((void)(d), logline("CRIT ", __VA_ARGS__))
#define dev_err_probe(d, e, ...) ((void)(d), logline("E ", __VA_ARGS__), (e))
void *devm_kzalloc(struct device *d, size_t n, int f);
int devm_add_action_or_reset(struct device *d, void (*fn)(void *), void *data);
struct ratelimit_state { int x; };
#define ratelimit_state_init(r, a, b) ((void)(r))
#define __ratelimit(r) ((void)(r), 1)
struct work_struct { int x; };
struct delayed_work { struct work_struct work; void (*fn)(struct work_struct *); bool on; unsigned long at; };
#define to_delayed_work(w) container_of(w, struct delayed_work, work)
#define INIT_DELAYED_WORK(w, f) ((w)->fn = (f))
#define system_wq 0
#define queue_delayed_work(q, w, d) do { if (!(w)->on) { (w)->on = true; (w)->at = jiffies + (d); } } while (0)
#define mod_delayed_work(q, w, d) do { (w)->on = true; (w)->at = jiffies + (d); } while (0)
#define cancel_delayed_work_sync(w) ((w)->on = false)
struct notifier_block { int (*notifier_call)(struct notifier_block *, unsigned long, void *); int priority; };
#define NOTIFY_OK 1
#define NOTIFY_DONE 0
#define PSY_EVENT_PROP_CHANGED 0
enum { PM_HIBERNATION_PREPARE = 1, PM_POST_HIBERNATION, PM_SUSPEND_PREPARE, PM_POST_SUSPEND, PM_RESTORE_PREPARE, PM_POST_RESTORE };
#define power_supply_reg_notifier(n) ((void)(n), 0)
#define power_supply_unreg_notifier(n) ((void)(n))
#define register_pm_notifier(n) ((void)(n), 0)
#define unregister_pm_notifier(n) ((void)(n))
#define register_reboot_notifier(n) ((void)(n), 0)
#define unregister_reboot_notifier(n) ((void)(n))
enum power_supply_property { POWER_SUPPLY_PROP_ONLINE, POWER_SUPPLY_PROP_CURRENT_MAX, POWER_SUPPLY_PROP_VOLTAGE_MAX,
	POWER_SUPPLY_PROP_INPUT_CURRENT_LIMIT, POWER_SUPPLY_PROP_CONSTANT_CHARGE_CURRENT, POWER_SUPPLY_PROP_STATUS,
	POWER_SUPPLY_PROP_INPUT_VOLTAGE_LIMIT, POWER_SUPPLY_PROP_VOLTAGE_NOW, POWER_SUPPLY_PROP_CONSTANT_CHARGE_VOLTAGE };
#define POWER_SUPPLY_TYPE_BATTERY 1
union power_supply_propval { int intval; };
struct power_supply_desc { int type; };
struct power_supply { struct device dev; const struct power_supply_desc *desc; int which; };
int power_supply_get_property(struct power_supply *p, enum power_supply_property q, union power_supply_propval *v);
struct power_supply *power_supply_get_by_reference(struct fwnode_handle *f, const char *prop);
struct power_supply *power_supply_get_by_name(const char *n);
#define power_supply_put(p) ((void)(p))
struct thermal_zone_device { int x; };
struct thermal_zone_device *thermal_zone_get_zone_by_name(const char *n);
int thermal_zone_get_temp(struct thermal_zone_device *t, int *mc);
struct fwnode_handle *fwnode_find_reference(struct fwnode_handle *f, const char *p, int i);
#define fwnode_handle_put(f) ((void)(f))
struct device_node *of_parse_phandle(struct device_node *n, const char *p, int i);
#define of_node_put(n) ((void)(n))
struct kernel_param { void *arg; };
struct kernel_param_ops { int (*set)(const char *, const struct kernel_param *); int (*get)(char *, const struct kernel_param *); };
static inline int param_set_bool(const char *v, const struct kernel_param *k) { *(bool *)k->arg = *v == 'Y'; return 0; }
static inline int param_get_bool(char *b, const struct kernel_param *k) { (void)b; (void)k; return 0; }
#define module_param_cb(n, o, a, m) const struct kernel_param kp_##n = { a }; const struct kernel_param_ops *ops_##n = o
struct device_attribute { int x; };
struct attribute { int x; };
#define DEVICE_ATTR_RO(n) struct { struct attribute attr; void *f; } dev_attr_##n = { .f = n##_show }
#define ATTRIBUTE_GROUPS(n) static const void *n##_groups[] = { n##_attrs, NULL }
#define sysfs_emit(b, ...) sprintf(b, __VA_ARGS__)
#define DEFINE_SIMPLE_DEV_PM_OPS(n, s, r) struct { int (*suspend)(struct device *), (*resume)(struct device *); } n = { s, r }
#define pm_sleep_ptr(p) (p)
struct of_device_id { const char *compatible; };
struct platform_driver { struct { const char *name; const void *of_match_table, *dev_groups, *pm; bool suppress_bind_attrs; } driver;
	int (*probe)(struct platform_device *); void (*remove)(struct platform_device *); void (*shutdown)(struct platform_device *); };
#define module_platform_driver(d) struct platform_driver *the_driver = &d
