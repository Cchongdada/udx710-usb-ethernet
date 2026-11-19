(() => {
 'use strict';
 const $=id=>document.getElementById(id),DESIGN=new URLSearchParams(location.search).has('design')||document.documentElement.dataset.design==='true';
 const host=location.hostname,control='http://'+host+':9528',API=control+'/cgi-bin/api',TOOLS=control+'/cgi-bin/tools';
 const pages={dashboard:['网络概况','OVERVIEW','蜂窝连接、双栈网络与设备运行状态，一目了然。'],cpeweb:['网口与双栈','CONNECTIVITY','管理连接方式，查看 IPv4 与原生 IPv6 共享状态。'],clients:['局域网设备','LOCAL NETWORK','自动识别你的两张网卡，查看近期连接的设备。'],tfcweb:['流量统计','DATA USAGE','查看每日与每月用量，按需设置流量上限。'],sms:['短信收发','MESSAGES','接收验证信息，也可以直接从设备发送短信。'],forward:['短信转发','FORWARDING','统一管理消息转发渠道与转发记录。'],timerebootweb:['系统与重启','SYSTEM','查看设备状态，安排适合你的重启时间。'],usbmodeweb:['USB 协议','USB DEVICE','选择 USB 直连设备时使用的网络协议。'],diagnostics:['联网诊断','DIAGNOSTICS','分别检查网口、IPv4 和 IPv6，保留可导出的结果。'],atweb:['蜂窝参数','CELLULAR','使用原有基带工具调整移动网络参数。'],atcommand:['AT 控制台','AT CONSOLE','发送指令并查看基带返回的信息。'],clashweb:['ShellCrash','NETWORK TOOLS','打开设备现有的网络工具。'],clashui:['Clash 面板','PROXY DASHBOARD','管理现有代理配置与连接。'],terminalweb:['网页终端','TERMINAL','在设备终端执行维护操作。']};
 pages.dns=['DNS 与地址','DNS','统一管理 IPv4、IPv6 和设备本机的解析策略。'];pages.maintenance=['维护与备份','MAINTENANCE','查看服务健康、运行事件与网口配置。'];
 pages.upnp=['UPnP 端口映射','UPNP','管理局域网自动映射服务，查看当前租约与上游地址。'];
 let upnpDirty=false,pdTimer,adapterSignature='',clientsSignature='';
 let dnsDirty=false;
 let active='dashboard',state=null,lastSample=null,history=[],trafficLoaded=false,scheduleLoaded=false,toastTimer,diagTimer,privateVisible=false;
 function text(id,value){const el=$(id);if(el&&el.textContent!==String(value))el.textContent=value;}
 function toast(message){text('toast',message);$('toast').hidden=false;clearTimeout(toastTimer);toastTimer=setTimeout(()=>$('toast').hidden=true,5500);}
 function formatBytes(n){n=Number(n);if(!Number.isFinite(n))return '—';for(const u of ['B','KB','MB','GB','TB']){if(n<1024||u==='TB')return n.toFixed(n<10?2:1)+' '+u;n/=1024;}}
 function rate(n){return n>=1?n.toFixed(2)+' Mbps':(n*1000).toFixed(1)+' Kbps';}
 function time(){return new Date().toLocaleTimeString('zh-CN',{hour12:false});}
 function route(){
  let key=location.hash.slice(1).replace(/^tabid=/,'');if(!pages[key])key='dashboard';active=key;
  document.querySelectorAll('.page').forEach(el=>el.hidden=el.id!==key+'-section');
  document.querySelectorAll('[data-route]').forEach(el=>el.classList.toggle('active',el.dataset.route===key));
  text('page-title',pages[key][0]);text('breadcrumb',pages[key][0]);text('page-eyebrow',pages[key][1]);text('page-subtitle',pages[key][2]);
  $('sidebar').classList.remove('open');$('scrim').classList.remove('open');
  const frame=document.querySelector('#'+key+'-section iframe[data-port]');
  if(frame&&!frame.getAttribute('src')){
   if(DESIGN){if(key==='cpeweb')frame.src='panel/index.html?design=1&embedded=1';else frame.srcdoc='<body style="font:14px system-ui;padding:36px;color:#61705d"><h2>'+pages[key][0]+'</h2><p>设计稿保留工具容器。实机页面加载设备现有工具。</p></body>';}
   else frame.src='http://'+host+':'+frame.dataset.port+(frame.dataset.path||'/')+(key==='cpeweb'?'?embedded=1':'');
  }
  if(key==='tfcweb'&&!trafficLoaded)loadTraffic();if(key==='timerebootweb'&&!scheduleLoaded)loadSchedule();
  if(key==='diagnostics'&&!DESIGN)loadDiagnosis();if(key==='maintenance')loadEvents();if(key==='upnp')loadUpnpMappings();if(key==='dns')loadPD();
 }
 $('mobile-menu').onclick=()=>{$('sidebar').classList.toggle('open');$('scrim').classList.toggle('open');};$('scrim').onclick=()=>{$('sidebar').classList.remove('open');$('scrim').classList.remove('open');};
 addEventListener('hashchange',route);document.querySelectorAll('[data-external-port]').forEach(el=>el.href='http://'+host+':'+el.dataset.externalPort+(el.dataset.path||'/'));
 addEventListener('message',e=>{const frame=$('cpeweb');if(e.origin!==control||e.source!==frame.contentWindow||e.data?.type!=='codex-cpe-panel-height')return;const h=Number(e.data.height);if(h>250&&h<3000)frame.style.height=(h+24)+'px';});
 function renderChart(){
  const max=Math.max(.1,...history.flatMap(x=>[x.rx,x.tx]));
  const points=type=>history.map((v,i)=>[(i/(Math.max(1,history.length-1)))*600,140-v[type]/max*116]);
  const rx=points('rx'),tx=points('tx');$('chart-rx').setAttribute('points',rx.map(x=>x.join(',')).join(' '));$('chart-tx').setAttribute('points',tx.map(x=>x.join(',')).join(' '));
  $('chart-rx-fill').setAttribute('d',rx.length?'M0 140 L'+rx.map(x=>x.join(' ')).join(' L')+' L600 140 Z':'');
  text('chart-scale',max.toFixed(1)+' Mbps');text('chart-start',history[0]?.label||'开始采样');
 }
 function renderAdapters(s){
  const signature=JSON.stringify([s.adapter,s.speed,s.usb_speed,s.verified8153,s.verified8156,s.verified6_8153,s.verified6_8156]);if(signature===adapterSignature)return;adapterSignature=signature;
  const container=$('adapter-cards');container.replaceChildren();
  for(const id of ['8153','8156']){
   const current=s.adapter===id,ok=s['verified'+id],ok6=s['verified6_'+id];
   const card=document.createElement('article');card.className='adapter'+(current?' current':'');
   const header=document.createElement('header');const title=document.createElement('h3');title.textContent='RTL'+id;header.append(title);const tag=document.createElement('span');tag.className='chip';tag.textContent=current?'当前使用':'可替换网卡';header.append(tag);card.append(header);
   const p=document.createElement('p');p.textContent='USB 设备 ID · 0bda:'+id+' / '+(id==='8153'?'千兆网卡':'2.5G 网卡');card.append(p);
   const verify=document.createElement('small');verify.textContent=(ok?'IPv4 已实测通过':'IPv4 待实测')+' · '+(ok6?'IPv6 已实测通过':'IPv6 待实测');card.append(verify);
   const meta=document.createElement('div');meta.className='adapter-meta';const l=document.createElement('span');l.textContent=current?'链路 '+s.speed+' Mbps':'插入后自动识别';const r=document.createElement('span');r.textContent=current?'USB '+s.usb_speed+' Mbps':'独立驱动匹配';meta.append(l,r);card.append(meta);container.append(card);
  }
 }
 function renderClients(s){
  const signature=JSON.stringify(s.clients||[]);if(signature===clientsSignature)return;clientsSignature=signature;
  const body=$('clients-body');body.replaceChildren();
  for(const client of s.clients||[]){const tr=document.createElement('tr');for(const val of [client.ip,client.mac,'邻居记录']){const td=document.createElement('td');td.textContent=val;td.className='mono';tr.append(td);}body.append(tr);}
  if(!body.children.length){const tr=document.createElement('tr'),td=document.createElement('td');td.colSpan=3;td.className='empty';td.textContent='暂无近期设备记录。设备与通信壳通信后会显示在这里。';tr.append(td);body.append(tr);}
 }
 function renderStatus(s){
  state=s;const ready=s.host&&s.link&&s.wan&&s.forward;
  window.cpeHealthLabel=s.wan?'蜂窝路由就绪':'等待蜂窝网络';
  text('networkStatus',window.cpeHealthLabel);text('top-status',ready?'网口运行中':s.host?'等待网络':'USB 直连');text('rail-status',ready?(s.ipv6?'网口 · 双栈共享':'网口 · IPv4 共享'):s.host?'网口等待连接':'USB 管理模式');
  text('hero-mode',s.host?'网口共享模式':'USB 直连模式');text('ipv4-status',s.host?(s.forward?'共享已开启':'未就绪'):'USB 网络由原系统管理');text('ipv6-status',s.host?(s.ipv6?'原生 IPv6 已开启':'等待 IPv6'):'USB 网络由原系统管理');
  text('link-speed',s.link?s.speed+' Mbps':'未连接');text('active-adapter',s.adapter==='none'?'未接入':'RTL'+s.adapter);
  text('route-wan',s.wan?'默认路由就绪':'等待注册');text('route-adapter',s.adapter==='none'?'未接入网卡':'RTL'+s.adapter);text('route-client',(s.clients||[]).length+' 个近期设备');
  renderUpnp(s);text('wan-gua-address',s.wan_gua||'等待运营商地址');text('lan-gua-prefix',s.ipv6?s.prefix+'::/64':'等待前缀');text('health-alg',s.alg_auto===true?'已开启（继承原固件）':s.alg_auto===false?'未开启':'内核未提供状态');
  text('sys-uptime',$('uptime').textContent);text('hero-band',$('Band').textContent==='—'?'等待频段信息':'BAND '+$('Band').textContent);
  text('last-update','更新于 '+time());renderAdapters(s);renderClients(s);renderAdmin(s);
  const now=performance.now();if(lastSample&&lastSample.adapter===s.adapter){const dt=(now-lastSample.time)/1000;const rx=Math.max(0,s.rx-lastSample.rx)*8/dt/1e6,tx=Math.max(0,s.tx-lastSample.tx)*8/dt/1e6;text('rate-rx',rate(rx));text('rate-tx',rate(tx));history.push({rx,tx,label:time()});history=history.slice(-36);renderChart();}
  lastSample={time:now,rx:s.rx,tx:s.tx,adapter:s.adapter};text('rate-rx-note','累计接收 '+formatBytes(s.rx));text('rate-tx-note','累计发送 '+formatBytes(s.tx));
 }
 async function refresh(){if(DESIGN)return;try{const r=await fetch(API,{cache:'no-store',signal:AbortSignal.timeout(7000)});if(!r.ok)throw Error();renderStatus(await r.json());}catch(e){text('top-status','设备未响应');text('rail-status','管理连接中断');}}
 document.querySelectorAll('[data-refresh]').forEach(el=>el.onclick=()=>{refresh();toast('正在刷新设备列表');});$('refresh-all').onclick=()=>{if(DESIGN){toast('设计稿仅演示，实机会刷新设备数据');return;}refresh();if(active==='tfcweb')loadTraffic();if(active==='timerebootweb')loadSchedule();toast('正在刷新当前数据');};
 async function toolPost(action,payload){
  if(DESIGN){toast('设计稿仅演示，不会修改设备');return {ok:true};}
  if(!state?.token)throw Error('请等待设备状态加载完成');
  const r=await fetch(TOOLS,{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'token='+state.token+'&action='+action+(payload?'&payload='+btoa(payload):''),signal:AbortSignal.timeout(10000)});const s=await r.json();if(!r.ok||!s.ok)throw Error(s.error||'设置失败');return s;
 }
 async function loadTraffic(){
  if(DESIGN){trafficLoaded=true;for(const [id,v] of Object.entries({'traffic-day-total':'1.28 GB','traffic-day-down':'1.16 GB','traffic-day-up':'0.12 GB','traffic-month-total':'32.40 GB','traffic-month-down':'29.60 GB','traffic-month-up':'2.80 GB'}))text(id,v);text('traffic-note','设计稿示例数据');return;}
  try{
   const r=await fetch(TOOLS+'?view=traffic',{cache:'no-store',signal:AbortSignal.timeout(7000)});if(!r.ok)throw Error();const doc=new DOMParser().parseFromString(await r.text(),'text/html');const ps=[...doc.querySelectorAll('h3')];
   for(const [i,key] of ['day','month'].entries()){const p=ps[i]?.nextElementSibling?.textContent||'';const m=p.match(/下载:\s*([^,]+),\s*上传:\s*([^,]+),\s*总流量:\s*(.+)/);if(m){text('traffic-'+key+'-down',m[1]);text('traffic-'+key+'-up',m[2]);text('traffic-'+key+'-total',m[3]);}}
   for(const [id,name] of [['traffic-day-limit','day_limit'],['traffic-month-limit','month_limit']]){const v=doc.querySelector('[name='+name+']')?.value;if(v!==undefined)$(id).value=v;}
   for(const [id,name] of [['traffic-day-enable','day_enable'],['traffic-month-enable','month_enable'],['traffic-flight','flight_mode']])$(id).checked=!!doc.querySelector('[name='+name+']')?.hasAttribute('checked');
   trafficLoaded=true;text('traffic-note','更新于 '+time());
  }catch(e){text('traffic-note','统计服务未响应，稍后可刷新重试');}
 }
 $('traffic-form').onsubmit=async e=>{
  e.preventDefault();if($('traffic-flight').checked&&!DESIGN&&!confirm('启用飞行模式会中断蜂窝网络，仍要保存吗？'))return;
  const payload=[+$('traffic-month-enable').checked,$('traffic-month-limit').value,+$('traffic-day-enable').checked,$('traffic-day-limit').value,+$('traffic-flight').checked].join(',');
  const btn=e.submitter;btn.disabled=true;try{await toolPost('traffic',payload);toast(DESIGN?'设计稿仅演示，不会修改设备':'流量设置已提交');if(!DESIGN)await loadTraffic();}catch(e){toast(e.message);}finally{btn.disabled=false;}
 };
 async function loadSchedule(){
  if(DESIGN){scheduleLoaded=true;$('schedule-time').value='04:00';text('schedule-status','未启用');text('device-clock','2026/11/11 09:30:00');return;}
  try{const r=await fetch('http://'+host+':51888/reboot_config',{signal:AbortSignal.timeout(6000)});if(!r.ok)throw Error();const s=await r.json();$('schedule-enable').checked=!!s.auto_reboot_enabled;$('schedule-time').value=String(s.reboot_hour).padStart(2,'0')+':'+String(s.reboot_minute).padStart(2,'0');document.querySelectorAll('#schedule-days input').forEach((el,i)=>el.checked=!!s.reboot_days[i]);text('schedule-status',s.auto_reboot_enabled?'已启用':'未启用');scheduleLoaded=true;const cr=await fetch('http://'+host+':51888/current_time');const cs=await cr.json();text('device-clock',new Date(cs.current_time).toLocaleString('zh-CN',{hour12:false}));}catch(e){text('schedule-status','计划服务未响应，请刷新重试');}
 }
 $('schedule-form').onsubmit=async e=>{
  e.preventDefault();if(DESIGN){toast('设计稿仅演示，不会修改设备');return;}
  const [h,m]=$('schedule-time').value.split(':').map(Number),days=[...document.querySelectorAll('#schedule-days input')].map(x=>+x.checked);if($('schedule-enable').checked&&!days.some(Boolean)){toast('请选择至少一个重复日期');return;}
  const btn=e.submitter;btn.disabled=true;
  try{const r=await fetch('http://'+host+':51888/set_reboot_config',{method:'POST',headers:{'Content-Type':'text/plain'},body:[+$('schedule-enable').checked,h,m,...days].join(',')});const s=await r.json();if(s.status!=='success')throw Error('保存失败');toast('重启计划已保存');loadSchedule();}catch(e){toast(e.message||'保存失败');}finally{btn.disabled=false;}
 };
 document.querySelectorAll('[data-usb]').forEach(btn=>btn.onclick=async()=>{if(DESIGN){toast('设计稿仅演示，不会修改设备');return;}if(!confirm('该设置用于 USB 直连，下次开机生效。确认保存 '+btn.dataset.usb.replace(/-(temp|perm)$/,'').toUpperCase()+' 协议吗？'))return;btn.disabled=true;try{await toolPost('usb-'+btn.dataset.usb);text('usb-result','协议设置已保存，重新开机后生效；当前网口模式不会立即改变。');toast('USB 协议已保存');}catch(e){toast(e.message);}finally{btn.disabled=false;}});
 async function loadDiagnosis(){
  $('run-diagnostics').disabled=true;
  try{const r=await fetch(TOOLS+'?view=diagnosis',{cache:'no-store'});const s=await r.json();if(s.state==='running'){text('diag-note','诊断进行中…');clearTimeout(diagTimer);diagTimer=setTimeout(loadDiagnosis,1500);return;}
   $('run-diagnostics').disabled=false;
   if(s.state==='done'){for(const [id,val] of [['diag-link',s.link],['diag-v4',s.ipv4],['diag-v6',s.ipv6],['diag-dhcp',s.dhcp]])text(id,val?'正常':'未通过');text('diag-note','最近诊断已完成');text('diag-output','网口链路：'+(s.link?'已连接':'未连接')+'\nIPv4 蜂窝出口：'+(s.ipv4?'HTTP 200':'探测未通过')+'\nIPv6 蜂窝出口：'+(s.ipv6?'HTTP 200':'探测未通过')+'\nDHCP：'+(s.dhcp?'进程运行中':'进程未就绪')+'\n\n说明：公网探测绑定蜂窝出口，不修改拨号与路由。终端端到端连接还受终端代理和路由影响。');}
  }catch(e){$('run-diagnostics').disabled=false;text('diag-note','诊断结果暂不可用');}
 }
 $('run-diagnostics').onclick=async()=>{if(DESIGN){for(const id of ['diag-link','diag-v4','diag-v6','diag-dhcp'])text(id,'示例正常');text('diag-output','设计稿演示\nIPv4 与 IPv6 分别显示实测结果。\n可导出最近服务日志与诊断摘要。');toast('设计稿不执行网络探测');return;}$('run-diagnostics').disabled=true;text('diag-note','诊断进行中…');try{await toolPost('diagnose');text('diag-note','诊断进行中，通常约十秒');setTimeout(loadDiagnosis,1200);}catch(e){toast(e.message);$('run-diagnostics').disabled=false;}};
 $('download-report').onclick=()=>{if(DESIGN){toast('设计稿不导出设备数据');return;}const a=document.createElement('a');a.href=TOOLS+'?view=report';a.target='_blank';a.rel='noopener';a.click();};
 $('show-private').onclick=()=>{privateVisible=!privateVisible;$('device-private').classList.toggle('show-private',privateVisible);text('show-private',privateVisible?'隐藏设备标识':'显示设备标识');};
 function loadLegacy(){
  const link=document.createElement('link');link.rel='stylesheet';link.href='/layui/css/layui.css';document.head.insertBefore(link,document.querySelector('link[href="theme.css"]'));
  const script=document.createElement('script');script.src='/layui/layui.js';script.onload=()=>{const old=document.createElement('script');old.src='legacy.js';document.head.append(old);};document.head.append(script);
 }
 function design(){
  $('design-banner').hidden=false;
  const values={technology:'5G NR',technology2:'5G NR',ISP:'中国联通',Band:'78',ARFCN:'633984',PCI:'216',RSRP:'-89 dBm',temperature:'42.6 °C',simStatus:'SIM 已就绪',uptime:'6 时 29 分',ver:'LINK UI · 2.0',kernel_version:'Linux 4.14.98',qci:'9',dl:'1000 Mbps',ul:'150 Mbps','memory-text':'196 / 512 MB','rsrp-quality':'-89 dBm 较好','rsrq-text':'-10 dB','sinr-text':'18 dB'};
  for(const [id,v] of Object.entries(values))text(id,v);for(const id of ['memory-bar','rsrp-bar','rsrq-bar','sinr-bar'])$(id).style.width='68%';
  renderStatus({mode:'auto',host:true,link:true,wan:true,forward:true,service:true,adapter:'8156',speed:1000,usb_speed:480,rx:1488979456,tx:134217728,mac:'02:00:00:00:15:56',errors:0,ipv6:true,prefix:'2001:db8:100:1',verified8153:true,verified8156:true,verified6_8153:true,verified6_8156:true,dns_mode:'auto',dns4:'221.5.88.88 120.80.80.80',dns6:'2408:8888:0:8888::8 2408:8899:0:8899::8',dhcp:true,dns_pending:false,wan_ipv4:'10.0.0.2',wan_gua:'2001:db8:100:1:18e6:db40:7e3c:a741/64',alg_auto:true,upnp_enabled:false,upnp_running:false,upnp_state:'DISABLED',clients:[{ip:'192.168.67.100',mac:'02:00:00:00:00:01'}]});
  history=Array.from({length:36},(_,i)=>({rx:8+Math.sin(i*.55)*4+(i>15&&i<24?12:0),tx:2+Math.cos(i*.6)*1.3,label:'09:30'}));renderChart();text('rate-rx','18.42 Mbps');text('rate-tx','2.18 Mbps');
  $('networkTableBody').innerHTML='<tr><td>78</td><td>633984</td><td>216</td><td>-89 dBm</td><td>-10 dB</td><td>18 dB</td></tr>';
  document.querySelectorAll('#sms-section button,#forward-section button,#atcommand-section button').forEach(el=>el.onclick=e=>{e.preventDefault();toast('设计稿仅演示，不会执行设备操作');});
 }


 const upnpStates={RUNNING:'运行中',DISABLED:'已关闭',WAITING_WAN:'等待蜂窝网络',WAITING_LAN:'等待局域网连接',RULES_ERROR:'规则初始化失败',START_ERROR:'服务启动失败'};
 function renderUpnp(s){
  if(!upnpDirty)$('upnp-enabled').checked=!!s.upnp_enabled;
  const label=s.upnp_running?'运行中':s.upnp_enabled?(upnpStates[s.upnp_state]||'等待启动'):'已关闭';text('upnp-badge',label);text('upnp-service-state',label);text('upnp-wan-ip',s.wan_ipv4||'等待连接');text('upnp-save-note',s.upnp_enabled?'启用设置已保存':'关闭设置已保存');
  const ip=(s.wan_ipv4||'').split('.').map(Number),privateIP=ip.length===4&&(ip[0]===10||ip[0]===192&&ip[1]===168||ip[0]===172&&ip[1]>=16&&ip[1]<=31||ip[0]===100&&ip[1]>=64&&ip[1]<=127);
  text('upnp-private-note',!s.wan_ipv4?'正在等待上游 IPv4 地址':privateIP?'当前上游是私网 IPv4。UPnP 可以建立通信壳这一层的映射，无法保证穿透运营商上游 NAT；不代表端口已能从公网访问。':'当前上游地址不在常见私网范围，端口公网可达性仍取决于上游路由与防火墙。');
  if(active==='upnp')loadUpnpMappings();
 }
 async function loadUpnpMappings(){
  const body=$('upnp-mappings');body.replaceChildren();
  if(DESIGN||!state?.upnp_running){const tr=document.createElement('tr'),td=document.createElement('td');td.colSpan=6;td.className='empty';td.textContent=state?.upnp_running?'当前暂无活动映射':'UPnP 未运行，没有活动映射';tr.append(td);body.append(tr);return;}
  try{const r=await fetch(TOOLS+'?view=upnp-leases',{cache:'no-store',signal:AbortSignal.timeout(5000)});if(!r.ok)throw Error();const rows=(await r.text()).trim().split('\n').filter(Boolean);for(const line of rows){const a=line.split(':');if(a.length<5)continue;const expires=Number(a[4]);if(expires&&expires<Date.now()/1000)continue;const tr=document.createElement('tr');for(const value of [a[0],a[1],a[2],a[3],expires?new Date(expires*1000).toLocaleString('zh-CN',{hour12:false}):'永久',a.slice(5).join(':')]){const td=document.createElement('td');td.textContent=value;tr.append(td);}body.append(tr);}if(!body.children.length){const tr=document.createElement('tr'),td=document.createElement('td');td.colSpan=6;td.className='empty';td.textContent='当前暂无活动映射';tr.append(td);body.append(tr);}}catch(e){const tr=document.createElement('tr'),td=document.createElement('td');td.colSpan=6;td.className='empty';td.textContent='暂时无法读取映射列表';tr.append(td);body.append(tr);}
 }
 $('upnp-enabled').onchange=()=>{upnpDirty=true;text('upnp-save-note','尚未保存');};$('upnp-refresh-maps').onclick=loadUpnpMappings;
 $('upnp-form').onsubmit=async e=>{e.preventDefault();const btn=e.submitter;btn.disabled=true;try{await toolPost($('upnp-enabled').checked?'upnp-on':'upnp-off');upnpDirty=false;toast(DESIGN?'设计稿仅演示':'UPnP 设置已保存');if(!DESIGN){setTimeout(refresh,1000);setTimeout(refresh,6000);}}catch(e){toast(e.message);}finally{btn.disabled=false;}};
 const pdLabels={'not-tested':'尚未检测',running:'检测中',offered:'发现可提供的 PD 前缀','no-prefix-available':'服务器未提供可用前缀','response-without-prefix':'服务器应答中没有委派前缀','no-response':'未收到 PD 应答','dhcpv6-port-busy':'DHCPv6 端口被占用','no-wan':'等待蜂窝网络','no-interface':'蜂窝接口未就绪','no-link-local':'上游链路地址未就绪','socket-error':'无法创建检测套接字','bind-error':'无法绑定上游接口','send-error':'前缀询问发送失败','checksum-unavailable':'当前内核无法完成检测',error:'检测未完成'};
 async function loadPD(){
  if(DESIGN){text('pd-status','尚未检测');return;}
  $('check-pd').disabled=true;
  try{const r=await fetch(TOOLS+'?view=pd',{cache:'no-store',signal:AbortSignal.timeout(5000)});const p=await r.json();text('pd-status',pdLabels[p.state]||'检测未完成');$('check-pd').disabled=p.state==='running';if(p.state==='running'){clearTimeout(pdTimer);pdTimer=setTimeout(loadPD,1500);}else if(p.state==='offered')text('pd-detail','运营商应答可提供：'+p.prefix+'。当前只做能力检测，没有请求正式租约，也没有改变网口现有分配。');else if(p.state==='no-response')text('pd-detail','本次询问没有收到前缀委派应答。当前继续使用已验证的 /64 共享；检测无回应不等于永久不支持 PD。');}catch(e){text('pd-status','检测结果暂不可用');$('check-pd').disabled=false;}
 }
 $('check-pd').onclick=async()=>{if(DESIGN){text('pd-status','设计稿：只检测，不取得租约');return;}$('check-pd').disabled=true;text('pd-status','检测中');try{await toolPost('check-pd');setTimeout(loadPD,1200);}catch(e){toast(e.message);$('check-pd').disabled=false;}};
 const dnsNames={auto:'运营商自动',ali:'阿里公共 DNS',tencent:'腾讯 DNSPod'};
 const dnsPresets={ali:['223.5.5.5 / 223.6.6.6','2400:3200::1 / 2400:3200:baba::1'],tencent:['119.29.29.29','2402:4e00:: / 2402:4e00:1::']};
 function renderDNSPreview(){const mode=$('dns-provider').value;text('dns-preview',mode==='auto'?'IPv4 与 IPv6 均从当前运营商蜂窝会话获取，不固定公共 DNS。':'IPv4：'+dnsPresets[mode][0]+'；IPv6：'+dnsPresets[mode][1]);}
 function renderAdmin(s){
  const mode=s.dns_mode||'auto';text('summary-ipv4',s.host?'192.168.67.1':'192.168.66.1');text('summary-adapter',s.adapter==='none'?'未接入':'RTL'+s.adapter+' / '+s.speed+' Mbps');text('summary-prefix',s.ipv6?s.prefix+'::/64':'等待 IPv6 前缀');text('summary-dns',dnsNames[mode]);
  if(!dnsDirty)$('dns-provider').value=mode;renderDNSPreview();text('dns-effective-provider',dnsNames[mode]);text('dns-effective4',s.dns4?s.dns4.split(/\s+/).join('\n'):'正在获取');text('dns-effective6',s.dns6?s.dns6.split(/\s+/).join('\n'):'等待运营商 IPv6 DNS');text('dns-save-state',s.host?(s.dns_pending?'等待地址服务应用':'已应用当前策略'):'本机策略已保存，网口配置下次启动生效');
  for(const [id,good,yes,no] of [['health-service',s.service,'运行中','未运行'],['health-dhcp',s.dhcp,'运行中','未就绪'],['health-ipv6',s.ipv6,'已开启','未就绪']]){text(id,good?yes:no);$(id).className=good?'health-good':'health-warn';}text('health-errors',String(s.errors||0)+' 次');$('health-errors').className=s.errors?'health-warn':'';
  let warning='';if(!s.link&&s.host)warning='网线未连接，终端暂时无法获取网口地址。';else if(!s.wan)warning='蜂窝网络尚未建立默认路由，请查看联网诊断。';else if(s.host&&!s.ipv6)warning='IPv4 已就绪，IPv6 尚在等待运营商前缀或地址服务。';
  const temp=parseFloat($('temperature').textContent);if(temp>=75)warning+=(warning?' ':'')+'设备温度较高，请注意散热。';text('dashboard-alert',warning);$('dashboard-alert').hidden=!warning;
 }
 $('dns-provider').onchange=()=>{dnsDirty=true;renderDNSPreview();text('dns-save-state','尚未保存');};
 $('dns-form').onsubmit=async e=>{e.preventDefault();const btn=e.submitter;btn.disabled=true;try{await toolPost('dns-'+$('dns-provider').value);dnsDirty=false;toast(DESIGN?'设计稿仅演示':'DNS 策略已保存，终端续租或重连后使用新 DNS');if(!DESIGN){setTimeout(refresh,1200);setTimeout(refresh,11000);}}catch(e){toast(e.message);}finally{btn.disabled=false;}};
 async function loadEvents(){if(DESIGN){text('events-output','内核接口自检通过\nUSB Host 已启用\n识别 RTL8156\n网口和 DHCP 已就绪\nIPv4 蜂窝转发已就绪\n原生 IPv6 通告已启用');return;}try{const r=await fetch(TOOLS+'?view=events',{cache:'no-store'});if(!r.ok)throw Error();text('events-output',(await r.text()).trim()||'本次启动暂无可显示的运行事件');}catch(e){text('events-output','暂时无法读取运行事件，请稍后刷新');}}
 $('refresh-events').onclick=loadEvents;$('maintenance-refresh').onclick=()=>{refresh();loadEvents();toast(DESIGN?'设计稿仅演示':'正在刷新服务状态');};$('maintenance-report').onclick=()=>$('download-report').click();
 $('reapply-network').onclick=async()=>{try{await toolPost('refresh-network');toast(DESIGN?'设计稿仅演示':'已请求重新应用地址服务，通常十秒内完成');if(!DESIGN)setTimeout(refresh,12000);}catch(e){toast(e.message);}};
 $('export-settings').onclick=async()=>{if(DESIGN){toast('设计稿仅演示，不导出设备配置');return;}try{const r=await fetch(TOOLS+'?view=settings',{cache:'no-store'});const value=await r.json();if(value.schema!==1)throw Error();const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([JSON.stringify(value,null,2)],{type:'application/json'}));a.download='LINK-network-config.json';a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000);text('settings-result','已下载网口模式与 DNS 策略');}catch(e){toast('配置导出失败');}};
 $('import-settings').onclick=()=>{if(DESIGN){toast('设计稿仅演示，不读取配置文件');return;}$('settings-file').click();};
 $('settings-file').onchange=async()=>{const f=$('settings-file').files[0];if(!f)return;try{if(f.size>2048)throw Error('配置文件过大');const c=JSON.parse(await f.text());if(c.schema!==1||!['auto','usb'].includes(c.mode)||!Object.hasOwn(dnsNames,c.dns)||Object.keys(c).some(k=>!['schema','mode','dns'].includes(k)))throw Error('这不是有效的 LINK 网口配置');if(!confirm('恢复连接模式：'+(c.mode==='auto'?'自动网口':'USB 直连')+'，DNS：'+dnsNames[c.dns]+'？连接模式在下次开机生效。'))return;await toolPost('restore',c.mode+','+c.dns);text('settings-result','配置已恢复；连接模式下次开机生效。');toast('网口配置已恢复');setTimeout(refresh,1200);}catch(e){toast(e.message||'恢复失败');}finally{$('settings-file').value='';}};
 const search=$('nav-search');search.oninput=()=>{const q=search.value.trim().toLowerCase();document.querySelectorAll('[data-route]').forEach(a=>a.style.display=a.textContent.toLowerCase().includes(q)?'flex':'none');document.querySelectorAll('.nav-group').forEach(g=>{let n=g.nextElementSibling,visible=false;while(n&&!n.classList.contains('nav-group')){if(n.matches('[data-route]')&&n.style.display!=='none')visible=true;n=n.nextElementSibling;}g.style.display=visible?'':'none';});};
 search.onkeydown=e=>{if(e.key==='Enter'){const a=[...document.querySelectorAll('[data-route]')].find(x=>x.style.display!=='none');if(a)a.click();}if(e.key==='Escape'){search.value='';search.oninput();search.blur();}};
 addEventListener('keydown',e=>{if(e.key==='/'&&!['INPUT','TEXTAREA','SELECT'].includes(document.activeElement.tagName)){e.preventDefault();if(innerWidth<=800){$('sidebar').classList.add('open');$('scrim').classList.add('open');}search.focus();}});
 text('page-date',new Date().toLocaleDateString('zh-CN',{year:'numeric',month:'long',day:'numeric'}));
 if(DESIGN)design();else{loadLegacy();refresh();setInterval(()=>{if(document.visibilityState==='visible')refresh();},5000);}
 route();
})();
