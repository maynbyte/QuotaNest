"use strict";
const providers={
  chat:['ChatGPT','#118368','Settings → Usage. Copy the percentage and reset time for the window you want to track.'],
  codex:['Codex','#4367ce','Open the usage dashboard or run /status in Codex. Add separate trackers for short and weekly limits.'],
  claude:['Claude','#c55b33','Settings → Usage. Use a separate tracker for your session and weekly allowance.'],
  gemini:['Gemini','#386bd4','Settings → Usage Limits. Track the short and weekly windows separately.'],
  antigravity:['Antigravity','#6856d6','Check the quota shown in your editor. Add a tracker for each model group.'],
  copilot:['GitHub Copilot','#302f45','Check Billing and licensing for your current allowance.'],
  cursor:['Cursor','#40445f','Check your Cursor dashboard for plan usage and the billing cycle.'],
  custom:['Other provider','#7555dd','Use the allowance and reset time shown by your provider.'],
  openai:['OpenAI API','#12866e','Organization completions, including cached input. Requires an OpenAI organization admin key. Excludes ChatGPT and Codex subscriptions.'],
  anthropic:['Anthropic API','#ca6536','Organization Messages API tokens, including cache reads and writes. Requires a Claude Console admin key. Excludes Claude subscriptions.'],
  router:['OpenRouter','#505b94','Spend and credit cap for a single key. Connect the key you already use to see its activity.'],
  deep:['DeepSeek API','#2f65de','Available account balance from the DeepSeek API. This report does not include token usage or a reset date.']
};
const personal=Object.keys(providers).slice(0,8), linked=['openai','anthropic','router','deep'];
const cycles={none:'No reset',once:'One time',five:'Every 5 hours',daily:'Daily',weekly:'Weekly',monthly:'Monthly'};
const units={percent:'Percent',tokens:'Tokens',messages:'Messages',requests:'Requests',credits:'Credits',USD:'USD',CNY:'CNY'};
const pad=n=>String(n).padStart(2,'0');
const inputTime=t=>{let d=new Date(t);return d.getFullYear()+'-'+pad(d.getMonth()+1)+'-'+pad(d.getDate())+'T'+pad(d.getHours())+':'+pad(d.getMinutes())};
function number(v){
  if(typeof v==='string'&&v.trim()!=='')v=Number(v);
  if(!Number.isFinite(v)||Math.abs(v)>Number.MAX_SAFE_INTEGER)throw Error('Invalid amount');
  return v;
}
function num(v){return v.toLocaleString('en-US',{maximumFractionDigits:5})}
function fmt(v,u){
  if(u==='USD'||u==='CNY')return (u==='USD'?'$':'¥')+v.toLocaleString('en-US',{minimumFractionDigits:2,maximumFractionDigits:5});
  return num(v)+(u==='percent'?'%':'');
}
function nextUTC(c,t){
  const d=new Date(t);d.setUTCHours(0,0,0,0);
  if(c==='monthly')d.setUTCMonth(d.getUTCMonth()+1,1);
  else if(c==='weekly')d.setUTCDate(d.getUTCDate()+7-(d.getUTCDay()+6)%7);
  else if(c==='daily')d.setUTCDate(d.getUTCDate()+1);
  else return 0;
  return +d;
}
function advance(r,now){
  if(!r.next||r.next>now||r.live)return false;
  let d=new Date(r.next);
  if(r.cycle==='five')d=new Date(+d+18000000*(1+Math.floor((now-d)/18000000)));
  else if(['daily','weekly','monthly'].includes(r.cycle)){
    do{
      if(r.cycle==='monthly'){
        d.setMonth(d.getMonth()+1,1);
        d.setDate(Math.min(r.anchor||1,new Date(d.getFullYear(),d.getMonth()+1,0).getDate()));
      }else d.setDate(d.getDate()+(r.cycle==='weekly'?7:1));
    }while(+d<=now);
  }else {r.cycle='none';d=null;}
  r.used=0;r.next=d?+d:0;r.updated=now;r.reset=true;
  return true;
}
function parseReport(r,json,now){
  const a={updated:now,error:'',live:true,extra:[],next:0,cycle:'none',unit:'tokens',balance:false};
  if(r.p==='router'){
    let d=json.data;
    a.limit=d.limit==null?null:number(d.limit);
    a.unit='USD';
    a.cycle=['daily','weekly','monthly'].includes(d.limit_reset)?d.limit_reset:'none';
    a.next=nextUTC(a.cycle,now);
    a.used=a.limit==null?number(d.usage):Math.max(0,+(a.limit-number(d.limit_remaining)).toFixed(7));
    a.extra=[['Today',fmt(number(d.usage_daily),'USD')],['This week',fmt(number(d.usage_weekly),'USD')],['This month',fmt(number(d.usage_monthly),'USD')],['All time',fmt(number(d.usage),'USD')]];
    if(a.limit==null){a.next=0;a.cycle='none';}
  }else if(r.p==='deep'){
    let list=json.balance_infos;
    if(!Array.isArray(list)||!list.length)throw Error();
    a.unit=list[0].currency;
    if(!['USD','CNY'].includes(a.unit))throw Error();
    a.used=number(list[0].total_balance);a.limit=null;a.balance=true;
    a.extra=list.map(x=>[x.currency+' balance',fmt(number(x.total_balance),x.currency)]);
  }else if(r.p==='openai'||r.p==='anthropic'){
    let input=0,output=0,cached=0,requests=0;
    if(!Array.isArray(json.data)||json.month!==new Date(now).toISOString().slice(0,7)+'-01')throw Error();
    for(const bucket of json.data){
      for(const row of bucket.results){
        output+=number(row.output_tokens);
        if(r.p==='openai'){
          input+=number(row.input_tokens);
          cached+=number(row.input_cached_tokens||0);
          requests+=number(row.num_model_requests);
        }else{
          const creation=row.cache_creation||{};
          const read=number(row.cache_read_input_tokens||0);
          cached+=read;
          input+=number(row.uncached_input_tokens)+read+number(creation.ephemeral_1h_input_tokens||0)+number(creation.ephemeral_5m_input_tokens||0);
        }
      }
    }
    a.used=input+output;
    a.extra=[['Total input',num(input)],['Cached reads in input',num(cached)],['Output',num(output)]];
    if(r.p==='openai')a.extra.push(['Requests',num(requests)]);
    a.cycle='monthly';a.next=nextUTC('monthly',now);
  }else throw Error();
  return Object.assign({},r,a);
}
const capped=r=>r.limit!=null;
const ratio=r=>!capped(r)?null:r.limit===0?100:r.used/r.limit*100;
function pct(r){const v=ratio(r);return (v<100?Math.floor(v*10)/10:Math.round(v*10)/10)+'%'}
function countdown(t,now=Date.now()){
  if(now>=t)return 'Due now';
  let s=Math.ceil((t-now)/1000),m=Math.floor(s/60),h=Math.floor(m/60),d=Math.floor(h/24);
  return d?d+'d '+pad(h%24)+'h '+pad(m%60)+'m':h?h+'h '+pad(m%60)+'m '+pad(s%60)+'s':m+'m '+pad(s%60)+'s';
}
function readAmount(value,unit,mode,limit,previous){
  let s=String(value).trim().replace(/,/g,'');
  let left=mode==='left';
  if(unit==='percent'){
    const found=s.match(/(\d+(?:\.\d+)?)\s*%\s*(left|remaining|used|consumed|available)?/i);
    if(found){
      if((s.match(/%/g)||[]).length>1)throw Error('Enter one percentage at a time.');
      s=found[1];if(found[2])left=/left|remaining|available/i.test(found[2]);
    }
  }
  if(!/^\d+(\.\d+)?$/.test(s)||+s>1e14)throw Error('Enter a non-negative number.');
  let n=+s;
  if(['tokens','requests','messages'].includes(unit)&&!Number.isInteger(n))throw Error('Use a whole number for '+unit+'.');
  if(left&&(limit==null||n>limit))throw Error('Remaining usage must fit within the limit.');
  n=left?limit-n:mode==='add'?previous+n:n;
  if(unit==='percent'&&n>100)throw Error('Percentage must be between 0 and 100.');
  return +n.toFixed(6);
}
function parseTimestamp(v,now){
  if(v==null||v==='')return 0;
  if(typeof v==='number'){
    if(!Number.isFinite(v)||v<=0)return 0;
    return v<1e11?Math.round(v*1000):Math.round(v);
  }
  const s=String(v).trim();
  if(/^\d+(\.\d+)?$/.test(s)){
    const n=Number(s);
    return n<=0?0:n<1e11?Math.round(n*1000):Math.round(n);
  }
  const t=Date.parse(s);
  return Number.isFinite(t)?t:0;
}
function pickFeedItem(r,json){
  if(!json||typeof json!=='object')throw Error('Invalid feed JSON.');
  const list=Array.isArray(json)?json:Array.isArray(json.trackers)?json.trackers:Array.isArray(json.items)?json.items:Array.isArray(json.windows)?json.windows:null;
  const key=(r.feedKey||'').trim().toLowerCase();
  if(list){
    if(!list.length)throw Error('Feed contains no trackers.');
    if(key){
      const hit=list.find(x=>x&&[x.key,x.id,x.name,x.label].some(v=>String(v||'').trim().toLowerCase()===key));
      if(!hit)throw Error('No tracker matched key "'+r.feedKey+'".');
      return hit;
    }
    const label=(r.label||'').trim().toLowerCase();
    const byLabel=label&&list.find(x=>x&&String(x.label||x.name||x.key||'').trim().toLowerCase()===label&&(!x.provider||String(x.provider).toLowerCase()===r.p));
    if(byLabel)return byLabel;
    const byProv=list.filter(x=>x&&String(x.provider||'').toLowerCase()===r.p);
    if(byProv.length===1)return byProv[0];
    if(list.length===1)return list[0];
    throw Error('Multiple trackers in feed. Set an entry key in Edit tracker.');
  }
  if(key&&json[r.feedKey]&&typeof json[r.feedKey]==='object')return json[r.feedKey];
  if(key){
    const found=Object.keys(json).find(k=>k.toLowerCase()===key);
    if(found&&json[found]&&typeof json[found]==='object')return json[found];
  }
  return json;
}
function parseFeedReport(r,json,now){
  const item=pickFeedItem(r,json);
  if(!item||typeof item!=='object')throw Error('Invalid tracker entry.');
  let unit=item.unit!=null?String(item.unit).trim():'';
  if(unit.toLowerCase()==='usd')unit='USD';
  else if(unit.toLowerCase()==='cny')unit='CNY';
  else if(unit)unit=unit.toLowerCase();
  const hasPct=item.used_percent!=null||item.percent_used!=null||item.remaining_percent!=null||item.percent_left!=null;
  if(!unit)unit=hasPct?'percent':(r.unit&&units[r.unit]?r.unit:'percent');
  if(!units[unit])throw Error('Unsupported unit in feed.');
  let limit=item.limit!==undefined?(item.limit==null?null:number(item.limit)):(unit==='percent'?100:(r.limit!=null?r.limit:null));
  if(limit!=null&&limit<0)throw Error('Limit cannot be negative.');
  let used;
  if(item.used_percent!=null||item.percent_used!=null){
    used=number(item.used_percent!=null?item.used_percent:item.percent_used);
    limit=100;unit='percent';
  }else if(item.remaining_percent!=null||item.percent_left!=null){
    const rem=number(item.remaining_percent!=null?item.remaining_percent:item.percent_left);
    if(rem<0||rem>100)throw Error('Remaining percent must be between 0 and 100.');
    used=+(100-rem).toFixed(6);limit=100;unit='percent';
  }else if(item.used!=null){
    used=number(item.used);
  }else if(item.remaining!=null||item.left!=null){
    const rem=number(item.remaining!=null?item.remaining:item.left);
    if(limit==null)throw Error('Feed with remaining value must include limit.');
    used=+(limit-rem).toFixed(6);
  }else throw Error('Feed entry must include used, remaining, used_percent, or remaining_percent.');
  if(used<0)throw Error('Usage cannot be negative.');
  if(unit==='percent'&&used>100)throw Error('Percent usage must be between 0 and 100.');
  let next=parseTimestamp(item.resets_at??item.reset_at??item.next_reset??item.next,now);
  if(!next&&(item.reset_in_seconds!=null||item.resets_in_seconds!=null)){
    const sec=number(item.reset_in_seconds??item.resets_in_seconds);
    if(sec>0)next=Math.round(now+sec*1000);
  }
  let cycle=item.cycle!=null?String(item.cycle).trim().toLowerCase():(r.cycle||'none');
  if(!cycles[cycle])cycle=next?'once':'none';
  if(next&&cycle==='none')cycle='once';
  const extra=[];
  if(Array.isArray(item.extra)){
    for(const pair of item.extra){
      if(Array.isArray(pair)&&pair.length>=2)extra.push([String(pair[0]),String(pair[1])]);
    }
  }else if(item.details&&typeof item.details==='object'&&!Array.isArray(item.details)){
    for(const [k,v] of Object.entries(item.details)){
      if(v!=null&&v!=='')extra.push([String(k),String(v)]);
    }
  }
  const out={
    updated:now,error:'',live:true,unit,limit,used:+used.toFixed(6),
    cycle,next,anchor:next?new Date(next).getDate():(r.anchor||1),
    extra,balance:Boolean(item.balance),reset:false
  };
  if(!r.label&&typeof item.label==='string'&&item.label.trim())out.label=item.label.trim().slice(0,40);
  return Object.assign({},r,out);
}
function detectProvider(text){
  const t=String(text||'').toLowerCase();
  if(/\bcodex\b|chatgpt\.com\/codex/.test(t))return 'codex';
  if(/\bchatgpt\b|chatgpt\.com/.test(t))return 'chat';
  if(/\bclaude\b|claude\.ai/.test(t))return 'claude';
  if(/\bgemini\b|gemini\.google/.test(t))return 'gemini';
  if(/\bantigravity\b/.test(t))return 'antigravity';
  if(/\bcopilot\b|github\.com\/settings\/billing/.test(t))return 'copilot';
  if(/\bcursor\b|cursor\.com/.test(t))return 'cursor';
  return null;
}
function applyClock(d,h,m,ampm){
  let hh=Number(h),mm=Number(m||0);
  if(ampm){
    const ap=ampm.toLowerCase();
    if(ap==='pm'&&hh<12)hh+=12;
    if(ap==='am'&&hh===12)hh=0;
  }
  if(hh>23||mm>59)return false;
  d.setHours(hh,mm,0,0);
  return true;
}
function parseResetText(text,now){
  const s=String(text||'');
  const iso=s.match(/\b(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(?::\d{2})?(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)\b/i);
  if(iso){const t=Date.parse(iso[1]);if(Number.isFinite(t))return t;}
  const rel=s.match(/(?:resets?|renews?|refreshes?)\s+(?:in\s+)?(?:(\d+)\s*(?:days?|d)\b(?:,\s*|\s+and\s+|\s+)?)?(?:(\d+)\s*(?:hours?|hrs?|h)\b(?:,\s*|\s+and\s+|\s+)?)?(?:(\d+)\s*(?:minutes?|mins?|m)\b)?/i);
  if(rel&&(rel[1]||rel[2]||rel[3])){
    const ms=((Number(rel[1]||0)*24+Number(rel[2]||0))*60+Number(rel[3]||0))*60000;
    if(ms>0)return now+ms;
  }
  const months={jan:0,feb:1,mar:2,apr:3,may:4,jun:5,jul:6,aug:7,sep:8,oct:9,nov:10,dec:11};
  const md=s.match(/(?:resets?|renews?|refreshes?)\s+(?:on\s+)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?\s+(\d{1,2})(?:,?\s*(\d{4}))?(?:\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?)?/i);
  if(md){
    const base=new Date(now);
    const mon=months[md[1].toLowerCase().slice(0,3)],day=Number(md[2]);
    let yr=md[3]?Number(md[3]):base.getFullYear();
    const d=new Date(yr,mon,day,0,0,0,0);
    if(md[4])applyClock(d,md[4],md[5],md[6]);
    if(!md[3]&&+d<=now)d.setFullYear(yr+1);
    if(+d>now)return +d;
  }
  const days={sun:0,mon:1,tue:2,wed:3,thu:4,fri:5,sat:6};
  const wd=s.match(/(?:resets?|renews?|refreshes?)\s+(?:on\s+)?(sun|mon|tue|wed|thu|fri|sat)[a-z]*(?:\s+(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?)?/i);
  if(wd){
    const d=new Date(now);
    const target=days[wd[1].toLowerCase().slice(0,3)];
    let diff=(target-d.getDay()+7)%7;
    d.setDate(d.getDate()+diff);
    if(wd[2])applyClock(d,wd[2],wd[3],wd[4]);else d.setHours(0,0,0,0);
    if(+d<=now)d.setDate(d.getDate()+7);
    return +d;
  }
  const tm=s.match(/(?:resets?|renews?|refreshes?)\s+(?:(today|tomorrow)\s+)?(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b/i);
  if(tm&&(tm[3]||tm[4]||tm[1])){
    const d=new Date(now);
    if(tm[1]&&tm[1].toLowerCase()==='tomorrow')d.setDate(d.getDate()+1);
    if(applyClock(d,tm[2],tm[3],tm[4])){
      if(+d<=now&&(!tm[1]||tm[1].toLowerCase()!=='tomorrow'))d.setDate(d.getDate()+1);
      if(+d>now)return +d;
    }
  }
  return 0;
}
function inferLabelAndCycle(chunk,unit,next){
  const t=chunk.toLowerCase();
  if(/\b5[\s-]?h(?:our|r)?\b|five[\s-]?hour/.test(t))return {label:'5-hour limit',cycle:'five'};
  if(/\bweekly\b|7[\s-]?day/.test(t))return {label:'Weekly',cycle:'weekly'};
  if(/\bcurrent session\b|\bsession\b/.test(t))return {label:'Session',cycle:'once'};
  if(/\bpremium requests?\b/.test(t))return {label:'Premium requests',cycle:'monthly'};
  if(/\bfast requests?\b/.test(t))return {label:'Fast requests',cycle:'monthly'};
  if(/\bdaily\b|24[\s-]?h(?:our|r)?/.test(t))return {label:'Daily',cycle:'daily'};
  if(/\bmonthly\b|billing|included usage/.test(t))return {label:'Monthly',cycle:'monthly'};
  return {label:unit==='USD'||unit==='CNY'?'Monthly spend':'',cycle:next?'once':'none'};
}
function parseMetricChunk(chunk,now,provider){
  let unit='',used=null,limit=null,matched='';
  const curr=chunk.match(/([$¥])\s*(\d[\d,]*(?:\.\d+)?)\s*(?:\/|of)\s*([$¥])?\s*(\d[\d,]*(?:\.\d+)?)(?:\s*(left|remaining|available|used|spent|consumed))?/i);
  if(curr){
    unit=curr[1]==='¥'?'CNY':'USD';
    const a=number(curr[2].replace(/,/g,'')),b=number(curr[4].replace(/,/g,''));
    const isLeft=curr[5]&&/left|remaining|available/i.test(curr[5]);
    limit=b;used=isLeft?Math.max(0,+(b-a).toFixed(6)):a;matched=curr[0].trim();
  }
  if(used===null){
    const ratioMatch=chunk.match(/\b(\d[\d,]*(?:\.\d+)?)\s*(?:\/|of)\s*(\d[\d,]*(?:\.\d+)?)\s*(?:included\s+|fast\s+|premium\s+)?(tokens?|messages?|requests?|credits?)\b(?:\s*(left|remaining|available|used|consumed))?/i);
    if(ratioMatch){
      const uRaw=ratioMatch[3].toLowerCase();
      unit=uRaw.startsWith('token')?'tokens':uRaw.startsWith('message')?'messages':uRaw.startsWith('request')?'requests':'credits';
      const a=number(ratioMatch[1].replace(/,/g,'')),b=number(ratioMatch[2].replace(/,/g,''));
      const isLeft=ratioMatch[4]&&/left|remaining|available/i.test(ratioMatch[4]);
      limit=b;used=isLeft?Math.max(0,+(b-a).toFixed(6)):a;matched=ratioMatch[0].trim();
    }
  }
  if(used===null){
    const pctAfter=chunk.match(/(\d+(?:\.\d+)?)\s*%\s*(left|remaining|available|used|consumed)?/i);
    if(pctAfter){
      const val=number(pctAfter[1]);
      if(val>=0&&val<=100){
        const before=chunk.slice(Math.max(0,pctAfter.index-24),pctAfter.index);
        const isLeft=pctAfter[2]?/left|remaining|available/i.test(pctAfter[2]):/\b(left|remaining|available)\b\s*[:\-]?\s*$/i.test(before);
        unit='percent';limit=100;used=isLeft?+(100-val).toFixed(6):val;matched=pctAfter[0].trim();
      }
    }
  }
  if(used===null)return null;
  const next=parseResetText(chunk,now);
  const meta=inferLabelAndCycle(chunk,unit,next);
  return {
    p:detectProvider(chunk)||provider,
    label:meta.label,unit,used,limit,
    cycle:next?meta.cycle:'none',
    next,anchor:next?new Date(next).getDate():1,
    raw:matched
  };
}
function parseSmartText(text,now=Date.now(),fallbackProvider=null){
  const clean=String(text||'').replace(/\r\n?/g,'\n').replace(/\u00a0/g,' ').trim();
  if(!clean)return {provider:fallbackProvider,entries:[]};
  const provider=detectProvider(clean)||fallbackProvider;
  const lines=clean.split('\n').map(l=>l.trim()).filter(Boolean);
  const metricRe=/([$¥]\s*\d[\d,]*(?:\.\d+)?\s*(?:\/|of)\s*[$¥]?\s*\d[\d,]*(?:\.\d+)?|\b\d[\d,]*(?:\.\d+)?\s*(?:\/|of)\s*\d[\d,]*(?:\.\d+)?\s*(?:included\s+|fast\s+|premium\s+)?(?:tokens?|messages?|requests?|credits?)\b|\d+(?:\.\d+)?\s*%)/i;
  const headerRe=/^(?:current\s+session|session|5[\s-]?h(?:our|r)?\b|five[\s-]?hour|weekly\b|daily\b|monthly\b|premium\s+requests?\b|fast\s+requests?\b|all\s+models\b|sonnet\b|opus\b|pro\s+plan\b)/i;
  const chunks=[];
  let cur=[];let hasMetric=false;
  for(const line of lines){
    const lineHasMetric=metricRe.test(line);
    const lineIsHeader=headerRe.test(line);
    if(hasMetric&&(lineHasMetric||lineIsHeader)){
      chunks.push(cur.join(' · '));
      cur=[line];hasMetric=lineHasMetric;
    }else{
      cur.push(line);
      if(lineHasMetric)hasMetric=true;
    }
  }
  if(cur.length)chunks.push(cur.join(' · '));
  const entries=[];
  for(const chunk of chunks){
    const parsed=parseMetricChunk(chunk,now,provider);
    if(parsed)entries.push(parsed);
  }
  return {provider,entries};
}
