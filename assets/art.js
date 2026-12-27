"use strict";
const paths={
 home:'M3 4a1 1 0 0 1 1-1h5a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z M14 4a1 1 0 0 1 1-1h5a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1z M3 15a1 1 0 0 1 1-1h5a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1z M14 15a1 1 0 0 1 1-1h5a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1z',
 clock:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0 M12 7v5l3 2',
 history:'M3 12h4l3-8 4 16 3-8h4',
 refresh:'M4 10a8.3 8.3 0 0 1 14-4l2 2m0-5v5h-5M20 14a8.3 8.3 0 0 1-14 4l-2-2m0 5v-5h5',
 plus:'M12 4v16M4 12h16', next:'M9 6l6 6-6 6',back:'M20 12H4m7-7-7 7 7 7',
 x:'M6 6l12 12M6 18 18 6', edit:'m4 16 13-13 4 4-13 13-5 1zM14 6l4 4',
 info:'M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M12 11v5M12 8v.2',
 link:'M10 13a5 5 0 0 1 1-6l3-3a5 5 0 1 1 7 7l-3 3m-4-3a5 5 0 0 1-1 6l-3 3a5 5 0 1 1-7-7l3-3',
 out:'M14 4h6v6M20 4l-9 9M10 5H5v14h14v-5',
 lock:'M5 10h14v11H5zM8 10V7a4 4 0 0 1 8 0v3M12 14v3',
 check:'M4 12l5 5L20 6',bell:'M5 9a7 7 0 0 1 14 0v5l2 3H3l2-3zM10 21h4',
 clip:'M9 4h6a1 1 0 0 1 1 1v2H8V5a1 1 0 0 1 1-1zM8 6H6a2 2 0 0 0-2 2v11a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-2M9 12h6M9 16h4'
};
function ic(name,size=20){return `<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="${paths[name]}"/></svg>`}
function brand(){return '<svg width="31" height="31" viewBox="0 0 36 36"><rect width="36" height="36" rx="11" fill="#5845e6"/><circle cx="18" cy="18" r="10" stroke="white" stroke-width="4" fill="none"/><path d="M17 17L28 28" stroke="#87f1cc" stroke-width="5"/></svg>'}
function logo(p){
 let s='',c=providers[p][1];
 if(p==='chat'||p==='openai')for(let i=0;i<6;i++)s+=`<path transform="rotate(${60*i} 16 16)" d="M11.5 18.6V9.5a7.5 7.5 0 0 1 14.2-3" stroke="currentColor" fill="none" stroke-width="2.1"/>`;
 else if(p==='claude')for(let i=0;i<16;i++)s+=`<path transform="rotate(${22.5*i} 16 16)" d="M15 17L${14-i%3} ${1+i%4}l3 -.5L17 17Z"/>`;
 else if(p==='gemini')s='<defs><linearGradient id="g" x1="0" x2="1" y1="1" y2="0"><stop stop-color="#e34f75"/><stop offset=".5" stop-color="#8461ec"/><stop offset="1" stop-color="#119fef"/></linearGradient></defs><path fill="url(#g)" d="M16 0Q17 14 32 16Q17 18 16 32Q14 18 0 16Q14 14 16 0"/>';
 else if(p==='codex')s='<rect x="1" y="3" width="30" height="26" rx="8"/><path d="m8 10 6 6-6 6m9-1h7" fill="none" stroke="white" stroke-width="2.8"/>';
 else if(p==='anthropic')s='<path d="M0 26L9 5h6l9 21h-6l-1.8-5H8l-2 5zm10-10h4l-2-6zM18 5h5l9 21h-5z" fill-rule="evenodd"/>';
 else if(p==='router')s='<path d="M2 16h6q4 0 8-5t10-5M8 16q4 0 8 5t10 5M23 2l5 4-5 4m0 12 5 4-5 4" stroke="currentColor" stroke-width="3" fill="none"/>';
 else if(p==='antigravity')s='<path d="M3 26Q16 -14 29 26" fill="none" stroke="currentColor" stroke-width="5" stroke-linecap="round"/>';
 else if(p==='custom')s='<path d="M16 1l4 11 11 4-11 4-4 11-4-11-11-4 11-4Z"/>';
 else s=`<text x="16" y="24" font-size="22" text-anchor="middle" font-weight="bold">${{cursor:'C',copilot:'GH',deep:'D'}[p]}</text>`;
 return `<span class="logo" style="color:${c};background:${c}13"><svg width="26" height="26" viewBox="0 0 32 32" fill="currentColor">${s}</svg></span>`;
}
function orbit(){
 return `<svg class="orbit" viewBox="0 0 160 170" fill="none">
 <g transform="translate(82 84) rotate(32)">
 <ellipse rx="61" ry="84" stroke="#aea2ff" opacity=".38"/><ellipse rx="51" ry="72" stroke="#cabfff" opacity=".47"/>
 <ellipse rx="40" ry="60" stroke="#c3baff" opacity=".73"/><ellipse rx="29" ry="47" stroke="#dbd6ff" opacity=".95"/>
 <ellipse rx="18" ry="34" fill="#adf9d9" transform="rotate(9)"/>
 <circle cx="0" cy="-72" r="5.5" fill="#fff"/><circle cx="-40" cy="0" r="4" fill="#b5a9ff"/><circle cx="44" cy="36" r="7" fill="#adf9d9"/>
 </g></svg>`
}
