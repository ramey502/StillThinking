(() => {
  // Registration and a navigation can both inject into the same document.
  if (globalThis.stillThinkingCaptureInstalled) return;
  globalThis.stillThinkingCaptureInstalled = true;
  const editors = 'textarea, [contenteditable="plaintext-only"], [contenteditable="true"][role="textbox"], [contenteditable="true"][data-placeholder], .tiptap[contenteditable="true"], .ProseMirror[contenteditable="true"], [data-lexical-editor="true"], div[contenteditable="true"]';
  const controlSelector = 'button, [role="button"], input[type="submit"], [class*="SendButton_sendButton"], .send-btn, .send-button, [data-testid="send-button"], [data-testid="send_message_button"]';
  const excluded = '[role="search"], [role="dialog"], [aria-modal="true"], form[role="search"], [data-message-author-role], [data-testid="user-message"]';
  function composer(el) {
    if (!el || !shown(el) || el.closest(excluded)) return false;
    const src = sourceForPage(location.href);
    // DeepSeek's chat textarea also has name="search". Ignore just this
    // attribute on the known composer, keeping every other search guard.
    const deepSeekChat = src === 'deepseek' && el.matches('textarea[name="search"]') &&
      /^(?:给\s*DeepSeek\s*发送消息|Message DeepSeek)$/i.test(el.placeholder.trim());
    const hint = ['aria-label','placeholder','data-placeholder','name','id','autocomplete']
      .filter(k => k !== 'name' || !deepSeekChat)
      .map(k => el.getAttribute(k) || '').join(' ');
    if (/search|filter|feedback|password|login|one-time-code|email|rename|title|搜索|查找|反馈|密码|验证码|名称|标题|邮箱/i.test(hint)) return false;
    if (src === 'chatgpt') return el.matches('#prompt-textarea, [data-testid="prompt-textarea"]');
    if (src === 'claude') return el.matches('.ProseMirror, [data-testid="chat-input"]');
    if (src === 'zhipu') return !!el.closest('.chat-textarea,.input-area,.chat-input,.chat-input-box');
    if (src === 'yuanbao') return el.matches('.ql-editor,[data-testid="chat-input"]');
    if (src === 'zai') return el.matches('#chat-input');
    if (src === 'kimi') return el.matches('.chat-input-editor,.ProseMirror,[data-lexical-editor=true],.chat-input textarea');
    if (src === 'qianwen') return el.matches('[role="textbox"][aria-multiline="true"],#chat-input,textarea[placeholder*="千问"]');
    return !!src;
  }
  const sendLabel = /^(发送(?:消息|提示词|信息|问题)?|send(?: message| prompt| now)?)(?:\s*[（(].*)?$/i;
  const otherControl = /搜索|语音|通话|清空|删除|附件|停止|思考|联网|录音|听写|stop|clear|search|attach|voice|microphone|dictat/i;
  const sessionFallback = crypto.randomUUID();
  let pending = null;
  let active = false;

  function shown(element) {
    return element.getClientRects().length > 0 && !element.closest('[aria-hidden="true"]');
  }

  function value(editor) {
    return (editor instanceof HTMLTextAreaElement ? editor.value : editor.innerText || '').trim();
  }

  function sessions() {
    return location.pathname.split('/').findLast(part => /^[\w-]{8,90}$/.test(part) && part !== 'conversation') || sessionFallback;
  }

  function currentEditor() {
    return [...document.querySelectorAll(editors)].filter(composer).at(-1);
  }

  function commonComposer(control, editor) {
    let section = editor.parentElement;
    for (let depth = 0; section && depth < 7; depth++, section = section.parentElement) {
      if (section === document.body || section.matches('main, [role="main"]')) return false;
      if (section.contains(control)) {
        const input = editor.getBoundingClientRect();
        const button = control.getBoundingClientRect();
        return button.top >= input.top - 36 && button.bottom <= input.bottom + 115;
      }
    }
    return false;
  }

  function isSend(control, input) {
    if (!control || control.matches(':disabled, [aria-disabled="true"]')) return false;
    const label = [control.getAttribute('aria-label'), control.getAttribute('title'), control.textContent]
      .find(part => part?.trim())?.trim() || '';
    const marker = control.getAttribute('data-testid') || '';
    if (sourceForPage(location.href) === 'yuanbao' && control.matches('[class*="SendButton_sendButton"]') && sendLabel.test(label)) return true;
    if (control.type === 'submit' && control.form?.contains(input)) return true;
    if (sendLabel.test(label) || control.matches?.('[class*="SendButton_sendButton"],.send-btn,.send-button') || /^(?:chat[-_]input[-_])?send[-_](?:button|message)$/i.test(marker)) {
      const editor = input.getBoundingClientRect();
      const button = control.getBoundingClientRect();
      return button.top >= editor.top - 48 && button.bottom <= editor.bottom + 140 &&
        button.left >= editor.left - 32 && button.right <= editor.right + 128;
    }
    return !otherControl.test(label) && !label && commonComposer(control, input);
  }

  // Generic message containers may also belong to the assistant.
  const outgoing = '[data-message-author-role="user"], [data-role="user"], [data-testid*="send_message"], [data-testid*="user_message"], [data-testid="user-message"], .user-message, .message-item.user, .bubble-user, .user-message-item__text-content';
  function outgoingSelector(source) {
    // DeepSeek uses ds-message for both authors. Only match the user's
    // collapsible body, never a general message, markdown or assistant block.
    if (source !== 'deepseek') return outgoing;
    return outgoing + ', .ds-virtual-list-visible-items [data-virtual-list-item-key] > .ds-message:not(:has(.ds-assistant-message-main-content, .ds-markdown)) > div > .ds-collapsible-text';
  }
  function userEcho(text, start, selector) {
    return [...document.querySelectorAll(selector)].some(element =>
      !start.has(element) && shown(element) &&
      !element.closest('.ds-assistant-message-main-content,.ds-markdown,[data-message-author-role="assistant"],[data-role="assistant"],[contenteditable="true"],button,[role="button"]') &&
      element.textContent?.trim() === text);
  }

  function attempt(editor) {
    const source = sourceForPage(location.href);
    if (!active || pending || !source) return;
    const text = value(editor);
    if (!text || text.length > 20_000) return;
    const path = location.pathname;
    const selector = outgoingSelector(source);
    const knownMessages = new Set(document.querySelectorAll(selector));
    const time = new Date().toISOString();
    const expiry = Date.now() + 5000;
    const stop = () => {
      if (pending !== stop) return;
      clearInterval(timer);
      observer.disconnect();
      pending = null;
    };
    const confirm = () => {
      if (pending !== stop) return;
      if (!active || Date.now() >= expiry || sourceForPage(location.href) !== source) return stop();
      // A first send may assign a permanent URL to a new conversation.
      // A switch between existing threads must never confirm the previous draft.
      const moved = location.pathname !== path;
      if (moved && !/^\/(?:a\/chat|chat|new|c|conversation)?\/?$/.test(path)) return stop();
      // A cleared draft is not evidence of sending, even immediately after Enter.
      if (!userEcho(text, knownMessages, selector)) return;
      stop();
      chrome.runtime.sendMessage({ type: 'record', entry: {
        id: crypto.randomUUID(), text, time, session: sessions(),
      } }).catch(() => {});
    };
    const observer = new MutationObserver(confirm);
    const timer = setInterval(confirm, 100);
    pending = stop;
    observer.observe(document.body, { childList: true, subtree: true, characterData: true });
    queueMicrotask(confirm);
  }

  document.addEventListener('beforeinput', event => {
    if (pending && event.isTrusted) pending();
  }, true);
  window.addEventListener('pagehide', () => pending?.());

  document.addEventListener('keydown', event => {
    if (!event.isTrusted || event.defaultPrevented || event.key !== 'Enter' || event.shiftKey || event.altKey ||
        event.ctrlKey || event.metaKey || event.isComposing || event.keyCode === 229 || event.repeat) return;
    const editor = event.target instanceof Element && event.target.closest(editors);
    if (composer(editor)) {
      pending?.();
      attempt(editor);
    }
  }, true);

  document.addEventListener('click', event => {
    if (!active || !event.isTrusted || !(event.target instanceof Element)) return;
    pending?.();
    const control = event.target.closest(controlSelector);
    if (!control) return;
    const editor = currentEditor();
    if (!editor) return;
    if (isSend(control, editor)) attempt(editor);
  }, true);

  async function updateStatus() {
    if (document.hidden && active) return;
    try {
      active = sourceForPage(location.href) && (await chrome.runtime.sendMessage({ type: 'status' }))?.enabled === true;
    } catch { active = false; }
  }
  // Isolated extension world only. Used by the integration test to wait for
  // a real authorization response after activating a background tab.
  globalThis.stillThinkingSourceReady = () => active;
  updateStatus();
  setInterval(updateStatus, 1800);
  window.addEventListener('focus', updateStatus);
  document.addEventListener('visibilitychange', updateStatus);
})();
