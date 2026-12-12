import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';
import vm from 'node:vm';

test('Edge worker without the newly granted native API reports a recovery step', async () => {
  const script = await readFile(new URL('../extension/desktop.js', import.meta.url), 'utf8');
  const worker = vm.createContext({ chrome: { runtime: {} }, TextEncoder });
  vm.runInContext(script, worker);
  await assert.rejects(worker.sendNative({ op: 'hello' }), /edge:\/\/extensions.*重新加载.*刷新对话页/);
});
