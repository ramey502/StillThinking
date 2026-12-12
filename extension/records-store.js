let database;

function openRecords() {
  if (!database) {
    database = new Promise((resolve, reject) => {
      const request = indexedDB.open('zhiduo', 2);
      request.onupgradeneeded = () => {
        const db = request.result;
        db.createObjectStore('keys');
        db.createObjectStore('queue', { keyPath: 'id' });
        if (!db.objectStoreNames.contains('records')) db.createObjectStore('records', { keyPath: ['source', 'id'] });
      };
      request.onsuccess = () => resolve(request.result);
      request.onerror = () => reject(request.error);
    }).catch(error => {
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
