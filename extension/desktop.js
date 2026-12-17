// No credentials or private keys are exposed to content scripts.
const host = 'com.stillthinking.edge';
let channel;
let channelIdle;
let chain = Promise.resolve();
function serial(fn) {
  const task = chain.then(fn);
  chain = task.catch(() => {});
  return task;
}
function sendNative(message) {
  return new Promise((resolve, reject) => {
    if (!channel) {
      // A running Edge worker may retain its pre-grant runtime API surface.
      if (typeof chrome.runtime.connectNative !== 'function') {
        reject(new Error('本机通信尚未生效。请到 edge://extensions 重新加载 StillThinking，刷新对话页，再从扩展中连接。'));
        return;
      }
      const next = chrome.runtime.connectNative(host);
      next.onDisconnect.addListener(() => {
        void chrome.runtime.lastError;
        if (channel === next) channel = null;
      });
      channel = next;
    }
    const port = channel;

    clearTimeout(channelIdle);
    const timer = setTimeout(() => { close(); port.disconnect(); }, 4500);
    function cleanup() {
      clearTimeout(timer);
      port.onMessage.removeListener(receive);
      port.onDisconnect.removeListener(close);
    }
    function close() {
      void chrome.runtime.lastError;
      cleanup();
      channel = null;
      reject(new Error('未找到 StillThinking。请先打开 StillThinking，在「收录来源」中展开「网页收录」，安装 Edge 连接器。'));
    }
    function receive(value) {
      cleanup();
      channelIdle = setTimeout(() => { port.disconnect(); channel = null; }, 10000);
      if (value.error) reject(new Error(value.error === 'offline' ? 'StillThinking 未运行，已暂停新收录。请打开 StillThinking。' : '本机服务拒绝了此次请求。'));
      else resolve(value);
    }
    port.onMessage.addListener(receive);
    port.onDisconnect.addListener(close);
    try { port.postMessage(message); } catch { close(); }
  });
}
const bytes = value => Uint8Array.from(atob(value), c => c.charCodeAt(0));
const encode = value => btoa(String.fromCharCode(...new Uint8Array(value)));
const utf8 = new TextEncoder();
const ec = { name: 'ECDSA', namedCurve: 'P-256' };
const hash = { name: 'ECDSA', hash: 'SHA-256' };
async function identity(create) {
  let data = await dbOp('keys', 'readonly', s => s.get('profile'));
  if (!data && create) {
    const pair = await crypto.subtle.generateKey(ec, false, ['sign','verify']);
    const local = await crypto.subtle.generateKey({ name: 'AES-GCM', length: 256 }, false, ['encrypt','decrypt']);
    data = { pk: encode(await crypto.subtle.exportKey('raw', pair.publicKey)), signing: pair.privateKey, local };
    await dbOp('keys', 'readwrite', s => s.add(data, 'profile'));
  }
  if (!data) throw new Error('请重新连接这台电脑。');
  return data;
}
async function verify(answer, server) {
  if (server !== answer.server) throw new Error('本机服务身份已变化，已停止同步。');
  const key = await crypto.subtle.importKey('raw', bytes(server), ec, false, ['verify']);
  if (!await crypto.subtle.verify(hash, key, bytes(answer.signature), utf8.encode(answer.body))) throw new Error('StillThinking 签名不符。');
  return JSON.parse(answer.body);
}
async function request(link, op, payload = {}) {
  const { pk, signing } = await identity(op === 'pair');
  const client = crypto.randomUUID();
  const hello = await sendNative({ op: 'hello', client });
  const server = link.server || hello.server;
  const challenge = await verify(hello, server);
  if (challenge.client !== client) throw new Error('连接校验失败。');
  const body = JSON.stringify({ op, pk, nonce: challenge.nonce, grant: link.grant, ...payload });
  const signature = encode(await crypto.subtle.sign(hash, signing, utf8.encode(body)));
  const answer = await verify(await sendNative({ body, signature }), server);
  if (answer.nonce !== challenge.nonce) throw new Error('回执无效。');
  return { ...answer, server };
}
const queue = fn => dbOp('queue', 'readwrite', fn);
const pending = () => dbOp('queue', 'readonly', s => s.getAll());
async function enqueue(link, entry) {
  const items = await pending();
  if (items.length >= 500) throw new Error('待送达队列已满，请重试或清理。');
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const { local } = await identity();
  const body = await crypto.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: utf8.encode(link.grant) }, local, utf8.encode(JSON.stringify(entry)));
  await queue(s => s.put({ id: entry.id, source: entry.source, grant: link.grant, iv, body, at: Date.now() }));
}
async function delivery(link, status, enabled) {
  for (const item of await pending()) {
    if (item.grant !== link.grant || status.status === 'revoked' || !enabled[item.source] ||
        Date.now() - item.at > 7 * 86400000 || (status.status === 'ready' && !status.enabled[item.source])) {
      await queue(s => s.delete(item.id));
      await chrome.storage.local.set({ warning: '已清除过期或授权已失效的待送达记录。' });
      continue;
    }
    if (status.status !== 'ready') continue;
    const { local } = await identity();
    const raw = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: item.iv, additionalData: utf8.encode(link.grant) }, local, item.body);
    const result = await request(link, 'put', { delivery: 'automatic', entry: JSON.parse(new TextDecoder().decode(raw)) });
    if (result.status !== 'ready') break;
    await queue(s => s.delete(item.id));
  }
}
