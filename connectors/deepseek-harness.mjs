// Cordis plugin. Installed beside the signed app's bridge, never on a web page.
import { spawn } from 'node:child_process';
import { fileURLToPath } from 'node:url';

export const name = 'stillthinking';
const bridge = fileURLToPath(new URL('../MacOS/bridge', import.meta.url));

export function submission(message) {
  if (message?.role !== 'user' || message.source?.kind !== 'user' ||
      typeof message.id !== 'string' || !message.id.trim() ||
      !Array.isArray(message.content)) return;
  const prompt = message.content
    .filter(part => part?.type === 'text' && typeof part.text === 'string')
    .map(part => part.text).join('\n').trim();
  if (!prompt || prompt.length > 20000) return;
  return {
    hook_event_name: 'UserPromptSubmit', turn_id: message.id,
    role: 'user', origin: 'user', prompt,
  };
}

export function apply(ctx) {
  // A claimed message excludes unsubmitted edits and cancelled queued drafts.
  // The stock Codex hook flattens multiple sources into one prompt.
  ctx.on('agent/inbox/claimed', ({message}) => {
    const event = submission(message);
    if (!event) return;
    try {
      const child = spawn(bridge, ['--deepseek-harness'], {
        stdio: ['pipe', 'ignore', 'ignore'], timeout: 3000,
      });
      child.on('error', () => {});
      child.stdin.on('error', () => {});
      child.stdin.end(JSON.stringify(event));
    } catch { /* Capture must never interfere with submitting a task. */ }
  });
}
