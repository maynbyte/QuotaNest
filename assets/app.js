"use strict";
const $=id=>document.getElementById(id);
const esc=v=>String(v==null?'':v).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/"/g,'&quot;').replace(/>/g,'&gt;');
const uid=()=>Date.now().toString(36)+Math.random().toString(36).slice(2,9);
const db=JSON.parse(Native.load()||'{"rows":[],"history":[]}');
let rateData=null;
let demo=false,state=db,screen='home',tab='home',focusId='',group='manual',subMode='manual',selected='',pending=null,timer;
let importState={text:'',targetId:'',fallback:'',entries:[],choices:[]};
const busy=new Set();
const apiTokens=p=>p==='openai'||p==='anthropic';
const isFeed=r=>Boolean(r&&r.feedUrl);
const feedHost=u=>{try{return new URL(u).host}catch(e){return String(u||'')}};
const title=r=>r.p==='custom'?r.label:providers[r.p][0];
const caption=r=>r.p==='custom'?units[r.unit]:r.label||({router:'Key spending',deep:'Account balance',openai:'Monthly tokens',anthropic:'Monthly tokens'}[r.p]||units[r.unit]);
const full=r=>title(r)+(r.p==='custom'?'':' · '+caption(r));
const active=()=>state.rows.find(r=>r.id===focusId);
const upcoming=()=>state.rows.filter(r=>r.next>Date.now()).sort((a,b)=>a.next-b.next);
const stale=r=>r.live&&r.next&&r.next<=Date.now();
function stamp(t){return new Date(t).toLocaleString('en-US',{month:'short',day:'numeric',hour:'numeric',minute:'2-digit'})}
function toast(s){
  clearTimeout(timer);$('toast').textContent=s;timer=setTimeout(()=>$('toast').textContent='',3700);
}
function persist(){
  if(!demo&&!Native.save(JSON.stringify(db)))toast('Could not save changes. Check available storage.');
}
function record(r,action){
  state.history.unshift({p:r.p,id:r.id,name:full(r),action,at:Date.now(),value:summary(r)});
  state.history.length=Math.min(state.history.length,240);
}
function summary(r){
  let t=fmt(r.used,r.unit);
  if(r.unit==='percent')return t+' used';
  if(capped(r))t+=' / '+fmt(r.limit,r.unit);
  if(!['USD','CNY'].includes(r.unit))t+=' '+r.unit;
  return t+(r.balance?' available':'');
}
function rollover(){
  let change=false;
  state.rows.forEach(r=>{if(advance(r,Date.now())){record(r,'Scheduled reset');change=true;}});
  if(change)persist();
  return change;
}
function button(action,label,icon='',cls='primary',arg=''){
  return `<button type="button" class="${cls}" data-do="${action}" data-v="${esc(arg)}">${icon?ic(icon,18):''}<span>${esc(label)}</span></button>`;
}
function iconBtn(action,icon,label,cls=''){
  return `<button type="button" data-do="${action}" aria-label="${label}" class="icon ${cls}">${ic(icon,22)}</button>`;
}
const note=(s,i='info')=>`<div class="note">${ic(i,17)}<div>${esc(s)}</div></div>`;
const data=(k,v)=>`<div class="data"><span>${esc(k)}</span><b>${esc(v)}</b></div>`;
const heading=(t,d='')=>`<div class="top"><h1>${esc(t)}</h1>${d?`<p>${esc(d)}</p>`:''}</div>`;
const empty=(i,h,d)=>`<div class="box empty">${ic(i,30)}<h3>${h}</h3><p>${d}</p></div>`;
const count=t=>`<span data-count="${t}">${countdown(t)}</span>`;
function header(){
  return `<header><div class="word row">${brand()}QuotaNest</div><div class="row end">${!demo?iconBtn('smartImport','clip','Smart import from text or clipboard'):''}${state.rows.some(r=>r.live)?iconBtn('refresh','refresh','Refresh connected accounts',busy.size?'spin':''):''}${iconBtn('help','info','About usage and privacy')}</div></header>`+
    (demo?`<div class="demo"><b>Sample data</b>${button('exit','Exit demo','','text')}</div>`:'');
}
const bar=t=>`<header>${iconBtn('back','back','Go back','start')}<h2 class="pageTitle">${esc(t)}</h2></header>`;
const nav=()=>`<nav>${[['home','Overview'],['clock','Resets'],['history','Activity']].map(([k,l])=>`<button data-do="tab" data-v="${k}" class="${tab===k?'on':''}"><div>${ic(k,21)}</div>${l}</button>`).join('')}</nav>`;
function list(ps,action){
  return `<div class="box list">${ps.map(p=>`<button class="item" data-do="${action}" data-v="${p}">${logo(p)}<div class="grow"><h3>${providers[p][0]}</h3><p>${apiTokens(p)?'Token usage · Admin key':p==='router'?'Key spending · Sign in or use a key':p==='deep'?'Balance · API key':p==='custom'?'Set a custom allowance or JSON feed':p==='antigravity'?'Model quotas · Smart paste or JSON sync':p==='copilot'?'Credits or requests · Smart paste or JSON sync':p==='cursor'?'Usage or spending · Smart paste or JSON sync':'Session or weekly · Smart paste or JSON sync'}</p></div>${ic('next',18)}</button>`).join('')}</div>`;
}
function intro(){
  return `<section class="hero">${orbit()}<div class="copy"><div class="eyebrow">Usage tracker</div><h1>Know your<br>AI limits.</h1><p>See what’s left and when your limits reset.</p>${button('add','Add provider','plus','mint')}</div></section>
    <div class="title"><h2>Connect an API</h2>${button('demo','Try demo','','text')}</div>${list(linked,'api')}
    <div class="title"><h2>Track a subscription</h2>${button('smartImport','Smart import','clip','text')}</div>
    ${list(personal,'manual')}`;
}
function meter(r){
 if(!capped(r))return '';
 let n=ratio(r),color=n>=100?'#d44c61':n>=80?'#e48b37':providers[r.p][1];
 return `<div class="meter" role="progressbar" aria-label="Usage" aria-valuemin="0" aria-valuemax="100" aria-valuenow="${Math.min(100,Math.max(n,0))}"><div style="width:${Math.min(100,Math.max(0,n))}%;background:${color}"></div></div>`;
}
function card(r){
  let n=ratio(r),isOld=stale(r);
  return `<button class="card" data-do="detail" data-v="${r.id}">
  <div class="row">${logo(r.p)}<div class="grow"><h3>${esc(title(r))}</h3><div class="small">${r.live?'<i class="dot"></i>':''}${esc(caption(r))} · ${r.live?(isFeed(r)?'Auto':'API'):'Manual'}</div></div>
  <strong class="percent ${n>=100?'bad':n>=80?'warn':''}">${isOld?'—':capped(r)?pct(r):ic('next')}</strong></div>
  ${isOld?'':meter(r)}
  <div class="between capline ${!capped(r)||isOld?'extra':''}"><span class="caption">${esc(isOld?'Previous window':r.unit==='percent'?num(+(100-r.used).toFixed(5))+'% left':summary(r))}</span>
  <span class="caption">${isOld?'Refresh needed':r.next?ic('clock',14)+count(r.next):'No reset'}</span></div>
  ${r.error?'<div class="bad extra small">Sync failed · Tap for details</div>':busy.has(r.id)?'<div class="extra small">Refreshing…</div>':''}</button>`;
}
function overview(){
  if(!state.rows.length)return intro();
  let r=upcoming()[0],warn=state.rows.filter(a=>!stale(a)&&ratio(a)>=80).length;
  return (r?`<button class="hero" data-do="detail" data-v="${r.id}">${orbit()}<div class="copy"><div class="eyebrow">${ic('clock',15)}${apiTokens(r.p)&&!capped(r)?'Next period':'Next reset'}</div><h1>${count(r.next)}</h1><h3>${esc(full(r))}</h3><p>${stamp(r.next)}</p></div></button>`:
  `<section class="hero">${orbit()}<div class="copy"><div class="eyebrow">Overview</div><h1>${state.rows.length} tracker${state.rows.length===1?'':'s'}</h1><p>${warn?warn+' at 80% or above':'No upcoming resets'}</p></div></section>`)+
  `<div class="title"><h2>Your providers</h2>${button(demo?'exit':'add',demo?'Use my data':'Add provider','plus','text')}</div>`+
  state.rows.map(card).join('');
}
function schedule(){
  let items=upcoming(),due=state.rows.filter(stale);
  return heading('Reset schedule','Times are shown in your device’s time zone.')+
   (due.length?note('Previous reporting window ended. Refresh to load the new usage.')+due.map(card).join(''):'')+
   (items.length?items.map(r=>`<button class="card" data-do="detail" data-v="${r.id}"><div class="between"><b>${stamp(r.next)}</b><span class="tag">${count(r.next)}</span></div><div class="row spaced">${logo(r.p)}<div class="grow"><h3>${esc(full(r))}</h3><p>${cycles[r.cycle]} · ${r.live?(isFeed(r)?'Auto sync':apiTokens(r.p)?(capped(r)?'Personal budget':'Reporting period'):'Key limit'):'Manual schedule'}</p></div>${ic('next')}</div></button>`).join(''):empty('clock','No upcoming resets','Choose a reset date when you add or edit a tracker.'))+
   (demo?'':button('add','Add provider','plus','secondary'));
}
function events(h){
  return h.length?`<div class="box list">${h.map(e=>`<div class="event">${logo(e.p)}<div class="grow"><b>${esc(e.name)}</b><p>${esc(e.action)} · ${esc(e.value)}</p><small>${stamp(e.at)}</small></div></div>`).join('')}</div>`:empty('history','No activity yet','Manual updates, smart imports, resets and synced usage will appear here.');
}
function activity(){return heading('Activity','Recent changes on this device.')+events(state.history)}
function picker(){
 return bar('Add provider')+heading('How do you use AI?')+
 `<div class="segment">${button('group','Subscription','',''+(group==='manual'?'on':''),'manual')}${button('group','API account','',group==='api'?'on':'','api')}</div>`+
 (group==='manual'?`<p class="top">Track a consumer plan with Smart Share/Paste or an automatic HTTPS JSON endpoint.</p>${!demo?button('smartImport','Smart import from clipboard / text','clip','secondary'):''}${list(personal,'manual')}`:`<p class="top">Connect directly to a reporting API. Your subscription is tracked separately.</p>${list(linked,'api')}`);
}
function profile(p,sub){
 return `<div class="row">${logo(p)}<div class="grow"><h2>${esc(providers[p][0])}</h2><p>${esc(sub)}</p></div></div>`;
}
function input(id,name,value='',placeholder='',attrs=''){
 return `<label for="${id}">${esc(name)}</label><input id="${id}" value="${esc(value)}" placeholder="${esc(placeholder)}" ${attrs}>`;
}
const select=(id,name,entries,v)=>`<label for="${id}">${name}</label><select id="${id}">${Object.entries(entries).map(([k,l])=>`<option value="${k}" ${v===k?'selected':''}>${esc(l)}</option>`).join('')}</select>`;
const dashboard=p=>p==='custom'||p==='antigravity'?'':button('open',p==='gemini'?'Open Gemini':linked.includes(p)?'Open provider site':'Open provider dashboard','out','text',p);
function apiForm(r){
 const p=r?r.p:selected;
 return bar(r?'Edit connection':'Connect account')+`<div class="box">${profile(p,'API reporting')}<p class="spaced">${providers[p][2]}</p>${dashboard(p)}</div>`+
 input('label','Account label (optional)',r?r.label:'','e.g. Personal','maxlength="40"')+
 (apiTokens(p)?input('limit','Monthly token budget (optional)',r&&r.limit!=null?r.limit:'','e.g. 1000000','inputmode="numeric"')+'<p class="hint">A personal target for the UTC calendar month. It does not change or enforce your API rate limit.</p>':'')+
 (r?button('saveApi','Save changes','check','primary spaced')+button('replace','Replace API key','lock','secondary'):
 note('The app encrypts keys with Android Keystore and contacts only the selected provider. It refreshes while open.','lock')+
 (p==='router'?button('oauth','Sign in with OpenRouter','out')+'<p class="hint">Creates a new key that can spend credits. Its usage starts at zero. To see existing spending, use your existing key below.</p>':'')+
 button('key',apiTokens(p)?'Connect with admin key':'Connect with API key','link',p==='router'?'secondary':'primary'))+
 '<div id="connectStatus" role="status" class="hint"></div>';
}
function manualForm(r){
 const p=r?r.p:selected,u=r?r.unit:'percent',cy=r?r.cycle:'none',auto=subMode==='feed';
 return bar(r?'Edit tracker':'Track a subscription')+
 `<div class="segment">${button('subMode','Manual / Smart','',auto?'':'on','manual')}${button('subMode','Auto-sync URL','',auto?'on':'','feed')}</div>`+
 (auto?
  `<div class="box">${profile(p,'Automatic JSON sync')}<p class="extra">Poll your own HTTPS JSON endpoint every 5 minutes while open and on resume, just like an API account.</p>${dashboard(p)}</div>`+
  input('label',p==='custom'?'Provider name':'Limit label (optional)',r?r.label:'',p==='custom'?'e.g. My AI':'e.g. 5-hour limit or Weekly','maxlength="40"')+
  input('feedUrl','HTTPS JSON endpoint URL',r&&r.feedUrl?r.feedUrl:'','https://your-host.example/quota.json','type="url" inputmode="url" maxlength="2048"')+
  input('feedKey','Entry key (optional)',r&&r.feedKey?r.feedKey:'','e.g. codex-5h (for multi-tracker JSON)','maxlength="60"')+
  select('feedAuth','Endpoint authentication',{none:'No token',bearer:'Bearer token (Keystore encrypted)'},r&&r.hasToken?'bearer':'none')+
  `<p class="hint">Expected JSON object (or array under <code>"trackers"</code>):</p><code class="code">{"used":42,"limit":100,"unit":"percent","cycle":"five","resets_at":"2026-12-27T18:00:00Z"}</code>`+
  note('Optional Bearer tokens are encrypted with Android Keystore and sent only to your HTTPS endpoint.','lock')+
  (r&&isFeed(r)?button('saveFeed','Save & sync','check','primary spaced')+(r.hasToken?button('replaceFeedToken','Replace Bearer token','lock','secondary'):''):button('connectFeed','Connect & sync','link','primary spaced'))+
  '<div id="connectStatus" role="status" class="hint"></div>'
 :
  `<div class="box">${profile(p,'Manual or Smart paste')}<p class="extra">${providers[p][2]}</p>${dashboard(p)}${!demo?button('smartImport','Smart import from clipboard / text','clip','text'):''}</div>`+
  input('label',p==='custom'?'Provider name':'Limit label',r?r.label:'',p==='custom'?'e.g. My AI':'e.g. 5-hour limit or Weekly','maxlength="40"')+
  select('unit','Measure usage in',units,u)+
  `<div id="limits" ${u==='percent'?'hidden':''}>${input('limit','Limit (optional)',r&&u!=='percent'&&r.limit!=null?r.limit:'','No fixed limit','inputmode="decimal"')}</div>`+
  select('mode','Value shown by provider',{used:'Used',left:'Remaining'},'used')+
  input('used','Current amount',r?r.used:'','0','inputmode="decimal" maxlength="80"')+
  `<p class="hint" id="pctHint" ${u==='percent'?'':'hidden'}>You can also paste a single value like “74% left”.</p>`+
  select('cycle','Reset schedule',cycles,cy)+
  `<div id="schedule" ${cy==='none'?'hidden':''}>${input('when','Next reset · Device time',r&&r.next?inputTime(r.next):'','','type="datetime-local"')}
  <p class="hint">Use the time from your provider. Scheduled resets set local usage to zero. Choose One time for a window that restarts with your first prompt.</p></div>`+
  button('saveManual',r?'Save changes':'Add tracker','check','primary spaced'));
}
function detail(r){
 let old=stale(r),n=ratio(r),rest=capped(r)?+(r.limit-r.used).toFixed(6):null,feed=isFeed(r);
 return bar('Tracker details')+`<div class="box"><div class="row">${logo(r.p)}<div class="grow"><h2>${esc(title(r))}</h2><p>${esc(caption(r))}</p></div>${iconBtn('edit','edit','Edit tracker')}</div>
 <div class="big">${fmt(r.used,r.unit)}</div><p>${old?'Previous window · ':''}${r.balance?'Available balance':r.unit==='percent'?'Used':(r.unit==='USD'||r.unit==='CNY'?'Spent':units[r.unit]+' used')}</p>
 ${meter(r)}
 ${capped(r)?data(apiTokens(r.p)?'Personal budget':'Limit',fmt(r.limit,r.unit))+data(rest<0?'Over limit':'Remaining',fmt(Math.abs(rest),r.unit)):r.balance?'':data('Limit','Not set')}
 ${r.next?data(old?'Window ended':'Next reset',stamp(r.next))+data(cycles[r.cycle]+(r.live&&!feed?' · UTC':''),countdown(r.next)).replace('<b>',old?'<b>':'<b data-count="'+r.next+'">'):data('Reset','None')}
 ${feed?data('Auto-sync host',feedHost(r.feedUrl)):''}
 ${r.live&&r.extra&&r.extra.length?r.extra.map(x=>data(x[0],x[1])).join(''):''}
 ${data(r.live?'Last synced':r.reset?'Estimated reset':'Last entry',stamp(r.updated))}</div>`+
 (r.error?note(r.error):old?note('This window has ended. Refresh to check the new usage.'):n>=100?note('You reached the tracked limit.'):n>=80?note('You have used '+pct(r)+' of this limit.'):'')+
 (r.live?button('sync',busy.has(r.id)?'Refreshing…':'Refresh now','refresh')+note(feed?'Auto-synced subscription. Checks your HTTPS JSON endpoint every 5 minutes while open and on resume.':providers[r.p][2]):button('log','Update usage','plus')+(!demo?button('smartImportFor','Smart paste / import','clip','secondary',r.id):'')+
 note(r.reset?'The schedule reset this local counter. Check your provider, share/paste usage text, or enable Auto-sync URL in Edit.':'Tap Smart paste or Share text from your provider to auto-fill usage and reset time, or configure an Auto-sync URL in Edit.'))+
 (apiTokens(r.p)?button('rates','View model rate limits','history','secondary'):'')+dashboard(r.p)+
 `<h2 class="rule">Recent changes</h2>${events(state.history.filter(e=>e.id===r.id).slice(0,5))}`+
 button('remove',r.live&&!feed?'Disconnect account':'Remove tracker','','danger');
}
function logForm(r){
 return bar('Update usage')+`<div class="box">${profile(r.p,caption(r))}${data('Current',summary(r))}${dashboard(r.p)}</div>`+
 select('mode','Update method',Object.assign({used:'Set total used'},capped(r)?{left:'Set remaining'}:{},{add:'Add to current usage'}),'used')+
 input('used',units[r.unit],'',r.unit==='percent'?'e.g. 45':'0','inputmode="decimal" maxlength="80"')+
 (r.unit==='percent'?'<p class="hint">You can paste “45% used” or “55% left”.</p>':'')+button('saveLog','Save usage','check','primary spaced')+(!demo?button('smartImportFor','Smart paste / import','clip','secondary',r.id):'')+button('edit','Edit limit, reset, or auto-sync','edit','secondary');
}
function importPreviewHtml(){
 const entries=importState.entries;
 if(!entries.length){
  return importState.text.trim()?note('No usage percentage, ratio, or currency amount found yet. Include text like "74% left · resets in 2h 15m", "142 / 300 requests", or "$12 / $20".'):
  '<p class="hint">Tip: From any browser or app, select your usage text and choose <b>Share → QuotaNest</b>, or copy it and tap <b>Paste from clipboard</b>.</p>';
 }
 const subs=db.rows.filter(r=>!linked.includes(r.p));
 const provEntries=Object.fromEntries(personal.map(k=>[k,providers[k][0]]));
 return `<div class="title"><h2>Detected reading${entries.length===1?'':'s'} (${entries.length})</h2></div>`+
  entries.map((e,i)=>{
   const c=importState.choices[i]||{target:'new',provider:e.p||'custom',label:e.label||''};
   const showProv=c.target==='new'?c.provider:(subs.find(x=>x.id===c.target)?.p||e.p||'custom');
   const sum=e.unit==='percent'?`${num(e.used)}% used (${num(+(100-e.used).toFixed(5))}% left)`:`${fmt(e.used,e.unit)}${e.limit!=null?' / '+fmt(e.limit,e.unit):''}${['USD','CNY'].includes(e.unit)?'':' '+e.unit}`;
   const targetOpts=subs.map(x=>`<option value="${x.id}" ${c.target===x.id?'selected':''}>Update: ${esc(full(x))}</option>`).join('')+
    `<option value="new" ${c.target==='new'?'selected':''}>Create new tracker</option>`;
   return `<div class="box"><div class="row">${logo(showProv)}<div class="grow"><h3>${esc(e.label||providers[showProv][0])}</h3><p>${esc(sum)}</p></div><span class="tag">${esc(e.raw)}</span></div>`+
    data('Reset',e.next?`${stamp(e.next)} (${countdown(e.next)})`:'Keep existing / None')+
    `<label for="impT${i}">Apply to</label><select id="impT${i}" data-imp-target="${i}">${targetOpts}</select>`+
    (c.target==='new'?`<label for="impP${i}">Provider</label><select id="impP${i}" data-imp-prov="${i}">${Object.entries(provEntries).map(([k,l])=>`<option value="${k}" ${c.provider===k?'selected':''}>${esc(l)}</option>`).join('')}</select>`+
     `<label for="impL${i}">${c.provider==='custom'?'Provider name':'Limit label'}</label><input id="impL${i}" data-imp-label="${i}" value="${esc(c.label)}" placeholder="${c.provider==='custom'?'e.g. My AI':'e.g. 5-hour limit or Weekly'}" maxlength="40">`:'')+
    `</div>`;
  }).join('')+
  button('applyImport',entries.length>1?`Apply ${entries.length} updates`:'Apply update','check','primary spaced');
}
function importPage(){
 return bar('Smart import')+
  `<div class="box"><p>Share or paste usage text from ChatGPT, Codex <code>/status</code>, Claude, Gemini, GitHub Copilot, or Cursor. QuotaNest extracts usage and reset times automatically.</p>${button('pasteClip','Paste from clipboard','clip','secondary extra')}</div>`+
  `<label for="importText">Usage text</label><textarea id="importText" placeholder="e.g. 5-hour limit: 64% left (resets in 2h 15m)&#10;Weekly: 82% left (resets Jan 3 at 09:00)">${esc(importState.text)}</textarea>`+
  `<div id="importPreview">${importPreviewHtml()}</div>`;
}
function help(){
 return bar('About QuotaNest')+heading('Usage and privacy')+
 [['Subscriptions','Track consumer plans three ways: enter values manually, share or paste usage text from your provider for instant Smart Import, or connect an optional HTTPS JSON auto-sync endpoint to refresh automatically every 5 minutes while open.'],
 ['API connections','Usage is checked on connection, when you refresh, and about every 5 minutes while open. Reports may lag. QuotaNest does not send prompts. An API account is separate from a chat plan.'],
 ['Limits and resets','API token budgets restart at the start of each UTC month. OpenRouter uses the key’s own cycle. Manual and smart-imported schedules follow the device clock. Auto-sync endpoints report their own reset timestamp.'],
 ['Data on this phone','Account labels, reports and up to 240 changes are kept in private app storage. Saved API keys and auto-sync Bearer tokens are encrypted using Android Keystore. Remove a tracker to erase its saved credential and local history.'],
 ['Version 1.1','Independent tracker. No affiliation with the listed providers.']].map(([k,v])=>`<div class="box"><h3>${k}</h3><p class="extra">${v}</p></div>`).join('');
}
function render(reset=true){
 const r=active(),root=['home','clock','history'].includes(screen);
 if(root)tab=screen;
 let content;
 switch(screen){
 case 'home':content=overview();break;
 case 'clock':content=schedule();break;
 case 'history':content=activity();break;
 case 'detail':content=detail(r);break;
 case 'rates':content=ratePage(r);break;
 case 'log':content=logForm(r);break;
 case 'import':content=importPage();break;
 case 'help':content=help();break;
 case 'picker':content=picker();break;
 case 'edit':content=linked.includes(r.p)?apiForm(r):manualForm(r);break;
 case 'api':content=apiForm();break;
 case 'manual':content=manualForm();break;
 case 'remove':content=bar('Confirm removal')+heading('Remove '+title(r)+'?',r.live&&!isFeed(r)?'This erases the saved key and local tracker history. Revoke the key separately at the provider.':isFeed(r)&&r.hasToken?'This erases the tracker, its saved Bearer token, and local history.':'This erases the tracker and its local history.')+button('delete','Remove from phone','','danger')+button('back','Keep tracker','','secondary');break;
 }
 $('app').className=root?'main':'';
 $('app').innerHTML=root?header()+content+nav():content;
 if(reset)window.scrollTo(0,0);
}
function go(s){screen=s;render()}
function goBack(){
 if(pending){toast('Please wait for the connection check.');return true;}
 if(screen==='home'){if(demo){endDemo();return true;}return false;}
 if(['clock','history'].includes(screen))go('home');
 else if(screen==='import')go(importState.targetId&&active()?'detail':tab);
 else if(['manual','api'].includes(screen))go('picker');
 else if(['edit','log','remove','rates'].includes(screen))go('detail');
 else go(tab);
 return true;
}
function startDemo(){
 const now=Date.now();
 state={rows:[],history:[]};demo=true;
 for(let [p,label,used,limit,unit,cycle,time] of [
   ['codex','5-hour limit',64,100,'percent','once',2.31],
   ['claude','Weekly',82,100,'percent','weekly',57],
   ['gemini','Session',35,100,'percent','once',4.6],
   ['custom','Token budget',148200,300000,'tokens','monthly',130]]){
   const r={id:uid(),p,label,used,limit,unit,cycle,next:now+time*3600000,updated:now,live:false};
   r.anchor=new Date(r.next).getDate();state.rows.push(r);record(r,'Sample reading');
 }
 go('home');
}
function endDemo(){demo=false;state=db;rollover();go('home');resumeApp()}
function limitValue(u){
 if(u==='percent')return 100;
 let s=$('limit').value.trim();
 if(!s)return null;
 let val=readAmount(s,u,'used',null,0);
 if(!val)throw Error('Enter a positive limit or leave the limit blank.');
 return val;
}
function saveManual(r){
 const label=$('label').value.trim(),p=r?r.p:selected;
 if(!label&&p==='custom')throw Error('Enter the name of your provider.');
 const unit=$('unit').value,limit=limitValue(unit),mode=$('mode').value,
 used=readAmount($('used').value.trim()||'0',unit,mode,limit,0),
 cycle=$('cycle').value,next=cycle==='none'?0:new Date($('when').value).getTime();
 if(cycle!=='none'&&(!Number.isFinite(next)||next<=Date.now()))throw Error('Choose a future reset date and time.');
 const wasFeed=r&&isFeed(r);
 const row={id:r?r.id:uid(),p,label,unit,limit,used,next,cycle,anchor:r&&r.next===next?r.anchor:new Date(next).getDate(),updated:Date.now(),live:false,feedUrl:'',feedKey:'',hasToken:false,error:'',extra:[]};
 if(wasFeed)Native.forget(r.id,r.p);
 if(r)Object.assign(r,row);else state.rows.push(row);
 record(row,r?'Edited tracker':'Added tracker');persist();go(r?'detail':'home');toast(r?'Changes saved':'Tracker added');
}
function config(r){
 let p=r?r.p:selected, row=Object.assign({},r||{p,id:uid(),live:true},{label:$('label').value.trim()});
 if(apiTokens(p))row.limit=limitValue('tokens');
 return row;
}
function connect(r,oauth){
 if(demo||pending)return;
 if(r&&busy.has(r.id))throw Error('Wait for the current refresh to finish.');
 const row=config(r);
 pending={row,editing:!!r};
 $('connectStatus').textContent='Waiting for a secure connection…';
 document.querySelectorAll('button,input,select').forEach(b=>b.disabled=true);
 Native.connect(row.id,row.p,oauth);
}
function connectFeed(r,forceTokenPrompt=false){
 if(demo||pending)return;
 if(r&&busy.has(r.id))throw Error('Wait for the current refresh to finish.');
 const p=r?r.p:selected,label=$('label').value.trim(),feedUrl=$('feedUrl').value.trim(),feedKey=$('feedKey').value.trim();
 const withToken=$('feedAuth').value==='bearer';
 if(!label&&p==='custom')throw Error('Enter the name of your provider.');
 if(!/^https:\/\/\S+$/i.test(feedUrl))throw Error('Enter a valid HTTPS endpoint URL without spaces.');
 const row=Object.assign({},r||{id:uid(),p,unit:'percent',limit:100,used:0,cycle:'none',next:0},{
  label,feedUrl,feedKey,hasToken:withToken,live:true,error:''
 });
 const keepToken=Boolean(withToken&&!forceTokenPrompt&&r&&r.hasToken);
 pending={row,editing:!!r,keepToken};
 $('connectStatus').textContent='Checking auto-sync endpoint…';
 document.querySelectorAll('button,input,select').forEach(b=>b.disabled=true);
 if(keepToken)Native.syncFeed(row.id,row.feedUrl,true);
 else Native.connectFeed(row.id,row.feedUrl,withToken);
}
function defaultImportChoices(entries,targetId,fallback){
 const subs=db.rows.filter(r=>!linked.includes(r.p));
 const usedIds=new Set();
 return entries.map((e,idx)=>{
  let target='new';
  if(targetId&&idx===0&&subs.some(x=>x.id===targetId)){
   target=targetId;usedIds.add(targetId);
  }else{
   const p=e.p||fallback;
   const lbl=(e.label||'').toLowerCase();
   let hit=lbl&&subs.find(x=>!usedIds.has(x.id)&&(!p||x.p===p)&&String(x.label||'').toLowerCase()===lbl);
   if(!hit&&p&&entries.length===1){
    const sameProv=subs.filter(x=>!usedIds.has(x.id)&&x.p===p);
    if(sameProv.length===1)hit=sameProv[0];
   }
   if(hit){target=hit.id;usedIds.add(hit.id);}
  }
  const prov=e.p||fallback||'custom';
  return {target,provider:prov,label:e.label||(prov==='custom'?'Subscription':'')};
 });
}
function openImport(text='',targetId='',fallback=''){
 if(demo){demo=false;state=db;rollover();}
 const parsed=parseSmartText(text,Date.now(),fallback||null);
 importState={
  text:String(text||''),targetId:targetId||'',fallback:fallback||'',
  entries:parsed.entries,choices:defaultImportChoices(parsed.entries,targetId||'',fallback||parsed.provider||'')
 };
 go('import');
}
function reparseImport(text){
 importState.text=String(text||'');
 const parsed=parseSmartText(importState.text,Date.now(),importState.fallback||null);
 importState.entries=parsed.entries;
 importState.choices=defaultImportChoices(parsed.entries,importState.targetId,importState.fallback||parsed.provider||'');
 const box=$('importPreview');
 if(box)box.innerHTML=importPreviewHtml();
}
function applyImport(){
 if(!importState.entries.length)throw Error('Paste or share usage text first.');
 const now=Date.now();
 let lastId='',updatedCount=0,createdCount=0;
 importState.entries.forEach((e,i)=>{
  const c=importState.choices[i]||{target:'new',provider:e.p||'custom',label:e.label||''};
  const existing=c.target!=='new'?db.rows.find(x=>x.id===c.target):null;
  if(existing){
   existing.unit=e.unit;
   existing.limit=e.limit;
   existing.used=e.used;
   if(e.next>now){
    existing.next=e.next;
    existing.cycle=e.cycle!=='none'?e.cycle:(existing.cycle!=='none'?existing.cycle:'once');
    existing.anchor=new Date(e.next).getDate();
   }
   existing.updated=now;
   existing.reset=false;
   existing.error='';
   record(existing,'Imported usage');
   lastId=existing.id;updatedCount++;
  }else{
   const prov=personal.includes(c.provider)?c.provider:'custom';
   const lbl=String(c.label||'').trim().slice(0,40)||(prov==='custom'?'Subscription':'');
   const row={
    id:uid(),p:prov,label:lbl,unit:e.unit,limit:e.limit,used:e.used,
    next:e.next>now?e.next:0,cycle:e.next>now?(e.cycle!=='none'?e.cycle:'once'):'none',
    anchor:e.next>now?new Date(e.next).getDate():1,updated:now,live:false
   };
   db.rows.push(row);
   record(row,'Imported tracker');
   lastId=row.id;createdCount++;
  }
 });
 persist();
 const total=updatedCount+createdCount;
 if(total===1&&lastId){focusId=lastId;go('detail');}
 else go('home');
 toast(total===1?'Usage imported':`Imported ${total} readings`);
}
function onSharedText(text){
 openImport(text,'','');
 const n=importState.entries.length;
 toast(n?`Found ${n} reading${n===1?'':'s'} from shared text`:'Shared text ready — review below');
}
function syncNow(r){
 if(!r||!r.live||busy.has(r.id)||demo||pending&&pending.row.id===r.id)return;
 busy.add(r.id);
 if(isFeed(r))Native.syncFeed(r.id,r.feedUrl,!!r.hasToken);
 else Native.sync(r.id,r.p);
}
function syncAll(force=false){
 if(demo||pending)return;
 const was=busy.size;
 db.rows.filter(r=>r.live&&(force||Date.now()-(r.lastAttempt||r.updated)>300000||stale(r)&&Date.now()-(r.lastAttempt||0)>300000)).forEach(syncNow);
 if(busy.size!==was)refreshView();
}
function refreshView(){
 if(['home','clock','history','detail'].includes(screen))render(false);
}
function received(id,raw,error){
 const adding=pending&&pending.row.id===id;
 const r=adding?pending.row:db.rows.find(x=>x.id===id);
 busy.delete(id);
 if(!r)return;
 let fresh;
 if(!error){
  try{fresh=isFeed(r)?parseFeedReport(r,JSON.parse(raw),Date.now()):parseReport(r,JSON.parse(raw),Date.now());}
  catch(e){error=isFeed(r)&&e&&e.message?e.message:'Report format not recognized. Last reading kept.';}
 }
 if(adding){
  const editing=pending.editing,keepToken=pending.keepToken;pending=null;
  document.querySelectorAll('button,input,select').forEach(b=>b.disabled=false);
  if(!error){
   const accepted=isFeed(r)?(keepToken||Native.acceptFeed(id,!!r.hasToken)):Native.accept(id,r.p);
   if(!accepted)error='Could not save the encrypted credential.';
  }
  if(error){
   const st=$('connectStatus');if(st)st.textContent=error==='cancel'?'':error;
   if(error!=='cancel')toast(error);
   return;
  }
  if(editing)Object.assign(active(),fresh);else db.rows.push(fresh);
  record(fresh,editing?'Reconnected':isFeed(r)?'Auto-sync connected':'Connected');persist();go(editing?'detail':'home');toast(isFeed(r)?'Auto-sync connected':'Account connected');
 }else{
  r.lastAttempt=Date.now();
  if(error)r.error=error;
  else{
   if(r.used!==fresh.used||r.limit!==fresh.limit||r.next!==fresh.next)record(fresh,'Synced usage');
   Object.assign(r,fresh);
  }
  persist();refreshView();
  if(!busy.size&&!demo)toast(db.rows.some(x=>x.error)?'Some providers need attention':'Usage refreshed');
 }
}
document.addEventListener('click',e=>{
 const b=e.target.closest('button[data-do]');if(!b||pending)return;
 const a=b.dataset.do,v=b.dataset.v,r=active();
 try{
  switch(a){
   case 'back':goBack();break;
   case 'help':go('help');break;
   case 'demo':startDemo();break;
   case 'exit':endDemo();break;
   case 'add':group='manual';go('picker');break;
   case 'group':group=v;render();break;
   case 'subMode':subMode=v;render(false);break;
   case 'tab':go(v);break;
   case 'manual':selected=v;group='manual';subMode='manual';focusId='';go('manual');break;
   case 'api':selected=v;group='api';focusId='';go('api');break;
   case 'detail':focusId=v;go('detail');break;
   case 'open':Native.open(v);break;
   case 'edit':subMode=isFeed(r)?'feed':'manual';go('edit');break;
   case 'log':case 'remove':go(a);break;
   case 'smartImport':openImport('','',screen==='manual'||screen==='edit'?(r?r.p:selected):'');break;
   case 'smartImportFor':{
    const target=db.rows.find(x=>x.id===v)||r;
    openImport('',target?target.id:'',target?target.p:'');
    break;
   }
   case 'pasteClip':{
    const clip=Native.readClipboard?Native.readClipboard():'';
    if(!clip||!clip.trim()){toast('Clipboard is empty. Copy usage text first or type below.');break;}
    const ta=$('importText');if(ta)ta.value=clip;
    reparseImport(clip);
    toast(importState.entries.length?`Found ${importState.entries.length} reading${importState.entries.length===1?'':'s'}`:'Pasted text — check format');
    break;
   }
   case 'applyImport':applyImport();break;
   case 'saveManual':saveManual(screen==='edit'?r:null);break;
   case 'connectFeed':case 'saveFeed':connectFeed(screen==='edit'?r:null,false);break;
   case 'replaceFeedToken':connectFeed(r,true);break;
   case 'saveLog':{
    if(advance(r,Date.now())){record(r,'Scheduled reset');persist();go('detail');toast('Window reset. Check the current amount.');break;}
    r.used=readAmount($('used').value,r.unit,$('mode').value,r.limit,r.used);
    r.reset=false;r.updated=Date.now();record(r,'Updated');persist();go('detail');toast('Usage saved');break;
   }
   case 'saveApi':Object.assign(r,config(r));record(r,'Edited tracker');persist();go('detail');break;
   case 'key':case 'oauth':case 'replace':connect(a==='replace'?r:null,a==='oauth');break;
   case 'rates':loadRates(r,'');break;
   case 'project':loadRates(r,v);break;
   case 'sync':syncNow(r);render(false);break;
   case 'refresh':syncAll(true);break;
   case 'delete':
    if(r.live||isFeed(r))Native.forget(r.id,r.p);
    state.rows=state.rows.filter(x=>x.id!==r.id);state.history=state.history.filter(x=>x.id!==r.id);
    persist();if(demo&&!state.rows.length)endDemo();else go('home');toast('Tracker removed');break;
  }
 }catch(ex){toast(ex.message||'Check your entry and try again.');}
});
document.addEventListener('input',e=>{
 if(e.target.id==='importText'){reparseImport(e.target.value);return;}
 if(e.target.dataset.impLabel!=null){
  const idx=Number(e.target.dataset.impLabel);
  if(importState.choices[idx])importState.choices[idx].label=e.target.value;
 }
});
document.addEventListener('change',e=>{
 if(e.target.dataset.impTarget!=null){
  const idx=Number(e.target.dataset.impTarget);
  if(importState.choices[idx]){
   importState.choices[idx].target=e.target.value;
   const box=$('importPreview');if(box)box.innerHTML=importPreviewHtml();
  }
  return;
 }
 if(e.target.dataset.impProv!=null){
  const idx=Number(e.target.dataset.impProv);
  if(importState.choices[idx]){
   importState.choices[idx].provider=e.target.value;
   const box=$('importPreview');if(box)box.innerHTML=importPreviewHtml();
  }
  return;
 }
 if(e.target.id==='unit'){
  $('limits').hidden=e.target.value==='percent';$('pctHint').hidden=e.target.value!=='percent';
  $('used').value='';$('limit').value='';
 }
 if(e.target.id==='cycle'){
  const c=e.target.value;
  $('schedule').hidden=c==='none';
  if(c!=='none'){
   let d=new Date();
   if(c==='monthly')d.setMonth(d.getMonth()+1,1);
   if(c==='daily'||c==='weekly')d.setDate(d.getDate()+(c==='weekly'?7:1));
   if(c==='five'||c==='once')d.setHours(d.getHours()+5);
   else d.setHours(0,0,0,0);
   $('when').value=inputTime(+d);
  }
 }
});
function tick(){
 if(document.hidden)return;
 if(!['log','edit','import'].includes(screen)&&rollover())refreshView();
 let due=false;
 document.querySelectorAll('[data-count]').forEach(x=>{
   let t=Number(x.dataset.count);if(t<=Date.now())due=true;
   x.textContent=countdown(t);
 });
 if(due){refreshView();syncAll();}
}
function resumeApp(){tick();syncAll();}
document.addEventListener('visibilitychange',()=>{if(!document.hidden)resumeApp()});
rollover();render();syncAll();
setInterval(tick,1000);setInterval(()=>{if(!document.hidden)syncAll()},30000);
function loadRates(r,project){
 const projectName=project&&rateData&&rateData.rows?rateData.rows.find(x=>x.id===project):null;
 rateData={project,waiting:true,name:projectName?projectName.name:''};
 go('rates');Native.limits(r.id,r.p,project);
}
function rateResult(id,project,raw,error){
 if(screen!=='rates'||focusId!==id||project!==rateData.project)return;
 rateData.waiting=false;
 try{
  if(error)throw Error(error);
  const results=JSON.parse(raw).data;
  if(!Array.isArray(results))throw Error();
  if(active().p==='openai'){
   rateData.rows=results.map(x=>project?{name:String(x.model),limits:[['Tokens / min',num(number(x.tpm))],['Requests / min',num(number(x.rpm))]]}:{id:x.id,name:x.name});
  }else{
   rateData.rows=results.filter(x=>x.group.type==='model_group').map(x=>({
    name:x.group.display_name||x.group.type,models:(x.models||[]).join(', '),
    limits:x.limits.map(l=>[l.type.replace(/_/g,' '),num(number(l.value))])
   }));
  }
 }catch(e){rateData.error=error||'This rate limit report could not be read.'}
 render();
}
function ratePage(r){
 const d=rateData,selecting=r.p==='openai'&&!d.project;
 return bar('Model rate limits')+heading(selecting?'Select project':d.name||'Organization limits',selecting?'Choose a project to see its current API limits.':'These are configured rate limits. Remaining capacity in the current minute is not reported here.')+
 (d.project?button('rates','Change project','back','text'):'')+
 (d.waiting?note('Checking your provider…','refresh'):d.error?note(d.error)+button('rates','Try again','refresh'):!d.rows.length?empty('info','No entries','This account did not return any matching limits.'):
 selecting?`<div class="box list">${d.rows.map(x=>`<button class="item" data-do="project" data-v="${esc(x.id)}"><div class="grow"><h3>${esc(x.name)}</h3><p>${esc(x.id)}</p></div>${ic('next')}</button>`).join('')}</div>`:
 d.rows.map(x=>`<section class="box"><h3>${esc(x.name)}</h3>${x.models?`<p class="hint">${esc(x.models)}</p>`:''}${x.limits.map(v=>data(v[0],v[1])).join('')}</section>`).join(''));
}
