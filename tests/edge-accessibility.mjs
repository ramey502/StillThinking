// An offline counterexample, not an alternative collector. Do not attach to an existing browser.
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const profile = await mkdtemp(join(tmpdir(), 'stillthinking-ax-'));
const edge = spawn('/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge', [
  '--headless', '--disable-extensions', '--no-first-run', '--disable-background-networking',
  '--disable-sync', '--user-data-dir=' + profile, '--remote-debugging-pipe', 'about:blank'
], { stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe'] });

const waiting = new Map();
let buffer = '', id = 0;
edge.stdio[4].setEncoding('utf8').on('data', chunk => {
  buffer += chunk;
  const parts = buffer.split('\0');
  buffer = parts.pop();
  for (const line of parts) {
    const packet = JSON.parse(line);
    waiting.get(packet.id)?.(packet);
  }
});
function call(method, params = {}, sessionId) {
  const serial = ++id;
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(Error('Timeout: ' + method)), 15000);
    waiting.set(serial, packet => {
      clearTimeout(timer);
      waiting.delete(serial);
      if (packet.error) reject(Error(packet.error.message));
      else resolve(packet.result);
    });
    edge.stdio[3].write(JSON.stringify({ id: serial, method, params, sessionId }) + '\0');
  });
}

try {
  const { targetId } = await call('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await call('Target.attachToTarget', { targetId, flatten: true });
  const page = (method, params) => call(method, params, sessionId);
  const { frameTree } = await page('Page.getFrameTree');
  await page('Accessibility.enable');
  // Exactly the same visible words. Only the author's markup or explicit accessible
  // label changes. Ignore transient browser node IDs and layout.
  async function project(author, label = '', draft = '') {
    const bubble = !author ? '' : '<p data-message-author-role="' + author + '"' +
      (label ? ' role="group" aria-label="' + label + '"' : '') + '>示例</p>';
    const html = '<main><textarea aria-label="消息">' + draft + '</textarea>' + bubble + '</main>';
    await page('Page.setDocumentContent', { frameId: frameTree.frame.id, html });
    const { nodes } = await page('Accessibility.getFullAXTree');
    return nodes.filter(node => !node.ignored).map(node => ({
      role: node.role?.value, name: node.name?.value, value: node.value?.value
    }));
  }
  const typing = await project(null, '', '示例');
  const cleared = await project(null);
  const sent = await project('user');
  const reply = await project('assistant');
  const incoming = await project('user', '你的消息');
  const assistant = await project('assistant', '助手回复');
  assert(typing.some(n => n.role === 'textbox' && n.value === '示例'));
  for (const tree of [cleared, sent, reply]) {
    assert(tree.some(n => n.role === 'textbox' && !n.value));
  }
  assert(!cleared.some(n => n.name === '示例'));
  assert(sent.some(n => n.name === '示例'));
  assert.deepEqual(sent, reply, 'Re-evaluate browser author metadata if this changes');
  assert.notDeepEqual(incoming, assistant);
  console.log('Empty editor after clear, send and reply. DOM-only authors indistinguishable by AX role/name/value. Explicit author labels distinguishable.');
} finally {
  if (edge.exitCode === null && edge.signalCode === null) {
    const done = once(edge, 'close');
    edge.kill();
    await done;
  }
  await rm(profile, { recursive: true, force: true, maxRetries: 4 });
}
