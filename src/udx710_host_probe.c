// Experimental only: must be rebuilt against the exact running kernel.
#include <linux/module.h>
#include <linux/of.h>
#include <linux/extcon.h>
#include <linux/workqueue.h>
#include <linux/jiffies.h>
#include <linux/delay.h>
/* Vendor API exported by this device; absent from upstream 4.14.98 headers. */
extern struct extcon_dev *extcon_find_edev_by_node(struct device_node *node);
static bool enable_host;
module_param(enable_host, bool, 0400);
static unsigned int timeout_s = 30;
module_param(timeout_s, uint, 0400);
static struct extcon_dev *edev;
static int old_usb, old_host;
static bool changed;
static bool keep_host;
static void restore(struct work_struct *work);
static DECLARE_DELAYED_WORK(rollback, restore);
static int keep_host_set(const char *value,const struct kernel_param *kp)
{
 int ret=param_set_bool(value,kp);
 if(ret||!changed) return ret;
 if(keep_host) cancel_delayed_work_sync(&rollback);
 else schedule_delayed_work(&rollback,msecs_to_jiffies(timeout_s*1000));
 pr_info("udx710_probe: keep_host=%d changed=%d\n",keep_host,changed);
 return 0;
}
static const struct kernel_param_ops keep_host_ops={.set=keep_host_set,.get=param_get_bool};
module_param_cb(keep_host,&keep_host_ops,&keep_host,0644);
static void restore(struct work_struct *work)
{
 if (!changed) return;
 extcon_set_state_sync(edev, EXTCON_USB_HOST, false);
 msleep(2000); /* Let the asynchronous DWC3 disconnect worker finish. */
 extcon_set_state_sync(edev, EXTCON_USB, old_usb);
 extcon_set_state_sync(edev, EXTCON_USB_HOST, old_host);
 changed = false;
 pr_info("udx710_probe: previous extcon states restored\n");
}
static int __init probe_init(void)
{
 struct device_node *node;
 int ret;
 node = of_find_node_by_path("/extcon_usb0");
 if (!node) return -ENODEV;
 edev = extcon_find_edev_by_node(node);
 of_node_put(node);
 if (IS_ERR(edev)) return PTR_ERR(edev);
 old_usb = extcon_get_state(edev, EXTCON_USB);
 old_host = extcon_get_state(edev, EXTCON_USB_HOST);
 if (old_usb < 0 || old_host < 0) return -ENODEV;
 pr_info("udx710_probe: usb=%d host=%d enable_host=%d\n", old_usb, old_host, enable_host);
 if (!enable_host) return 0;
 if (timeout_s < 20 || timeout_s > 600) return -EINVAL;
 changed = true;
 if(!keep_host) schedule_delayed_work(&rollback, msecs_to_jiffies(timeout_s * 1000));
 ret = extcon_set_state_sync(edev, EXTCON_USB, false);
 if (!ret) msleep(2000);
 if (!ret) ret = extcon_set_state_sync(edev, EXTCON_USB_HOST, true);
 if (ret) {
  cancel_delayed_work_sync(&rollback);
  restore(NULL);
  return ret;
 }
 return 0;
}
static void __exit probe_exit(void)
{
 cancel_delayed_work_sync(&rollback);
 restore(NULL);
}
module_init(probe_init);
module_exit(probe_exit);
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("UDX710 extcon host experiment with timed rollback; exact ABI required");
