// Simulate a service worker push without open windows or a real subscription.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
const events={},notifications=[];
let prefs,opened,failOnce=false;
const fakeSelf={
  location:{href:'https://ejari.site/sw.js'},
  addEventListener(k,fn){events[k]=fn},
  registration:{
    scope:'https://ejari.site/tech/',
    async showNotification(title,o){
      if(failOnce){failOnce=false;throw new TypeError('unsupported')}
      notifications.push({title,...o});
    }
  },
  clients:{matchAll:async()=>[],openWindow:async url=>{opened=url}}
};
runInNewContext(readFileSync(new URL('../dist/sw.js',import.meta.url),'utf8'),{
  self:fakeSelf,URL,Response,JSON,caches:{open:async()=>({
    put:async(k,v)=>{prefs=await v.json()},match:async()=>prefs?Response.json(prefs):undefined
  })}
});
async function send(type,payload){
  let done;
  events[type]({...payload,waitUntil(p){done=p}});
  await done;
}
const push=()=>send('push',{data:{json:()=>({tag:'svo123',title:'طلب جديد',url:'tech/?a=offers'})}});
await push();
const n=notifications.pop();
assert.equal(n.silent,false);
assert.ok(n.requireInteraction&&n.vibrate.length>1&&n.renotify);
assert.equal(n.icon,'https://ejari.site/icons/tech-192.png');
await send('notificationclick',{notification:{...n,close(){}}});
assert.equal(opened,'https://ejari.site/tech/?a=offers');
await send('message',{data:{type:'PREFS',s:0,v:0}});
await push();
const quiet=notifications.pop();
assert.equal(quiet.silent,true);
assert.ok(!('vibrate' in quiet));
await send('message',{data:{type:'PREFS',s:1,v:0}});
await push();
assert.equal(notifications.pop().vibrate.length,0);
failOnce=true;
await push();
assert.equal(notifications.length,1);
console.log('8/8');
