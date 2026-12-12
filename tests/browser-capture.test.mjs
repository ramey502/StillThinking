import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { setImmediate } from 'node:timers/promises';
import vm from 'node:vm';
import { test } from 'node:test';

const script = (await Promise.all(['sites.js', 'capture.js'].map(file =>
  readFile(new URL(`../extension/${file}`, import.meta.url), 'utf8')))).join('\n');

function loadCapture({ enabled = true, url = 'https://chat.deepseek.com/a/chat/s/test-session' } = {}) {
  const timers = new Map();
  const events = {};
  const messages = [];
  const echoes = [];
  let next = 0;
  let now = 0;
  class Element {
    closest(selector) { return selector.includes('aria-hidden') || selector.includes('[role="search"]') ? null : this; }
    getAttribute() { return null; }
    matches() { return false; }
    getClientRects() { return [{}]; }
    getBoundingClientRect() { return { left: 10, right: 400, top: 100, bottom: 130 }; }
  }
  const input = new class extends Element {
    value = '';
    isConnected = true;
  }();
  const context = {
    Date: class extends Date { static now() { return now; } },
    URL, HTMLTextAreaElement: input.constructor, Element, location: new URL(url), queueMicrotask,
    MutationObserver: class { observe() {} disconnect() {} },
    crypto: { randomUUID }, window: { addEventListener() {} },
    document: {
      querySelectorAll(selector) { return selector.startsWith('textarea') ? [input] : echoes; },
      addEventListener(name, run) { events[name] = run; },
    },
    chrome: { runtime: { async sendMessage(message) {
      if (message.type === 'status') return { enabled };
      messages.push(message.entry);
      return { ok: true };
    } } },
    setInterval(run, ms) { timers.set(++next, { run, ms }); return next; },
    clearInterval(id) { timers.delete(id); },
  };
  vm.runInNewContext(script, context);
  return {
    input, messages,
    advance(ms) { now += ms; },
    echo(text) {
      const node = new Element();
      node.closest = () => null;
      node.textContent = text;
      echoes.push(node);
    },
    edit(inputType) { events.beforeinput?.({ target:input, isTrusted:true, inputType }); },
    navigate(path) { context.location = new URL(path,context.location); },
    send(options = {}) { events.keydown({ key: 'Enter', isTrusted: true, target: input, ...options }); },
    click(label) {
      const button = new class extends Element {
        getAttribute(name) { return name === 'aria-label' ? label : null; }
        matches() { return false; }
        getBoundingClientRect() { return { left: 355, right: 387, top: 150, bottom: 182 }; }
      }();
      events.click({ target: button, isTrusted: true });
    },
    tick() { for (const timer of [...timers.values()]) if (timer.ms === 100) timer.run(); },
  };
}

test('records the submitted text after a confirmed send and leaves typing and IME alone', async () => {
  const fixture = loadCapture();
  await setImmediate();
  fixture.input.value = '请先确认交付标准';
  fixture.send({ isComposing: true });
  fixture.send({ shiftKey: true });
  fixture.send({ isTrusted: false });
  fixture.tick();
  assert.equal(fixture.messages.length, 0);
  fixture.send();
  fixture.tick();
  assert.equal(fixture.messages.length, 0);
  fixture.input.value = '';
  fixture.echo('请先确认交付标准');
  fixture.tick();
  fixture.tick();
  assert.equal(fixture.messages.length, 1);
  assert.equal(fixture.messages[0].text, '请先确认交付标准');
  assert.equal(fixture.messages[0].session, 'test-session');
});

test('disabled sources and unrelated domains ignore send events', async () => {
  for (const options of [{ enabled: false }, { url: 'https://other.example/chat' }]) {
    const fixture = loadCapture(options);
    await setImmediate();
    fixture.input.value = '只能在授权来源收录';
    fixture.send();
    fixture.echo(fixture.input.value);
    fixture.input.value = '';
    fixture.tick();
    assert.equal(fixture.messages.length, 0);
  }
});

test('a labeled send button beside the Doubao editor is captured, a clear button is not', async () => {
  const fixture = loadCapture({ url: 'https://www.doubao.com/chat/' });
  await setImmediate();
  fixture.input.value = '删掉的草稿';
  fixture.click('清空');
  fixture.input.value = '';
  fixture.tick();
  assert.equal(fixture.messages.length, 0);
  fixture.input.value = '用发送按钮发出的内容';
  fixture.click('发送');
  fixture.tick();
  assert.equal(fixture.messages.length, 0);
  fixture.input.value = '';
  fixture.echo('用发送按钮发出的内容');
  fixture.tick();
  assert.equal(fixture.messages.length, 1);
  assert.equal(fixture.messages[0].text, '用发送按钮发出的内容');
});

test('only approved chat routes map to the correct source', async () => {
  const ctx={URL};
  vm.runInNewContext(await readFile(new URL('../extension/sites.js', import.meta.url),'utf8'),ctx);
  const cases={
    deepseek:'/a/chat/s/test', doubao:'/chat/123',chatgpt:'/c/123',claude:'/new',
    zhipu:'/chat/general/123',kimi:'/chat/123',qianwen:'/',yuanbao:'/chat/123',zai:'/c/123',
  };
  for(const [id,path] of Object.entries(cases)) {
    const base=ctx.SITE_ORIGINS[id];
    assert.equal(ctx.sourceForPage(base+path),id);
    for(const invalid of ['/sign_in','/settings','/login','/account','/auth/login','/#settings','/search','/share/private']) {
      assert.equal(ctx.sourceForPage(base+invalid),null,id+invalid);
    }
    assert.equal(ctx.sourceForPage(base+'.invalid'+path),null);
  }
  assert.equal(ctx.sourceForPage('bad-url'),null);
  assert.equal(ctx.sourceForPage('http://chatgpt.com/'),null);
});

test('a manual edit or navigation away cancels a pending submit', async () => {
  for (const action of ['deleteContentBackward','insertFromPaste','leave']) {
    const fixture = loadCapture();
    await setImmediate();
    fixture.input.value = '草稿内容';
    fixture.send();
    await setImmediate();
    fixture.tick();
    if (action === 'leave') fixture.navigate('/settings');
    else fixture.edit(action);
    fixture.input.value = '';
    fixture.echo('草稿内容');
    fixture.tick();
    assert.equal(fixture.messages.length, 0, action);
  }
});

test('delayed clearing, old messages and changing conversations do not confirm a draft', async () => {
  const f = loadCapture();
  await setImmediate();
  f.input.value = '重复的消息';
  f.echo(f.input.value);
  f.send();
  await setImmediate();
  f.input.value = '';
  f.tick();
  assert.equal(f.messages.length, 0);
  f.navigate('/a/chat/s/another-chat');
  f.echo('重复的消息');
  f.tick();
  assert.equal(f.messages.length, 0);
});

test('a new chat may gain a URL only with a fresh matching user message', async () => {
  const f = loadCapture({url:'https://www.doubao.com/chat/'});
  await setImmediate();
  f.input.value = '先看报价';
  f.send();
  f.navigate('/chat/new-session');
  f.input.value = '';
  f.tick();
  assert.equal(f.messages.length, 0);
  f.echo('先看报价');
  f.tick();
  f.tick();
  assert.equal(f.messages.length, 1);
  assert.equal(f.messages[0].session, 'new-session');
});

test('clearing alone, even synchronously, never saves text, and late matches expire', async () => {
  const f = loadCapture();
  await setImmediate();
  f.input.value = '不要保存';
  f.send();
  f.input.value = '';
  await setImmediate();
  f.tick();
  assert.equal(f.messages.length, 0);
  f.advance(5000);
  f.echo('不要保存');
  f.tick();
  assert.equal(f.messages.length, 0);
});
