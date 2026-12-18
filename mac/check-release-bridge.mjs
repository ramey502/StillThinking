// The shipping bridge accepts only the Edge Add-ons identity. Run a minimal
// native-messaging exchange with no journal, user home or browser involved.
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';

const home = mkdtempSync(join(tmpdir(), 'stillthinking-check-'));
const frame = text => {
  const data = Buffer.from(text);
  const length = Buffer.alloc(4);
  length.writeUInt32LE(data.length);
  return Buffer.concat([length, data]);
};
try {
  for (const [id, allowed] of [
    ['cdeeigkfegjiipbcgdccgemcfbhbejop', true],
    ['gnghbpajnlhbhfpimkpnlmcldnkinlhc', false],
    ['a'.repeat(32), false],
  ]) {
    const result = spawnSync(process.argv[2], ['chrome-extension://' + id + '/'], {
      input: frame('{}'), env: { HOME: home }, timeout: 5000,
    });
    assert.equal(result.status, 0, 'Bridge launch failed');
    assert.deepEqual(result.stdout, allowed ? frame('{"error":"offline"}') : Buffer.alloc(0),
      'Unexpected Edge origin policy for ' + id);
  }
} finally {
  rmdirSync(home);
}
