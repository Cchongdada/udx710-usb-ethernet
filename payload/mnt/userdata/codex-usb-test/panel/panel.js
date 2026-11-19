(() => {
 'use strict';
 const $=id=>document.getElementById(id);
 const DESIGN=new URLSearchParams(location.search).has('design');
 if(new URLSearchParams(location.search).has('embedded'))document.body.classList.add('embedded');
 let token='',savedMode='',busy=false,dirty=false,rebooting=false;
 const modes={auto:'自动网口模式',usb:'USB 直连模式'};
 function message(text,error=false){$('message').textContent=text;$('message').className=error?'error':'';}
 function controls(){for(const id of ['save','reboot','refresh'])$(id).disabled=busy||!token||rebooting;document.querySelectorAll('[name=mode]').forEach(x=>x.disabled=busy||rebooting);}
 async function refresh(){
  if(busy||rebooting)return;
  try{
   const r=DESIGN?null:await fetch('cgi-bin/api',{cache:'no-store',signal:AbortSignal.timeout(7000)});if(r&&!r.ok)throw Error('无法读取设备状态');const s=DESIGN?{token:'demo',mode:'auto',host:true,link:true,wan:true,forward:true,ipv6:true,adapter:'8156',prefix:'2408:8459:2290:5fde'}:await r.json();
   token=s.token;savedMode=s.mode;$('saved').textContent='已保存：'+modes[s.mode];
   if(!dirty)document.querySelector('[name=mode][value="'+s.mode+'"]').checked=true;
   $('role').textContent=s.host?'Host（网卡）':'Device（USB 直连）';$('link').textContent=s.host?(s.link?'已连接':'未连接'):'未启用网口';
   $('wan').textContent=s.host&&s.wan&&s.forward?'已开启':'未就绪';
   $('ipv6').textContent=s.ipv6?'已开启':'等待运营商 IPv6';$('adapter').textContent=s.adapter&&s.adapter!=='none'?'RTL'+s.adapter:'未接入';$('prefix').textContent=s.ipv6?'IPv6 前缀：'+s.prefix+'::/64':'IPv6 就绪后自动发布地址与路由';
   $('connection').textContent=s.host?(s.link&&s.wan&&s.forward?'网口共享中':'网口等待连接'):'USB 直连中';$('connection').className='badge'+(s.host&&s.link&&s.wan&&s.forward?' good':'');
   $('address').textContent=s.host?'网口管理：192.168.67.1:9527 · 电脑自动获取 IP':'USB 管理：192.168.66.1:9527';
   controls();
   // Keep the surrounding dashboard compact on desktop and tall enough on phones.
   if(!DESIGN)parent.postMessage({type:'codex-cpe-panel-height',height:document.querySelector('main').offsetHeight},'http://'+location.hostname+':9527');
  }catch(e){message('状态读取失败，请确认设备已连接后重试。',true);}
 }
 async function post(action){
  if(DESIGN){message("设计稿仅演示，不修改设备");return {ok:true};}
  const r=await fetch('cgi-bin/api',{method:'POST',headers:{'Content-Type':'application/x-www-form-urlencoded'},body:'action='+action+'&token='+token,signal:AbortSignal.timeout(10000)});const s=await r.json();if(!r.ok||!s.ok)throw Error(s.error||'操作失败');return s;
 }
 document.querySelectorAll('[name=mode]').forEach(x=>x.addEventListener('change',()=>{dirty=true;message('尚未保存，当前连接不会改变。');}));
 $('refresh').onclick=refresh;
 $('save').onclick=async()=>{
  const selected=document.querySelector('[name=mode]:checked');if(!selected)return;
  busy=true;controls();try{await post(selected.value);dirty=false;message('已保存为'+modes[selected.value]+'，下次开机生效。当前连接保持不变。');}catch(e){message(e.message,true);}finally{busy=false;controls();await refresh();}
 };
 $('reboot').onclick=()=>{
  if(dirty){message('请先保存选择的模式，再重启设备。',true);return;}
  $('confirm').showModal();
 };
 $('cancel').onclick=()=>$('confirm').close();
 $('confirm-reboot').onclick=async()=>{
  if(DESIGN){$('confirm').close();message('设计稿仅演示，不重启设备');return;}
  $('confirm').close();busy=true;controls();try{await post('reboot');rebooting=true;message('重启指令已发送。请等待设备重新上线；切换 USB 模式后按接线说明连接电脑。');}catch(e){message(e.message,true);}finally{busy=false;controls();}
 };
 refresh();setInterval(refresh,10000);
})();
