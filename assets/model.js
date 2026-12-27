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
