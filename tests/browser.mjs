import {spawn} from 'node:child_process';
import {mkdtemp,readFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join,resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {once} from 'node:events';
import assert from 'node:assert/strict';
const dir=await mkdtemp(join(tmpdir(),'windowweather-browser-'));
const chrome=spawn(process.env.CHROME||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',['--headless','--disable-gpu','--no-first-run','--remote-debugging-port=0','--user-data-dir='+dir,'about:blank'],{stdio:'ignore'});
const exit=once(chrome,'exit');
const wait=ms=>new Promise(r=>setTimeout(r,ms));
let ws;
try{
 let port;for(let i=0;i<100&&!port;i++){try{port=(await readFile(join(dir,'DevToolsActivePort'),'utf8')).split('\n')[0];}catch{await wait(100);}}
 assert(port,'Chrome did not start');const tabs=await(await fetch('http://127.0.0.1:'+port+'/json/list')).json();
 ws=new WebSocket(tabs.find(t=>t.type==='page').webSocketDebuggerUrl);await once(ws,'open');
 let id=0;const pending=new Map(),errors=[];ws.onmessage=({data})=>{let m=JSON.parse(data);if(m.method==='Runtime.exceptionThrown')errors.push(m.params);if(pending.has(m.id)){pending.get(m.id)(m);pending.delete(m.id);}};
 const cmd=(method,params={})=>new Promise(r=>{pending.set(++id,r);ws.send(JSON.stringify({id,method,params}));});
 const js=async expression=>{const m=await cmd('Runtime.evaluate',{expression,returnByValue:true});assert(!m.result.exceptionDetails,JSON.stringify(m.result.exceptionDetails));return m.result.result.value;};
 await cmd('Runtime.enable');await cmd('Page.navigate',{url:pathToFileURL(resolve('docs/index.html')).href});
 for(let i=0;i<100&&!await js('!!document.querySelector("#timer")');i++)await wait(50);
 const frames=new Set();for(let i=0;i<4;i++)frames.add(await js('scene.selectedIndex='+i+';paint();canvas.toDataURL()'));assert.equal(frames.size,4);
 assert(await js('quiet.click();gentle.click();quiet.checked'));assert(await js('hide.click();panel.hidden'));assert(await js('hide.click();!panel.hidden'));
 assert(await js('pause.click();paused'));assert(await js('timer.click();!paused&&end>Date.now()+1499000'));assert(await js('timer.click();!end'));assert(await js('timer.click();end=Date.now()-1;document.dispatchEvent(new Event("visibilitychange"));paused&&!end'));
 assert(await js('timer.click();end=Date.now()-1;tick(performance.now());paused&&!end'), 'timer must expire after a suspended foreground tab resumes without a visibility event');
 await cmd('Emulation.setDeviceMetricsOverride',{width:500,height:320,deviceScaleFactor:1,mobile:false});
 assert(await js('scrollTo(0,0);const a=timer.getBoundingClientRect(), b=hide.getBoundingClientRect();a.right<=b.left||a.left>=b.right||a.bottom<=b.top||a.top>=b.bottom'), 'compact layout must keep timer and hide button separate');
 await cmd('Emulation.clearDeviceMetricsOverride');
 await cmd('Page.reload');await wait(350);assert(await js('quiet.checked && scene.selectedIndex===3'));assert.deepEqual(errors,[]);
 console.log('Browser rendering, controls, preferences, timer expiry and reload passed.');
}finally{ws?.close();chrome.kill();await exit;await rm(dir,{recursive:true,force:true});}
