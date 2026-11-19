#include <linux/module.h>
#include <linux/etherdevice.h>
#include <linux/if_arp.h>
#include <linux/skbuff.h>
#include <linux/usb.h>
#include <linux/slab.h>
static int abi_poll(struct napi_struct *napi,int budget) { return 0; }
static netdev_tx_t abi_xmit(struct sk_buff *skb,struct net_device *dev) { dev_kfree_skb_any(skb);return NETDEV_TX_OK; }
static const struct net_device_ops abi_netops={.ndo_start_xmit=abi_xmit};
static int __init abi_init(void) {
 struct net_device *n; struct sk_buff *s; void *p,*q,*raw_mac; int ok=1,regret;
 struct sockaddr sa = { .sa_family = ARPHRD_ETHER };
 const unsigned char mac[6] = { 0x02,0x10,0x20,0x30,0x40,0x50 };
 struct napi_struct *napi;
 struct urb *urb;
 n=alloc_etherdev(64); if(!n)return -ENOMEM;
 memcpy(&raw_mac,((char *)n)+760,sizeof(raw_mac));
#define CHECK(test,label) do { if(!(test)){pr_err("CODEX_ABI_SELFTEST FAIL %s\n",label);ok=0;} else pr_info("CODEX_ABI_SELFTEST PASS %s\n",label); } while(0)
 CHECK(sizeof(*n)==2048,"netdev-size");
 CHECK(offsetof(struct net_device,dev_addr)==760,"mac-pointer-offset");
 CHECK(n->dev_addr&&n->dev_addr==raw_mac,"allocated-mac-pointer");
 CHECK(n->mtu==1500&&n->min_mtu==68&&n->max_mtu==1500,"mtu-fields");
 CHECK(n->addr_len==6&&n->hard_header_len==14&&n->type==ARPHRD_ETHER,"ethernet-fields");
 CHECK((n->flags&(IFF_BROADCAST|IFF_MULTICAST))==(IFF_BROADCAST|IFF_MULTICAST),"interface-flags");
 CHECK(netdev_priv(n)==((char *)n)+2048,"private-data-offset");
 if(n->dev_addr&&n->dev_addr==raw_mac) {
  memcpy(sa.sa_data,mac,6);
  CHECK(eth_mac_addr(n,&sa)==0&&ether_addr_equal(n->dev_addr,mac),"core-mac-write-read");
 }
 napi=kzalloc(4096,GFP_KERNEL);
 if(!napi){free_netdev(n);return -ENOMEM;}
 netif_napi_add(n,napi,abi_poll,64);
 CHECK(napi->dev==n&&napi->poll==abi_poll&&napi->weight==64,"napi-registration-layout");
 netif_napi_del(napi);
 synchronize_net();
 kfree(napi);
 if(ok) {
  strlcpy(n->name,"cdxab%d",IFNAMSIZ);
  n->netdev_ops=&abi_netops;
  netif_carrier_off(n);
  regret=register_netdev(n);
  CHECK(regret==0,"netdev-registration");
  if(!regret) {
   CHECK(n->ifindex>0&&n->reg_state==NETREG_REGISTERED,"registered-device-fields");
   unregister_netdev(n);
  }
 }
 free_netdev(n);
 s=alloc_skb(256,GFP_KERNEL); if(!s)return -ENOMEM;
 CHECK(offsetof(struct sk_buff,len)==120&&offsetof(struct sk_buff,mark)==168&&offsetof(struct sk_buff,data)==208,"skb-core-offsets");
 p=skb_put(s,16);
 CHECK(s->len==16&&s->data==p,"skb-put-layout");
 q=skb_pull(s,8);
 pr_info("CODEX_ABI_SELFTEST skb-pull len=%u q_delta=%ld data_delta=%ld data_eq=%d\n",s->len,q?(long)((unsigned long)q-(unsigned long)p):-999L,(long)((unsigned long)s->data-(unsigned long)p),s->data==q);
 CHECK(s->len==8&&s->data==q&&q==((char *)p)+8,"skb-pull-layout");
 kfree_skb(s);
 urb=usb_alloc_urb(0,GFP_KERNEL);
 if(!urb)return -ENOMEM;
 CHECK(urb->anchor_list.next==&urb->anchor_list&&refcount_read(&urb->kref.refcount)==1,"urb-allocation-layout");
 usb_get_urb(urb);
 CHECK(refcount_read(&urb->kref.refcount)==2,"urb-reference-layout");
 usb_free_urb(urb);
 usb_free_urb(urb);
 pr_info("CODEX_ABI_SELFTEST RESULT=%s\n",ok?"PASS":"FAIL");
 return ok?0:-EINVAL;
}
static void __exit abi_exit(void) { }
module_init(abi_init);module_exit(abi_exit);MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("UDX710 allocation-only ABI checks; no USB role or hardware changes");
