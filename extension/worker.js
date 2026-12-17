importScripts('sites.js', 'desktop.js', 'records-store.js');
const privateStorage = chrome.storage.local.setAccessLevel({ accessLevel: 'TRUSTED_CONTEXTS' });
const captureFiles = ['sites.js', 'capture.js'];
const extensionPages = ['popup.html', 'records.html', 'connect.html'].map(path => chrome.runtime.getURL(path));

async function refreshRegistration(reconnect) {
  const registered = await chrome.scripting.getRegisteredContentScripts();
  const needsReload = [];
  for (const [id, origin] of Object.entries(SITE_ORIGINS)) {
    const script = registered.some(item => item.id === id);
    const pattern = `${origin}/*`;
    const granted = (await chrome.permissions.contains({ origins: [pattern] })) && (await chrome.storage.local.get('optIn:' + id))['optIn:' + id] === true;
    if (script && !granted) await chrome.scripting.unregisterContentScripts({ ids: [id] });
    if (granted && !script) {
      await chrome.scripting.registerContentScripts([{ id, js: captureFiles, matches: [pattern], runAt: 'document_idle' }]);
    }
    if (granted && (reconnect === id || !script)) {
      const tabs = await chrome.tabs.query({ url: pattern });
      const results = await Promise.allSettled(tabs.filter(tab => Number.isInteger(tab.id) && !tab.incognito).map(async tab => {
        for (const file of captureFiles) {
          await chrome.scripting.executeScript({ target: { tabId: tab.id }, files: [file], injectImmediately: true });
        }
      }));
      if (results.some(result => result.status === 'rejected')) needsReload.push(id);
    }
  }
  return needsReload;
}

let registrations = Promise.resolve();
function scheduleRegistration(reconnect = false) {
  registrations = registrations.catch(() => {}).then(() => refreshRegistration(reconnect));
  return registrations;
}

chrome.runtime.onInstalled.addListener(() => serial(async () => {
  await privateStorage;
  const old = await chrome.storage.local.get('pairing');
  if (old.pairing) {
    await chrome.storage.local.set({ legacy: true });
    await chrome.storage.local.remove('pairing');
  }
  await scheduleRegistration();
}));
chrome.permissions.onAdded.addListener(() => scheduleRegistration().catch(() => {}));
chrome.permissions.onRemoved.addListener(() => scheduleRegistration().catch(() => {}));


async function settings() {
  await privateStorage;
  const values = await chrome.storage.local.get(null);
  const enabled = {};
  const permissions = await chrome.permissions.getAll();
  for (const [source, origin] of Object.entries(SITE_ORIGINS)) {
    enabled[source] = values['optIn:' + source] === true && permissions.origins.includes(origin + '/*');
  }
  return { enabled, link: values.link, legacy: !!(values.pairing || values.legacy), paused: !!values.paused, warning: values.warning };
}
async function badge(text) {
  await chrome.action.setBadgeText({ text });
}
async function status(local, retry = false) {
  if (!local.link) return local.legacy ? { status: 'legacy' } : null;
  try {
    const result = await request(local.link, 'status');
    if ((!local.paused && retry) || result.status === 'revoked') await delivery(local.link, result, local.enabled);
    const count = (await pending()).length;
    await badge(result.status === 'ready' ? (count ? String(count) : '') : 'Ⅱ');
    return result;
  } catch (error) {
    await badge('!');
    return { status: 'offline', error: error.message };
  }
}
function validRecord(record, source) {
  if (record === null || typeof record !== 'object') return null;
  const { id, session, text, time } = record;
  if (![id, session].every(value => typeof value === 'string' && /^[\w.-]{1,128}$/.test(value))) return null;
  if (typeof text !== 'string' || !text.trim() || text.length > 20_000) return null;
  if (typeof time !== 'string' || !Number.isFinite(Date.parse(time))) return null;
  return { id, source, session, text: text.trim(), time: new Date(time).toISOString(), role: 'user' };
}


async function handleUI(message) {
  const local = await settings();
  const link = local.link;
  switch (message.type) {
    case 'settings': {
      const desktop = await status(local, true);
      return { desktop, paused: local.paused, enabled: local.enabled, count: (await pending()).length, warning: local.warning };
    }
    case 'set-source': {
      const { source, enabled } = message;
      if (!Object.hasOwn(SITE_ORIGINS, source) || typeof enabled !== 'boolean') throw new Error('来源无效。');
      await chrome.storage.local.set({ ['optIn:' + source]: enabled });
      if (!enabled) for (const item of await pending()) if (item.source === source) await queue(s => s.delete(item.id));
      return { reload: await scheduleRegistration(source) };
    }
    case 'pause':
      if (typeof message.paused !== 'boolean') throw new Error('状态无效。');
      await chrome.storage.local.set({ paused: message.paused });
      return {};
    case 'begin': {
      if (!Object.values(local.enabled).some(Boolean)) throw new Error('请先在扩展中开启一个网站。');
      if ((await pending()).length) throw new Error('请先处理待送达的记录。');
      const grant = crypto.randomUUID();
      const result = await request({ grant }, 'pair', { enabled: local.enabled });
      if (result.status !== 'pending') throw new Error('还有一项连接待确认，请稍后再试。');
      await chrome.storage.local.set({ candidate: { grant, server: result.server, until: Date.now() + 90000 } });
      return { code: result.code, grant };
    }
    case 'check': {
      const { candidate } = await chrome.storage.local.get('candidate');
      if (candidate?.grant !== message.grant || candidate.until < Date.now()) throw new Error('连接已过期。');
      const result = await request(candidate, 'status');
      if (result.status === 'pending') return { waiting: true };
      if (!['ready','paused'].includes(result.status)) throw new Error('未获授权，请重新连接。');
      await chrome.storage.local.set({ link: candidate });
      await chrome.storage.local.remove(['candidate','pairing','legacy','warning']);
      return { waiting: false };
    }
    case 'dismiss':
      await chrome.storage.local.remove('warning');
      return {};
    case 'clear-pending':
      await queue(s => s.clear());
      await chrome.storage.local.remove('warning');
      return {};
    case 'unpair':
      if (link) await request(link, 'disconnect').catch(() => {});
      await queue(s => s.clear());
      await dbOp('keys','readwrite',s => s.delete('profile'));
      await chrome.storage.local.remove(['link','pairing','legacy','candidate','warning']);
      await chrome.storage.local.set({ paused: true });
      await badge('');
      return {};
    case 'import': {
      if (!link || local.paused) throw new Error('请先连接 StillThinking 并恢复收录。');
      const result = await status(local);
      if (result.status !== 'ready') throw new Error('请确认 StillThinking 正在运行且未暂停。');
      let count = 0;
      for (const entry of await recordOperation('readonly', s => s.getAll())) {
        if (!local.enabled[entry.source] || !result.enabled[entry.source]) continue;
        if ((await request(link, 'put', { entry })).status !== 'ready') throw new Error('导入中断，可以重新导入。');
        count++;
      }
      return { count };
    }
    case 'records':
      return { records: await recordOperation('readonly', store => store.getAll()) };
    case 'delete':
      if (!Object.hasOwn(SITE_ORIGINS, message.source) || typeof message.id !== 'string') throw new Error('记录无效。');
      await recordOperation('readwrite', store => store.delete([message.source, message.id]));
      return {};
    case 'clear':
      await recordOperation('readwrite', store => store.clear());
      return {};
    default:
      throw new Error('操作无效。');
  }
}

async function handlePage(message, sender) {
  const source = sourceForPage(sender.tab?.url || sender.url);
  if (source && new URL(sender.url).origin !== SITE_ORIGINS[source]) return { enabled: false };
  if (!source || sender.frameId !== 0 || sender.tab?.incognito) return { enabled: false };
  if (!await chrome.permissions.contains({ origins: [`${SITE_ORIGINS[source]}/*`] })) return { enabled: false };
  const local = await settings();
  if (local.paused || local.enabled[source] !== true) return { enabled: false };
  const desktop = await status(local);
  if (desktop && (desktop.status !== 'ready' || !desktop.enabled[source])) {
    if (message.type === 'record' && desktop.status === 'offline') {
      await chrome.storage.local.set({ warning: '确认发送时服务离线，有文字未收录。' });
    }
    return { enabled: false };
  }
  if (message.type === 'status') return { enabled: true };
  if (message.type === 'record') {
    const record = validRecord(message.entry, source);
    if (!record) throw new Error('记录无效。');
    if (!local.link) {
      await recordOperation('readwrite', store => store.put(record));
      return { saved: true };
    }
    await enqueue(local.link, record);
    await delivery(local.link, desktop, local.enabled);
    return { queued: (await pending()).length };
  }
  return { enabled: false };
}

chrome.runtime.onMessage.addListener((message, sender, respond) => {
  if (!message || typeof message.type !== 'string') return false;
  serial(() => extensionPages.includes(sender.url) ? handleUI(message) : handlePage(message, sender))
    .then(respond, async error => {
      if (message.type === 'record') {
        await badge('!');
        await chrome.storage.local.set({ warning: '有记录未确认送达。请检查连接和可用空间。' });
      }
      respond({ error: error.message });
    });
  return true;
});
async function retry() {
  for (const item of await pending()) {
    if (Date.now() - item.at <= 7 * 86400000) continue;
    await queue(s => s.delete(item.id));
    await chrome.storage.local.set({ warning: '已清除超过 7 天的待送达记录。' });
  }
  if ((await pending()).length) await status(await settings(), true);
}
chrome.alarms.create('delivery', { periodInMinutes: 1 });
chrome.alarms.onAlarm.addListener(() => serial(retry));
chrome.runtime.onStartup.addListener(() => serial(retry));
