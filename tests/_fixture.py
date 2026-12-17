"""Shared demo data + screen list for structure/a11y tests."""
SETUP = """(()=>{window.pull=async()=>0;window.pullSoon=()=>{};const n=Date.now(),T='07799999999',O='07711111111',img='data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 width=%22400%22 height=%22300%22%3E%3Crect fill=%22%23789%22 width=%22400%22 height=%22300%22/%3E%3C/svg%3E';
 const mk=(id,t,x)=>Object.assign({id,t,pp:'rent',gov:'كركوك',city:'حزيران',price:200000,size:635,ok:1,pd:0,st:'a',owner:O,phone:'07701234567',title:'بيت ركن قرب الحي الصناعي بكركوك الجديدة',pt:'o',wa:'o',el:'o',ts:n,photo:img,photos:[img,img],desc:'وصف طويل للعقار '.repeat(8)},x||{});
 S.me={phone:T,name:'أحمد',un:'ahmad',role:'user'};S.users=[{phone:O,name:'علي المؤجر',un:'ali'},{phone:T,name:'أحمد',un:'ahmad',fv:[1]}];
 S.props=[mk(1,'house'),mk(2,'apt',{owner:T,st:'r'}),mk(3,'shop',{vid:'data:video/mp4;base64,AAAA'}),mk(4,'house',{vid:'data:video/mp4;base64,AAAA',pt:'f'}),mk(5,'apt',{pp:'sale',price:90000000,sd:'m',vid:'data:video/mp4;base64,AAAA'})];
 S.projects=[{id:1,n:'مجمع الأمل السكني',a:'طريق بغداد',d:'شركة النور',p:'من 85 مليون',s:'c',ts:3,on:1,ph:[]}];
 S.dm={['1|'+T]:[{f:T,t:'هل العقار متوفر؟',ts:n-6e4,k:'1|'+T,a:O,b:T},{f:O,t:'نعم متوفر',ts:n-3e4,k:'1|'+T,a:O,b:T}]};S.rd=[];S.chats={};
 S.wt=[{id:'1',u:O,ok:1,pd:0,rj:0,ts:n,rn:n,g:'كركوك',cs:['الواسطي'],t:'house',ty:['house','apt'],max:300000,rm:2,wh:'now',note:'عائلة صغيرة'},{id:'2',u:T,ok:0,pd:1,rj:0,ts:n,g:'كركوك',cs:[],t:'',max:'',rm:'',wh:'month',note:''}];
 S.nt=[{k:'l',to:T,from:O,pid:2,ts:n-6e4},{k:'v',to:T,from:O,pid:2,ts:n-12e4},{k:'m',to:T,from:O,pid:2,ts:n-18e4}];S.ss=[];S.ap=[];
 localStorage.setItem('ejari_ob','1');localStorage.setItem('ejari_tour2','1');localStorage.ejari_rvh=1;HXL=1;F.g='كركوك';F.t='';F.q='';F.max='';S.hv=0;})()"""

# (label, js to show the screen)
PAGES = [
    ('home', "tab='home';detail=null;NP=0;draw()"),
    ('home-sale-tab', "F.pp='sale';tab='home';detail=null;draw()"),
    ('detail', "F.pp='rent';detail=1;draw()"),
    ('detail-own', "detail=2;draw()"),
    ('profile (2-col grid)', "detail=null;PV='07711111111';tab='prof';draw()"),
    ('favourites (2-col grid)', "detail=null;tab='fav';draw()"),
    ('reels', "tab='reels';draw()"),
    ('inbox', "tab='inbox';draw()"),
    ('chat', "dmk='1|07799999999';tab='dm';draw()"),
    ('notifications panel', "tab='home';NP=1;draw()"),
    ('housing requests', "NP=0;tab='wants';draw()"),
    ('my housing requests', "tab='wmine';draw()"),
    ('housing request form', "WE=null;tab='wantf';draw()"),
    ('add listing', "tab='add';draw()"),
    ('account', "tab='me';draw()"),
    ('settings', "tab='set';draw()"),
    ('my listings', "tab='mine';draw()"),
    ('delivery home', "S.cfg.dlv=1;S.dlp=[{id:'07711111111',n:'مياه الصفاء',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,wa:'07711111111',rt:{n:2,s:10},pr:[{k:'water',n:'جالون 20 لتر',p:1500,u:'جالون'},{k:'water',n:'قنينة',p:500,u:'قنينة'}]}];S.dlo=[{id:'o1',u:'07799999999',pv:'07711111111',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:2}],tot:3500,ar:'القلعة',st:'new',ts:Date.now()},{id:'o2',u:'07799999999',pv:'07711111111',k:'water',it:[{n:'قنينة',p:500,q:1}],tot:1000,ar:'القلعة',st:'done',ts:Date.now()-1e5}];DLK='water';DLA='القلعة';DLP=null;DLC=[];DLSH=0;tab='dlv';detail=null;draw()"),
    ('delivery providers', "S.cfg.dlv=1;S.dlp=[{id:'07711111111',n:'مياه الصفاء',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,wa:'07711111111',rt:{n:2,s:10},pr:[{k:'water',n:'جالون 20 لتر',p:1500,u:'جالون'},{k:'water',n:'قنينة',p:500,u:'قنينة'}]}];S.dlo=[{id:'o1',u:'07799999999',pv:'07711111111',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:2}],tot:3500,ar:'القلعة',st:'new',ts:Date.now()},{id:'o2',u:'07799999999',pv:'07711111111',k:'water',it:[{n:'قنينة',p:500,q:1}],tot:1000,ar:'القلعة',st:'done',ts:Date.now()-1e5}];DLK='water';DLA='القلعة';DLP=null;DLC=[];DLSH=0;DLSH=1;tab='dlv';detail=null;draw()"),
    ('delivery provider', "S.cfg.dlv=1;S.dlp=[{id:'07711111111',n:'مياه الصفاء',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,wa:'07711111111',rt:{n:2,s:10},pr:[{k:'water',n:'جالون 20 لتر',p:1500,u:'جالون'},{k:'water',n:'قنينة',p:500,u:'قنينة'}]}];S.dlo=[{id:'o1',u:'07799999999',pv:'07711111111',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:2}],tot:3500,ar:'القلعة',st:'new',ts:Date.now()},{id:'o2',u:'07799999999',pv:'07711111111',k:'water',it:[{n:'قنينة',p:500,q:1}],tot:1000,ar:'القلعة',st:'done',ts:Date.now()-1e5}];DLK='water';DLA='القلعة';DLP=null;DLC=[];DLSH=0;DLP='07711111111';DLC=[{i:0,q:2}];DLSH=1;tab='dlv';detail=null;draw()"),
    ('delivery my orders', "S.cfg.dlv=1;S.dlp=[{id:'07711111111',n:'مياه الصفاء',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,wa:'07711111111',rt:{n:2,s:10},pr:[{k:'water',n:'جالون 20 لتر',p:1500,u:'جالون'},{k:'water',n:'قنينة',p:500,u:'قنينة'}]}];S.dlo=[{id:'o1',u:'07799999999',pv:'07711111111',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:2}],tot:3500,ar:'القلعة',st:'new',ts:Date.now()},{id:'o2',u:'07799999999',pv:'07711111111',k:'water',it:[{n:'قنينة',p:500,q:1}],tot:1000,ar:'القلعة',st:'done',ts:Date.now()-1e5}];DLK='water';DLA='القلعة';DLP=null;DLC=[];DLSH=0;tab='dlm';detail=null;draw()"),
    ('delivery provider inbox', "S.cfg.dlv=1;S.me.phone='07799999999';S.dlp=[{id:'07799999999',n:'مياه النور',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,wa:'07799999999',rt:{n:0,s:0},jobs:0,pr:[{k:'water',n:'جالون 20 لتر',p:1500,u:'جالون'}]}];S.dlo=[{id:'a1',u:'07711111111',pv:'07799999999',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:2}],tot:3500,ar:'القلعة',note:'الباب الأخضر',st:'new',ts:Date.now()},{id:'a2',u:'07711111111',pv:'07799999999',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:1}],tot:2000,ar:'القلعة',st:'way',ts:Date.now()-1e3}];DLRG=null;tab='dlvp';detail=null;draw()"),
    ('delivery provider form', "S.cfg.dlv=1;S.me.phone='07799999999';S.dlp=[{id:'07799999999',n:'مياه النور',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,wa:'07799999999',rt:{n:0,s:0},jobs:0,pr:[{k:'water',n:'جالون 20 لتر',p:1500,u:'جالون'}]}];S.dlo=[{id:'a1',u:'07711111111',pv:'07799999999',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:2}],tot:3500,ar:'القلعة',note:'الباب الأخضر',st:'new',ts:Date.now()},{id:'a2',u:'07711111111',pv:'07799999999',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:1}],tot:2000,ar:'القلعة',st:'way',ts:Date.now()-1e3}];DLRG=null;DLRG=null;tab='dlvr';detail=null;draw()"),
    ('delivery provider pending', "S.cfg.dlv=1;S.me.phone='07799999999';S.dlp=[{id:'07799999999',n:'مياه النور',ks:['water'],ar:['القلعة'],ok:1,on:1,h24:1,fee:500,wa:'07799999999',rt:{n:0,s:0},jobs:0,pr:[{k:'water',n:'جالون 20 لتر',p:1500,u:'جالون'}]}];S.dlo=[{id:'a1',u:'07711111111',pv:'07799999999',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:2}],tot:3500,ar:'القلعة',note:'الباب الأخضر',st:'new',ts:Date.now()},{id:'a2',u:'07711111111',pv:'07799999999',k:'water',it:[{n:'جالون 20 لتر',p:1500,q:1}],tot:2000,ar:'القلعة',st:'way',ts:Date.now()-1e3}];DLRG=null;S.dlp[0].ok=0;S.dlp[0].pd=1;tab='dlvp';detail=null;draw()"),
    ('about', "tab='about';draw()"),
    ('contact', "tab='contact';draw()"),
]

