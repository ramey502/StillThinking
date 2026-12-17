import assert from 'node:assert/strict';
import { spawn, spawnSync } from 'node:child_process';
import { cp, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { join } from 'node:path';
import { setTimeout as wait } from 'node:timers/promises';

const source = 'dist/本机试用/Edge';
const temp = await mkdtemp('/private/tmp/stillthinking-edge-');
const extension = join(temp, 'extension');
await cp(source, extension, { recursive: true });
const manifestPath = join(extension, 'manifest.json');
const manifest = JSON.parse(await readFile(manifestPath, 'utf8'));
const cases = [
  [
    "deepseek",
    "https://chat.deepseek.com/a/chat/fixture"
  ],
  [
    "doubao",
    "https://www.doubao.com/chat/fixture"
  ],
  [
    "chatgpt",
    "https://chatgpt.com/c/fixture"
  ],
  [
    "claude",
    "https://claude.ai/chat/fixture"
  ],
  [
    "zhipu",
    "https://chatglm.cn/main/alltoolsdetail/fixture"
  ],
  [
    "kimi",
    "https://www.kimi.com/chat/fixture"
  ],
  [
    "qianwen",
    "https://www.qianwen.com/chat/fixture"
  ],
  [
    "yuanbao",
    "https://yuanbao.tencent.com/chat/fixture"
  ],
  [
    "zai",
    "https://zchat.z.ai/c/fixture"
  ]
];
assert.deepEqual(manifest.optional_host_permissions, cases.map(([,url])=>new URL(url).origin+'/*'));
assert.equal(Object.hasOwn(manifest, 'host_permissions'), false);
if (process.env.TEST_GRANTS === '1') {
  // Grant only in this disposable browser profile so the real popup flow can run unattended.
  manifest.host_permissions = manifest.optional_host_permissions;
  manifest.permissions.push('nativeMessaging');
  delete manifest.optional_permissions;
  delete manifest.optional_host_permissions;
  await writeFile(manifestPath, JSON.stringify(manifest));
}
const name = 'Microsoft Edge';
import { mkdir,chmod } from 'node:fs/promises';
import { createInterface } from 'node:readline';
const fixture = spawn('.build/fixture',[temp],{stdio:['pipe','pipe','inherit']});
const lines = createInterface({input:fixture.stdout})[Symbol.asyncIterator]();
async function admin(op,fields={}) {
  fixture.stdin.write(JSON.stringify({op,...fields})+'\n');
  const line = await lines.next();
  return JSON.parse(line.value);
}
assert.equal((await admin('state')).entries.length,0);
const folder = join(temp,'profile','NativeMessagingHosts');
await mkdir(folder,{recursive:true});
const wrapper = join(temp,'bridge');
const bridge = join(process.cwd(),'dist/本机试用/StillThinking.app/Contents/MacOS/bridge');
// Simulate a lost receipt after the database has committed a browser event.
await writeFile(wrapper, `#!${process.execPath}
const {spawn}=require('node:child_process');
const fs=require('node:fs');
const marker=__dirname+'/drop';
const client=spawn(${JSON.stringify(bridge)},process.argv.slice(2),{env:{...process.env,HOME:__dirname}});
process.stdin.pipe(client.stdin);
let buffer=Buffer.alloc(0);
client.stdout.on('data',chunk=>{
  buffer=Buffer.concat([buffer,chunk]);
  while(buffer.length>=4 && buffer.length>=4+buffer.readUInt32LE(0)){
    const end=buffer.readUInt32LE(0)+4;
    const frame=buffer.subarray(0,end);
    buffer=buffer.subarray(end);
    const reply=JSON.parse(frame.subarray(4));
    if(reply.body && JSON.parse(reply.body).status==='ready' && fs.existsSync(marker)){
      const n=Number(fs.readFileSync(marker,'utf8'));
      fs.writeFileSync(marker,String(n-1));
      if(n===1) {client.kill();process.exit(0)}
    }
    process.stdout.write(frame);
  }
});
client.on('exit',()=>process.exit(0));
`);
await chmod(wrapper,0o700);
const host = 'com.stillthinking.edge';
await writeFile(join(folder,host+'.json'),JSON.stringify({name:host,path:wrapper,type:'stdio',description:'Testing',allowed_origins:['chrome-extension://gnghbpajnlhbhfpimkpnlmcldnkinlhc/']}));
const proc = spawn(`/Applications/${name}.app/Contents/MacOS/${name}`, [
  '--headless', '--no-first-run', '--disable-background-networking', '--disable-sync',
  `--user-data-dir=${join(temp,'profile')}`, '--remote-debugging-pipe', '--enable-unsafe-extension-debugging', 'about:blank',
], {stdio:['ignore','ignore','ignore','pipe','pipe']});
let tail='', id=0;
const pending=new Map();
function rpc(method,params={},sessionId) {
  const requestId=++id;
  return new Promise((resolve,reject)=>{
    const timer=setTimeout(()=>{pending.delete(requestId);reject(new Error(`timeout ${method} ${params.expression?.slice(0,70)}`));},35000);
    pending.set(requestId, event=>{clearTimeout(timer);pending.delete(requestId);if(event.error)reject(new Error(event.error.message));else resolve(event.result);});
    proc.stdio[3].write(`${JSON.stringify({method,params,id:requestId,...(sessionId&&{sessionId})})}\0`);
  });
}
function sample(url) {
  const id = cases.find(([,u])=>new URL(u).origin===new URL(url).origin)[0];
  const editors = {
    deepseek:'<textarea name="search" placeholder="给 DeepSeek 发送消息 " autocomplete="off"></textarea>',
    chatgpt:'<div contenteditable="true" id="prompt-textarea"></div>',
    claude:'<div class="ProseMirror" contenteditable="true"></div>',
    zhipu:'<div class="chat-textarea"><textarea></textarea></div>',
    kimi:'<div contenteditable="true" class="chat-input-editor"></div>',
    qianwen:'<div contenteditable="true" aria-multiline="true" role="textbox"></div>',
    yuanbao:'<div contenteditable="true" class="ql-editor"></div>',
    zai:'<textarea id="chat-input"></textarea>'
  };
  const button = id === 'yuanbao' ? '<div class="SendButton_sendButton__fixture" title="发送">发送</div>' : '<button aria-label="发送消息">发送</button>';
  return `<meta charset="utf-8"><style>[contenteditable]{width:300px;height:35px}</style><main>${editors[id] || '<textarea></textarea>'}<span id="send">${button}</span></main><section></section><div role="search"><textarea placeholder="搜索"></textarea></div>
  <script>
    const field=document.querySelector('main textarea, main [contenteditable]');
    function send(){
      const p=document.createElement('p');p.dataset.role='user';
      p.textContent=field.value||field.innerText;
      const section = document.querySelector('section');
      if (location.hostname === 'chat.deepseek.com') {
        section.className = 'ds-virtual-list-visible-items';
        const item = document.createElement('div');
        item.dataset.virtualListItemKey = String(section.children.length);
        item.innerHTML = '<div class="ds-message"><div><div class="ds-collapsible-text"></div></div></div>';
        item.querySelector('.ds-collapsible-text').textContent = p.textContent;
        section.append(item);
      } else section.append(p);
      if(field.isContentEditable)field.textContent='';else field.value='';
    }
    document.querySelector('#send').onclick=send;
    field.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();send()}};
    document.querySelector('[role=search] textarea').onkeydown=e=>{e.preventDefault();e.target.value=''};
  </script>`;
}
proc.stdio[4].setEncoding('utf8').on('data', part=>{
  tail+=part;
  let end;
  while((end=tail.indexOf('\0'))>=0){
    const event=JSON.parse(tail.slice(0,end));tail=tail.slice(end+1);
    if(event.method==='Fetch.requestPaused') rpc('Fetch.fulfillRequest',{requestId:event.params.requestId,responseCode:200,responseHeaders:[{name:'Content-Type',value:'text/html; charset=utf-8'}],body:Buffer.from(sample(event.params.request.url)).toString('base64')},event.sessionId).catch(()=>{});
    else if(pending.has(event.id)) pending.get(event.id)(event);
  }
});
async function target(url='about:blank'){
  const {targetId}=await rpc('Target.createTarget',{url});
  const {sessionId}=await rpc('Target.attachToTarget',{targetId,flatten:true});
  const page=(method,params)=>rpc(method,params,sessionId);
  const ui=async expression=>{
    const r=await page('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true,userGesture:true});
    if(r.exceptionDetails)throw new Error(r.exceptionDetails.exception?.description||r.exceptionDetails.text);
    return r.result.value;
  };
  return {page,ui,focus:()=>rpc('Target.activateTarget',{targetId})};
}
async function until(page,expression){
  for(let i=0;i<55;i++){
    if(await page.ui(expression).catch(()=>false))return;
    await wait(120);
  }
  throw new Error(`condition not reached: ${expression}`);
}
async function capture(page,text,pressed='Enter'){
  await page.focus();
  await wait(300);
  await page.ui("document.querySelector('main textarea,main [contenteditable]').focus()");
  await page.page('Input.insertText',{text});
  if(!pressed)return;
  if(pressed==='click'){
    const point=await page.ui("(()=>{const b=document.querySelector('#send>*').getBoundingClientRect();return {x:b.left+4,y:b.top+5}})()");
    for(const type of ['mousePressed','mouseReleased']) await page.page('Input.dispatchMouseEvent',{type,...point,button:'left',clickCount:1});
    return;
  }
  await page.page('Input.dispatchKeyEvent',{type:'keyDown',key:pressed,code:pressed,windowsVirtualKeyCode:13});
  await page.page('Input.dispatchKeyEvent',{type:'keyUp',key:pressed,code:pressed,windowsVirtualKeyCode:13});
}
try {
  const {id} = await rpc('Extensions.loadUnpacked',{path:extension});
  assert.equal(id, 'gnghbpajnlhbhfpimkpnlmcldnkinlhc');
  const base = 'chrome-extension://'+id;
  if (process.env.TEST_GRANTS !== '1') {
    // Seed the previous release in a disposable profile before opening the popup.
    const seed = await target(base+'/privacy.html');
    await until(seed, '!!document.querySelector("main")');
    await seed.ui('('+seedLegacy.toString()+')()');
  }
  const popup = await target(base+'/popup.html');
  await until(popup,"document.querySelector('#deepseek')?.disabled===false");
  const ask = (type,fields={})=>popup.ui('chrome.runtime.sendMessage('+JSON.stringify({type,...fields})+')');
  const grants = await popup.ui('chrome.permissions.getAll()');
  if(process.env.TEST_GRANTS!=='1') {
    assert.deepEqual(grants.origins,[]);
    assert(!grants.permissions.includes('nativeMessaging'));
    console.log('Edge default permissions OK');
    assert.deepEqual((await ask('records')).records,[{source:'doubao',id:'previous',text:'fixture'}]);
    assert.equal(await popup.ui('('+checkUpgrade.toString()+')()'),true);
    await ask('clear');
    assert.equal((await ask('records')).records.length,0);
    console.log('Edge legacy records, non-exportable keys, encrypted queue and deletion OK');
  } else {
    const pages = [];
    for (const [site] of cases) await ask('set-source',{source:site,enabled:true});
    for (const [site,url] of cases) {
      const page=await target();
      await page.page('Fetch.enable',{patterns:[{urlPattern:new URL(url).origin+'/*'}]});
      await page.page('Page.navigate',{url});
      await until(page,"!!document.querySelector('main textarea,main [contenteditable]')");
      pages.push(page);
    }
    console.log("pages loaded"); await wait(1400);
    assert.equal(await popup.ui("document.querySelectorAll('.site').length"),cases.length);
    const first = pages[0];
    await first.ui(`globalThis.normalSend = send; send = () => {
      const p=document.createElement('p');
      document.querySelector('section').className='ds-virtual-list-visible-items';
      p.dataset.virtualListItemKey='reply';
      p.innerHTML='<div class="ds-message"><div><div class="ds-collapsible-text"></div></div><div class="ds-markdown ds-assistant-message-main-content"></div></div>';
      p.querySelector('.ds-collapsible-text').textContent=field.value;
      document.querySelector('section').append(p);
      field.value='';
    }`);
    await capture(first,'清空后出现同文助手回复');
    await wait(500);
    assert.equal((await ask('records')).records.length,0);
    await first.ui('send = globalThis.normalSend');
    console.log('Clear and identical assistant response ignored');
    await first.ui("field.placeholder='Search'");
    await capture(first, '搜索框里的内容');
    await wait(500);
    assert.equal((await ask('records')).records.length,0);
    await first.ui("field.placeholder='给 DeepSeek 发送消息 '");
    await capture(pages[0],'浏览器历史');
    await wait(1200);
    assert.equal((await ask('records')).records.length,1);
    const pairing=await ask('begin');
    if(pairing.error) throw Error(pairing.error);
    const {pending:approval}=await admin('tick');
    assert.equal(pairing.code,approval.code);
    await admin('answer',{request:approval.request,allow:true});
    assert.equal((await ask('check',{grant:pairing.grant})).waiting,false);
    assert.equal((await ask('settings')).desktop.status,'ready');
    assert.equal((await admin('state')).entries.length,0);
    console.log('pair OK'); await wait(3000);
    for (const [i,page] of pages.entries()) {
      const source=cases[i][0];
      await page.focus();
      const pattern=new URL(cases[i][1]).origin+'/*';
      await until(popup,"chrome.tabs.query({url:"+JSON.stringify(pattern)+"}).then(async t=>(await chrome.scripting.executeScript({target:{tabId:t[0].id},func:()=>globalThis.stillThinkingSourceReady?.()===true}))[0].result)");
      await capture(page,source + ' 回车');
      await wait(160);
      await capture(page,source + ' 点击','click');
      await wait(850);
      let saved=[];
      for (let retry=0;retry<25;retry++){
        saved=(await admin('state')).entries.filter(e=>e.source===source).map(e=>e.text).sort();
        if(saved.length>=2)break;
        await wait(180);
      }
      if(saved.length!==2) console.log('diagnosis',source,await page.ui("document.querySelector('section').innerText"));
      assert.deepEqual(saved,[source+' 回车',source+' 点击'].sort(),source);
      await page.page('Page.setWebLifecycleState',{state:'frozen'});
      console.log(source,'Enter + click OK');
    }
    const receipts = (await admin('state')).receipts;
    for (const [source] of cases) {
      assert.equal(typeof receipts[source][1], 'number');
      assert.ok((await admin('state')).entries.some(e => e.source === source && e.id === receipts[source][0]));
    }
    assert.equal((await ask('import')).count,1);
    assert.deepEqual((await admin('state')).receipts, receipts);
    console.log('Automatic delivery receipts exclude history imports');
    await admin('site',{source:'claude',enabled:false});
    const scoped = (await ask('settings')).desktop;
    assert.equal(scoped.enabled.claude,false);
    assert.equal(scoped.enabled.chatgpt,true);
    await admin('site',{source:'claude',enabled:true});
    const tabId = (await popup.ui("chrome.tabs.query({url:'https://chat.deepseek.com/*'})"))[0].id;
    await pages[0].page('Page.setWebLifecycleState',{state:'active'});
    await wait(300);
    await writeFile(join(temp,'drop'),'2');
    await popup.ui("chrome.scripting.executeScript({target:{tabId:"+tabId+"},func:()=>chrome.runtime.sendMessage({type:'record',entry:{id:'lost-receipt',time:new Date().toISOString(),session:'test',text:'回执测试'}})})");
    assert.equal((await admin('state')).entries.length,cases.length*2+2);
    const queued = await popup.ui("new Promise((resolve,reject)=>{const req=indexedDB.open('stillthinking');req.onsuccess=()=>{const q=req.result.transaction('queue').objectStore('queue').getAll();q.onsuccess=()=>resolve(q.result.map(x=>({id:x.id,encrypted:x.body instanceof ArrayBuffer&&!x.text})))}})");
    assert.deepEqual(queued,[{id:'lost-receipt',encrypted:true}]);
    assert.equal((await ask('settings')).count,0);
    assert.equal((await admin('state')).entries.length,cases.length*2+2);
    console.log('encrypted queue survives lost acknowledgement, retry leaves one record');
    await admin('flag',{name:'paused',on:true});
    await capture(pages[0],'不应保存');
    await wait(500);
    assert.equal((await admin('state')).entries.length,cases.length*2+2);
    await admin('revoke',{pk:approval.pk});
    assert.equal((await ask('settings')).desktop.status,'revoked');
    console.log('Edge native messaging, pairing, history import, pause, revoke OK');
    await admin('flag',{name:'paused',on:false});
    const hook = (name)=>spawnSync(bridge,['--codex'],{env:{...process.env,HOME:temp},input:JSON.stringify({hook_event_name:name,prompt:'test Codex user',turn_id:'1',session_id:'fixture'})});
    assert.equal(hook('UserPromptSubmit').status,0);
    await admin('flag',{name:'codex',on:true});
    for(const event of ['UserPromptSubmit','Stop','UserPromptSubmit']) assert.equal(hook(event).status,0);
    assert.deepEqual((await admin('state')).entries.filter(e=>e.source==='codex').map(e=>e.text),['test Codex user']);
    const [firstCodex] = (await admin('state')).entries.filter(e=>e.source==='codex');
    assert.match(firstCodex.conversation, /^[a-f0-9]{64}$/);
    assert.ok(!JSON.stringify(firstCodex).includes('fixture'));
    console.log('Codex bridge prompt only, pseudonymous conversation and deduplication OK');
    const runHook = (source, input) => spawnSync(bridge, ['--'+source], {
      env:{...process.env,HOME:temp}, input:JSON.stringify(input), encoding:'utf8',
    });
    const diagnostics = () => JSON.parse(runHook('connection-status',{}).stdout);
    assert.deepEqual(diagnostics().codexGrouping,{linked:1,multiTurn:0});
    const nextCodex = {hook_event_name:'UserPromptSubmit',session_id:'fixture',turn_id:'2',prompt:'second prompt'};
    runHook('codex', nextCodex);
    runHook('codex', {...nextCodex,session_id:'other'});
    assert.deepEqual(diagnostics().codexGrouping,{linked:3,multiTurn:1});
    assert.ok(!JSON.stringify(diagnostics()).includes(firstCodex.conversation));
    await admin('delete',{source:'codex',id:firstCodex.id});
    assert.deepEqual(diagnostics().codexGrouping,{linked:2,multiTurn:0});
    const user = {hook_event_name:'UserPromptSubmit',prompt:'发给 WorkBuddy',session_id:'w',turn_id:'1'};
    assert.equal(runHook('workbuddy', user).status,0);
    assert.equal((await admin('state')).entries.some(e=>e.source==='workbuddy'),false);
    await admin('flag',{name:'workbuddy',on:true});
    for (const event of [user, user, {...user,hook_event_name:'Stop'}, {...user,role:'assistant',turn_id:'2'}]) {
      assert.equal(runHook('workbuddy',event).stdout.trim(),'{}');
    }
    await admin('flag',{name:'deepseek-harness',on:true});
    const plugin = spawnSync(process.execPath, ['--input-type=module','-e',`
      import { apply } from './dist/本机试用/StillThinking.app/Contents/Resources/deepseek-harness.mjs';
      apply({ on(event,fn) {
        if(event!=='agent/inbox/claimed') throw Error('wrong event');
        for(const kind of ['agent-message','user','user']) fn({message:{
          role:'user',source:{kind},id:kind,content:[{type:'text',text:'发给 Harness'}]
        }});
      }});
    `],{env:{...process.env,HOME:temp}});
    assert.equal(plugin.status,0,plugin.stderr.toString());
    const captured=(await admin('state')).entries;
    assert.deepEqual(captured.filter(e=>e.source==='workbuddy').map(e=>e.text),[user.prompt]);
    assert.deepEqual(captured.filter(e=>e.source==='deepseek-harness').map(e=>e.text),['发给 Harness']);
    const status=JSON.parse(runHook('connection-status',{}).stdout);
    assert.equal(status.recordCounts['deepseek-harness'],1);
    assert.equal(status.recordCounts.workbuddy,1);
    assert.deepEqual(status.pairedSites,[]);
    for (const source of ['codex', 'workbuddy', 'deepseek-harness', 'doubao', 'deepseek']) {
      assert.ok(Number.isSafeInteger(status.lastReceivedAt[source]));
      assert.equal(JSON.stringify(status).includes((await admin('state')).receipts[source][0]), false);
    }
    assert.equal(JSON.stringify(status).includes('发给'),false);
    console.log('WorkBuddy + packaged Harness plugin, isolated sources and private diagnostics OK');
  }
} finally {
  fixture.stdin.end();
  if(proc.exitCode===null&&proc.signalCode===null){const stopped=new Promise(ok=>proc.once('close',ok));proc.kill();await stopped;}
  await rm(temp,{recursive:true,force:true,maxRetries:6});
}

async function seedLegacy() {
  const local = await crypto.subtle.generateKey({name:'AES-GCM',length:256},false,['encrypt','decrypt']);
  const algorithm = {name:'ECDSA',namedCurve:'P-256'};
  const pair = await crypto.subtle.generateKey(algorithm,false,['sign','verify']);
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const body = await crypto.subtle.encrypt({name:'AES-GCM',iv},local,new TextEncoder().encode('pending'));
  await new Promise((resolve,reject)=>{
    const open=indexedDB.open('zhiduo',2);
    open.onupgradeneeded=()=>{
      const db=open.result;
      db.createObjectStore('keys').add({local,signing:pair.privateKey,verify:pair.publicKey},'profile');
      db.createObjectStore('queue',{keyPath:'id'}).add({id:'queued',iv,body,at:Date.now()});
      db.createObjectStore('records',{keyPath:['source','id']}).add({source:'doubao',id:'previous',text:'fixture'});
    };
    open.onsuccess=()=>{open.result.close(); resolve(true)};
    open.onerror=()=>reject(open.error);
  });
}
async function checkUpgrade() {
  const names=(await indexedDB.databases()).map(d=>d.name);
  if(names.includes('zhiduo') || !names.includes('stillthinking'))return false;
  const read = request=>new Promise((resolve,reject)=>{
    request.onsuccess=()=>resolve(request.result);
    request.onerror=()=>reject(request.error);
  });
  const db=await read(indexedDB.open('stillthinking'));
  const {local,signing,verify}=await read(db.transaction('keys').objectStore('keys').get('profile'));
  const {iv,body}=await read(db.transaction('queue').objectStore('queue').get('queued'));
  db.close();
  const result=await crypto.subtle.decrypt({name:'AES-GCM',iv},local,body);
  const algorithm={name:'ECDSA',hash:'SHA-256'};
  const signature=await crypto.subtle.sign(algorithm,signing,result);
  return !local.extractable && !signing.extractable && new TextDecoder().decode(result)==='pending'
    && await crypto.subtle.verify(algorithm,verify,signature,result);
}
