// SPDX-License-Identifier: GPL-2.0
/*
 * BrainAFK URMA simulator for PoC runtimes.
 *
 * This module registers one synthetic ubcore_device so uburma can create
 * /dev/uburma/<dev_name>. It intentionally implements only the minimal device
 * lifecycle and context operations needed to make user-visible URMA entrypoints
 * exist. UDMA hardware behavior, SVA, DMA and transport data movement remain
 * unsupported and observable through debugfs.
 */

#include <linux/atomic.h>
#include <linux/debugfs.h>
#include <linux/err.h>
#include <linux/init.h>
#include <linux/module.h>
#include <linux/netdevice.h>
#include <linux/seq_file.h>
#include <linux/slab.h>
#include <linux/string.h>
#include <net/net_namespace.h>
#include <ub/urma/ubcore_types.h>
#include <ub/urma/ubcore_uapi.h>

#define URMA_SIM_DEV_NAME "brainafk_urma0"
#define URMA_SIM_DRIVER_NAME "brainafk_urma_sim"

extern int ubcore_register_device(struct ubcore_device *dev);
extern void ubcore_unregister_device(struct ubcore_device *dev);

static struct ubcore_device *sim_dev;
static struct dentry *urma_sim_dir;
static atomic_t alloc_ucontext_cnt = ATOMIC_INIT(0);
static atomic_t free_ucontext_cnt = ATOMIC_INIT(0);
static atomic_t create_jfc_cnt = ATOMIC_INIT(0);
static atomic_t destroy_jfc_cnt = ATOMIC_INIT(0);
static atomic_t rearm_jfc_cnt = ATOMIC_INIT(0);
static atomic_t user_ctl_unsupported_cnt = ATOMIC_INIT(0);
static atomic_t next_jfc_id = ATOMIC_INIT(0);
static bool sim_registered;

static void urma_sim_fill_attr(struct ubcore_device_attr *attr)
{
	memset(attr, 0, sizeof(*attr));
	attr->port_cnt = 1;
	attr->port_attr[0].max_mtu = UBCORE_MTU_4096;
	attr->dev_cap.max_eid_cnt = 1;
	attr->dev_cap.max_jfc = 16;
	attr->dev_cap.max_jfs = 16;
	attr->dev_cap.max_jfr = 16;
	attr->dev_cap.max_jetty = 16;
	attr->dev_cap.max_jfc_depth = 16;
	attr->dev_cap.max_jfs_depth = 16;
	attr->dev_cap.max_jfr_depth = 16;
	attr->dev_cap.max_jfs_sge = 4;
	attr->dev_cap.max_jfr_sge = 4;
	attr->dev_cap.max_msg_size = 4096;
	attr->dev_cap.max_read_size = 4096;
	attr->dev_cap.max_write_size = 4096;
	attr->dev_cap.max_ue_cnt = 0;
	attr->dev_cap.max_upi_cnt = 1;
	attr->dev_cap.max_netaddr_cnt = 1;
	attr->dev_cap.page_size_cap = PAGE_SIZE;
	attr->virtualization = true;
	attr->tp_maintainer = false;
}

static int urma_sim_query_device_attr(struct ubcore_device *dev,
				      struct ubcore_device_attr *attr)
{
	if (!dev || !attr)
		return -EINVAL;

	urma_sim_fill_attr(attr);
	return 0;
}

static int urma_sim_query_device_status(struct ubcore_device *dev,
					struct ubcore_device_status *status)
{
	int i;

	if (!dev || !status)
		return -EINVAL;

	memset(status, 0, sizeof(*status));
	for (i = 0; i < UBCORE_MAX_PORT_CNT; i++) {
		status->port_status[i].state = UBCORE_PORT_ACTIVE;
		status->port_status[i].active_mtu = UBCORE_MTU_4096;
		status->port_status[i].active_speed = UBCORE_SP_400G;
		status->port_status[i].active_width = UBCORE_LINK_X16;
	}
	return 0;
}

static int urma_sim_config_device(struct ubcore_device *dev,
				  struct ubcore_device_cfg *cfg)
{
	if (!dev || !cfg)
		return -EINVAL;

	return 0;
}

static struct ubcore_ucontext *
urma_sim_alloc_ucontext(struct ubcore_device *dev, uint32_t eid_index,
			struct ubcore_udrv_priv *udrv_data)
{
	struct ubcore_ucontext *uctx;

	if (!dev || eid_index != 0)
		return ERR_PTR(-EINVAL);

	uctx = kzalloc(sizeof(*uctx), GFP_KERNEL);
	if (!uctx)
		return ERR_PTR(-ENOMEM);

	atomic_set(&uctx->use_cnt, 1);
	atomic_inc(&alloc_ucontext_cnt);
	return uctx;
}

static int urma_sim_free_ucontext(struct ubcore_ucontext *uctx)
{
	if (!uctx)
		return -EINVAL;

	atomic_inc(&free_ucontext_cnt);
	kfree(uctx);
	return 0;
}

static int urma_sim_user_ctl(struct ubcore_device *dev,
			     struct ubcore_user_ctl *user_ctl)
{
	atomic_inc(&user_ctl_unsupported_cnt);
	return -EOPNOTSUPP;
}

static struct ubcore_jfc *urma_sim_create_jfc(struct ubcore_device *dev,
					      struct ubcore_jfc_cfg *cfg,
					      struct ubcore_udata *udata)
{
	struct ubcore_jfc *jfc;

	if (!dev || !cfg || cfg->depth > dev->attr.dev_cap.max_jfc_depth)
		return ERR_PTR(-EINVAL);

	jfc = kzalloc(sizeof(*jfc), GFP_KERNEL);
	if (!jfc)
		return ERR_PTR(-ENOMEM);

	jfc->id = (uint32_t)atomic_inc_return(&next_jfc_id);
	jfc->jfc_cfg = *cfg;
	jfc->jfc_cfg.depth = cfg->depth ? cfg->depth : 1;
	atomic_inc(&create_jfc_cnt);
	return jfc;
}

static int urma_sim_destroy_jfc(struct ubcore_jfc *jfc)
{
	if (!jfc)
		return -EINVAL;

	atomic_inc(&destroy_jfc_cnt);
	kfree(jfc);
	return 0;
}

static int urma_sim_rearm_jfc(struct ubcore_jfc *jfc, bool solicited_only)
{
	if (!jfc)
		return -EINVAL;

	atomic_inc(&rearm_jfc_cnt);
	return 0;
}

static struct ubcore_ops urma_sim_ops = {
	.owner = THIS_MODULE,
	.driver_name = URMA_SIM_DRIVER_NAME,
	.abi_version = 0,
	.query_device_attr = urma_sim_query_device_attr,
	.query_device_status = urma_sim_query_device_status,
	.config_device = urma_sim_config_device,
	.alloc_ucontext = urma_sim_alloc_ucontext,
	.free_ucontext = urma_sim_free_ucontext,
	.create_jfc = urma_sim_create_jfc,
	.destroy_jfc = urma_sim_destroy_jfc,
	.rearm_jfc = urma_sim_rearm_jfc,
	.user_ctl = urma_sim_user_ctl,
};

static int urma_sim_mark_eid_ready(struct ubcore_device *dev)
{
	if (!dev || !dev->eid_table.eid_entries)
		return -EINVAL;

	spin_lock(&dev->eid_table.lock);
	memset(&dev->eid_table.eid_entries[0].eid, 0,
	       sizeof(dev->eid_table.eid_entries[0].eid));
	dev->eid_table.eid_entries[0].eid.raw[UBCORE_EID_SIZE - 1] = 1;
	dev->eid_table.eid_entries[0].eid_index = 0;
	dev->eid_table.eid_entries[0].net = &init_net;
	dev->eid_table.eid_entries[0].valid = true;
	spin_unlock(&dev->eid_table.lock);
	return 0;
}

static int urma_sim_register_device(void)
{
	int ret;

	sim_dev = kzalloc(sizeof(*sim_dev), GFP_KERNEL);
	if (!sim_dev)
		return -ENOMEM;

	strscpy(sim_dev->dev_name, URMA_SIM_DEV_NAME, sizeof(sim_dev->dev_name));
	sim_dev->ops = &urma_sim_ops;
	sim_dev->transport_type = UBCORE_TRANSPORT_UB;
	urma_sim_fill_attr(&sim_dev->attr);

	ret = ubcore_register_device(sim_dev);
	if (ret)
		goto free_dev;

	ret = urma_sim_mark_eid_ready(sim_dev);
	if (ret)
		goto unregister_dev;

	sim_registered = true;
	pr_info("brainafk urma_sim registered ubcore device %s\n",
		URMA_SIM_DEV_NAME);
	return 0;

unregister_dev:
	ubcore_unregister_device(sim_dev);
	sim_dev = NULL;
	return ret;

free_dev:
	kfree(sim_dev);
	sim_dev = NULL;
	return ret;
}

static void urma_sim_unregister_device(void)
{
	if (!sim_registered || !sim_dev)
		return;

	ubcore_unregister_device(sim_dev);
	sim_dev = NULL;
	sim_registered = false;
}

static int urma_sim_status_show(struct seq_file *m, void *v)
{
	seq_printf(m, "profile=basic_uburma\n");
	seq_printf(m, "dev_name=%s\n", URMA_SIM_DEV_NAME);
	seq_printf(m, "ubcore_provider_registered=%s\n",
		   sim_registered ? "true" : "false");
	seq_printf(m, "uburma_device_expected=/dev/uburma/%s\n",
		   URMA_SIM_DEV_NAME);
	seq_printf(m, "alloc_ucontext_count=%d\n",
		   atomic_read(&alloc_ucontext_cnt));
	seq_printf(m, "free_ucontext_count=%d\n",
		   atomic_read(&free_ucontext_cnt));
	seq_printf(m, "create_jfc_count=%d\n",
		   atomic_read(&create_jfc_cnt));
	seq_printf(m, "destroy_jfc_count=%d\n",
		   atomic_read(&destroy_jfc_cnt));
	seq_printf(m, "rearm_jfc_count=%d\n",
		   atomic_read(&rearm_jfc_cnt));
	seq_printf(m, "user_ctl_unsupported_count=%d\n",
		   atomic_read(&user_ctl_unsupported_cnt));
	seq_printf(m, "supported_ops=query_device_attr,query_device_status,config_device,alloc_ucontext,free_ucontext,create_jfc,destroy_jfc,rearm_jfc\n");
	seq_printf(m, "unsupported_ops=user_ctl,token_id,segment,jfs,jfr,jetty,mmap,poll_jfc,completion_data,udma_sva,dma_data_movement\n");
	seq_printf(m, "udma_sva_supported=false\n");
	seq_printf(m, "real_hardware_supported=false\n");
	return 0;
}

static int urma_sim_status_open(struct inode *inode, struct file *file)
{
	return single_open(file, urma_sim_status_show, inode->i_private);
}

static const struct file_operations urma_sim_status_fops = {
	.owner = THIS_MODULE,
	.open = urma_sim_status_open,
	.read = seq_read,
	.llseek = seq_lseek,
	.release = single_release,
};

static int __init urma_sim_init(void)
{
	int ret;

	ret = urma_sim_register_device();
	if (ret)
		return ret;

	urma_sim_dir = debugfs_create_dir("brainafk_urma_sim", NULL);
	debugfs_create_file("status", 0444, urma_sim_dir, NULL,
			    &urma_sim_status_fops);
	pr_info("brainafk urma_sim loaded\n");
	return 0;
}

static void __exit urma_sim_exit(void)
{
	debugfs_remove_recursive(urma_sim_dir);
	urma_sim_unregister_device();
	pr_info("brainafk urma_sim unloaded\n");
}

module_init(urma_sim_init);
module_exit(urma_sim_exit);

MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("BrainAFK URMA ubcore/uburma simulation provider");
