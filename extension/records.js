const names = SITE_NAMES;
const date = document.querySelector('#date');
const list = document.querySelector('#records');
const clear = document.querySelector('#clear');
const status = document.querySelector('#status');

function localDate(value) {
  const time = new Date(value);
  return `${time.getFullYear()}-${String(time.getMonth() + 1).padStart(2, '0')}-${String(time.getDate()).padStart(2, '0')}`;
}
date.value = localDate(Date.now());

async function ask(type, data) {
  const response = await chrome.runtime.sendMessage({ type, ...data });
  if (!response || response.error) throw new Error(response?.error || '无法读取记录。');
  return response;
}

async function refresh(change) {
  try {
    if (change) await change();
    const { records } = await ask('records');
    clear.hidden = records.length === 0;
    const visible = records.filter(item => localDate(item.time) === date.value).sort((a, b) => b.time.localeCompare(a.time));
    if (!visible.length) {
      const empty = document.createElement('p');
      empty.className = 'empty';
      empty.textContent = '这一天还没有浏览器记录。';
      list.replaceChildren(empty);
    } else {
      list.replaceChildren(...visible.map(item => {
        const row = document.querySelector('#record-template').content.firstElementChild.cloneNode(true);
        const time = row.querySelector('time');
        time.dateTime = item.time;
        time.textContent = new Date(item.time).toLocaleTimeString('zh-CN', { hour: '2-digit', minute: '2-digit' });
        row.querySelector('strong').textContent = names[item.source];
        row.querySelector('p').textContent = item.text;
        row.querySelector('button').onclick = () => {
          if (confirm('删除这条本机记录？')) refresh(() => ask('delete', { source: item.source, id: item.id }));
        };
        return row;
      }));
    }
    status.hidden = true;
  } catch (error) { status.textContent = error.message; status.hidden = false; }
}

date.onchange = () => refresh();
clear.onclick = () => { if (confirm('清空浏览器中的所有 StillThinking 记录？')) refresh(() => ask('clear')); };
window.addEventListener('focus', () => refresh());
refresh();
document.querySelector('#import').onclick = async event => {
  if (!confirm('将当前已授权网站的全部浏览器历史导入 StillThinking？原件仍会保留。')) return;
  const button = event.currentTarget;
  button.disabled = true;
  try {
    const { count } = await ask('import');
    status.textContent = '已处理 ' + count + ' 条，重复或已在 StillThinking 删除的记录不会再次写入。';
  } catch (error) { status.textContent = error.message; }
  finally { status.hidden = false; button.disabled = false; }
};
