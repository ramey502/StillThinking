// Only the chat routes for each explicitly authorized origin.
var SITE_NAMES = {
  "deepseek": "DeepSeek",
  "doubao": "豆包",
  "chatgpt": "ChatGPT",
  "claude": "Claude",
  "zhipu": "智谱清言",
  "kimi": "Kimi",
  "qianwen": "千问",
  "yuanbao": "腾讯元宝",
  "zai": "Z.ai"
};
var SITE_ORIGINS = {
  "deepseek": "https://chat.deepseek.com",
  "doubao": "https://www.doubao.com",
  "chatgpt": "https://chatgpt.com",
  "claude": "https://claude.ai",
  "zhipu": "https://chatglm.cn",
  "kimi": "https://www.kimi.com",
  "qianwen": "https://www.qianwen.com",
  "yuanbao": "https://yuanbao.tencent.com",
  "zai": "https://zchat.z.ai"
};

var CHAT_ROUTES = {
  deepseek: /^\/(?:a\/chat(?:\/[\w.-]+)*\/?)?$/,
  doubao: /^\/chat(?:\/[\w.-]+)*\/?$/,
  chatgpt: /^\/(?:(?:g\/g-[\w-]+(?:\/project)?(?:\/c\/[\w-]+)?|c\/[\w-]+)\/?)?$/,
  claude: /^\/(?:new|chat\/[\w-]+)\/?$/,
  zhipu: /^\/(?:(?:main\/(?:alltoolsdetail|conversation)|chat|conversation)(?:\/[\w.-]+)*\/?)?$/,
  kimi: /^\/(?:(?:chat|c)(?:\/[\w.-]+)*\/?)?$/,
  qianwen: /^\/(?:(?:chat|c|conversation)(?:\/[\w.-]+)*\/?)?$/,
  yuanbao: /^\/chat(?:\/[\w.-]+)*\/?$/,
  zai: /^\/(?:(?:c|chat)\/[\w-]+\/?)?$/,
};
function sourceForPage(page) {
  if (!page) return null;
  let url;
  try { url = new URL(page); } catch { return null; }
  const source = Object.keys(SITE_ORIGINS).find(id => url.origin === SITE_ORIGINS[id]);
  if (!source || !CHAT_ROUTES[source].test(url.pathname)) return null;
  if (/^#\/?(?:settings|auth|login|account|feedback|search|share)\b/i.test(url.hash)) return null;
  return source;
}
