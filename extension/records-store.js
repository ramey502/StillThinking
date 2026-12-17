let database;
const previousDatabase = 'zhiduo';
const recordStores = ['records', 'keys', 'queue'];

function completed(request) {
  return new Promise((resolve, reject) => {
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

async function legacySnapshot() {
  // Opening a nonexistent name creates an empty database, so enumerate first.
  if (!(await indexedDB.databases()).some(item => item.name === previousDatabase)) return null;
  const db = await completed(indexedDB.open(previousDatabase));
  try {
    const names = [...db.objectStoreNames];
    if (!names.includes('records') || names.some(name => !recordStores.includes(name))) {
      throw new Error('旧记录格式无法识别，已停止升级。');
    }
    const tx = db.transaction(names);
    return await Promise.all(names.map(async name => {
      const store = tx.objectStore(name);
      const [keys, values] = await Promise.all([completed(store.getAllKeys()), completed(store.getAll())]);
      // Keep CryptoKeys and encrypted queue entries in structured-clone form.
      return { name, keys, values };
    }));
  } finally {
    db.close();
  }
}

async function migrateRecords() {
  const old = await legacySnapshot();
  const request = indexedDB.open('stillthinking', 1);
  request.onupgradeneeded = () => {
    const db = request.result;
    db.createObjectStore('records', { keyPath: ['source', 'id'] });
    db.createObjectStore('keys');
    db.createObjectStore('queue', { keyPath: 'id' });
    const metadata = db.createObjectStore('metadata');
    if (!old) return;
    // Data and the marker commit together. A failed copy aborts creation.
    for (const {name, keys, values} of old) {
      const store = request.transaction.objectStore(name);
      values.forEach((value, index) => {
        if (name === 'keys') store.add(value, keys[index]);
        else store.add(value);
      });
    }
    metadata.add(true, 'cleanupPending');
  };
  const db = await completed(request);
  try {
    const pending = await completed(db.transaction('metadata').objectStore('metadata').get('cleanupPending'));
    if (old) {
      if (!pending) throw new Error('发现两个浏览器记录库，已停止升级。');
      for (const {name, keys} of old) {
        const saved = await completed(db.transaction(name).objectStore(name).getAllKeys());
        if (indexedDB.cmp(saved, keys) !== 0) throw new Error('记录校验失败，旧库已保留。');
      }
      // Cleanup only after the new database is durable and all keys match.
      // Leaving an old plaintext copy would defeat later user deletions.
      const removal = indexedDB.deleteDatabase(previousDatabase);
      removal.onblocked = () => chrome.storage.local.set({ warning: '请关闭旧版记录页后重新打开扩展。' });
      await completed(removal);
    }
    if (pending) await completed(db.transaction('metadata', 'readwrite').objectStore('metadata').delete('cleanupPending'));
    return db;
  } catch (error) {
    db.close();
    throw error;
  }
}

function openRecords() {
  if (!database) {
    database = migrateRecords().catch(error => {
      database = undefined;
      throw error;
    });
  }
  return database;
}

async function dbOp(name, mode, operation) {
  const db = await openRecords();
  return new Promise((resolve, reject) => {
    const tx = db.transaction(name, mode);
    const request = operation(tx.objectStore(name));
    tx.oncomplete = () => resolve(request.result);
    tx.onabort = () => reject(tx.error || new Error('浏览器无法访问本机记录。'));
  });
}
const recordOperation = (mode, operation) => dbOp('records', mode, operation);
