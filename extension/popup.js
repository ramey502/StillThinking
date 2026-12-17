for (const [id, name] of Object.entries(SITE_NAMES)) {
  const row = document.createElement('div');
  row.className = 'site';
  const label = document.createElement('span');
  const state = document.createElement('small');
  state.id = id + '-state';
  label.append(name, state);
  const button = document.createElement('button');
  button.id = id;
  button.disabled = true;
  button.textContent = '开启收录';
  button.setAttribute('aria-describedby', state.id);
  row.append(label, button);
  document.querySelector('#sites').append(row);
}
const statusLine = document.querySelector('#status');
const pause = document.querySelector('#pause');
const unpair = document.querySelector('#unpair');
async function ask(type, data) {
  const result = await chrome.runtime.sendMessage({ type, ...data });
  if (!result || result.error) throw new Error(result?.error || '扩展暂时无法连接，请重试。');
  return result;
}

function notice(text = '', error = false) {
  statusLine.textContent = text;
  statusLine.dataset.error = String(error);
  statusLine.hidden = !text;
}

async function refresh() {
  const state = await ask('settings');
  const desktop = state.desktop;
  const hints = { legacy: '旧配对已停用，请重新连接。', paused: 'StillThinking 已暂停收录', revoked: '连接已撤销，请重新授权。' };
  const dismiss = document.querySelector('#dismiss');
  dismiss.hidden = !state.warning;
  dismiss.onclick = async () => { await ask('dismiss'); notice(); await update(); };
  if (desktop) notice(desktop.error || hints[desktop.status] || state.warning || '', !!desktop.error);
  document.querySelector('#destination').textContent = !desktop ? '仅在浏览器' : desktop.status === 'ready' ? '已连接 StillThinking' : '已暂停新收录';
  document.querySelector('#connect').textContent = desktop ? '重新授权网站' : '连接 StillThinking';
  document.querySelector('#queue').textContent = state.count ? state.count + ' 条待送达 · 连接恢复后自动重试' : '';
  document.querySelector('#discard').hidden = !state.count;
  unpair.hidden = !desktop;
  for (const [source, url] of Object.entries(SITE_ORIGINS)) {
    const button = document.getElementById(source);
    const origins = [`${url}/*`];
    const granted = await chrome.permissions.contains({ origins });
    const enabled = granted && state.enabled[source] === true;
    button.textContent = enabled ? '关闭收录' : '开启收录';
    button.setAttribute('aria-label', button.textContent + ' ' + SITE_NAMES[source]);
    button.disabled = false;
    const indicator = document.getElementById(`${source}-state`);
    if (!enabled) indicator.textContent = '未开启';
    else if (state.paused) indicator.textContent = '已暂停';
    else if (state.desktop && state.desktop.status !== "ready") indicator.textContent = '等待工作台连接';
    else if (state.desktop?.blocked?.includes(source)) indicator.textContent = '已在 StillThinking 关闭';
    else if (state.desktop && state.desktop.enabled[source] !== true) indicator.textContent = '请重新授权此网站';
    else indicator.textContent = '已开启';
    button.onclick = async () => {
      button.disabled = true;
      try {
        if (!enabled && !await chrome.permissions.request({ origins })) {
          notice('未授予网站权限，收录保持关闭。');
          return;
        }
        if (enabled && state.count && !confirm('关闭此网站将清除它的待送达记录，继续吗？')) return;
        const change = await ask('set-source', { source, enabled: !enabled });
        if (enabled) await chrome.permissions.remove({ origins });
        notice(change.reload?.includes(source) ? '已开启，请刷新当前对话页。' : '');
      } catch (error) { notice(error.message, true); }
      finally { await update(); }
    };
  }
  pause.textContent = state.paused ? '恢复收录' : '暂停收录';
  pause.disabled = false;
  pause.onclick = async () => {
    pause.disabled = true;
    try { await ask('pause', { paused: !state.paused }); notice(); }
    catch (error) { notice(error.message, true); }
    finally { await update(); }
  };
}

async function update() {
  try { await refresh(); }
  catch (error) { notice(error.message, true); }
}

document.querySelector('#discard').onclick = async () => {
  if (confirm('删除尚未送达的文字？已存入 StillThinking 的记录将保留。')) {
    await ask('clear-pending');
    await update();
  }
};
unpair.onclick = async () => {
  if (!confirm('断开后会清除待送达记录，并暂停收录。若应用未运行，请稍后在 StillThinking 中撤销该授权。')) return;
  try { await ask('unpair'); notice('已断开。恢复后仅保存在此浏览器。'); }
  catch (error) { notice(error.message, true); }
  await update();
};
update();
