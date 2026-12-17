const button = document.querySelector('#connect');
const statusLine = document.querySelector('#status');
const code = document.querySelector('#code');
async function ask(type, data) {
  const response = await chrome.runtime.sendMessage({ type, ...data });
  if (response.error) throw new Error(response.error);
  return response;
}
ask('settings').then(({enabled}) => {
  const sites = Object.keys(SITE_NAMES).filter(id => enabled[id]).map(id => SITE_NAMES[id]);
  document.querySelector('#sites').textContent = sites.join(' · ') || '请先在扩展中开启一个网站，再刷新本页。';
  button.disabled = !sites.length;
}).catch(e => { statusLine.textContent = e.message; });
button.onclick = async () => {
  button.disabled = true;
  try {
    if (!await chrome.permissions.request({permissions:['nativeMessaging']})) throw new Error('未授予本机通信权限。');
    const pair = await ask('begin');
    code.textContent = pair.code;
    statusLine.textContent = '核对两边的号码后，请在 StillThinking 中确认。90 秒有效。';
    do {
      await new Promise(r => setTimeout(r, 1200));
    } while ((await ask('check', {grant:pair.grant})).waiting);
    statusLine.textContent = '已连接。之后的记录会送往 StillThinking。可以关闭此页。';
    button.hidden = true;
  } catch (e) {
    statusLine.textContent = e.message;
    button.disabled = false;
  } finally { code.textContent = ''; }
};
