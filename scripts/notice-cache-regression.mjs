// Runs the production ArkTS store with fault-injected file and Preferences APIs under Node 24.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const source = await readFile(new URL('../entry/src/main/ets/data/notices/NoticeCacheStore.ets', import.meta.url), 'utf8');
const imports = `
const preferences = { getPreferences: async () => globalThis.noticeFixture.preferences };
const fs = new Proxy({}, { get: (_, key) => globalThis.noticeFixture.fs[key] });
const AppGlobal = { context: { filesDir: '/fixture' } };
const Log = { w() {} };
const util = { TextEncoder: class { encodeInto(text) { return new TextEncoder().encode(text); } } };
`;
const { stripTypeScriptTypes } = await import('node:module');
const code = stripTypeScriptTypes(source.replace(/^import .*;\r?\n/gm, ''), { mode: 'strip' });
const { NoticeCacheStore } = await import(`data:text/javascript;base64,${Buffer.from(imports + code).toString('base64')}`);

const sid = '3260799999';
const dir = '/fixture/notice_cache';
const file = `${dir}/notice_${sid}.json`;
const key = `visible_v2_${sid}`;
const old = { rowsJson:'[{"title":"离线通知"}]', signature:'old', savedAt:1 };
const updated = { ...old, signature:'new', savedAt:2 };

function fixture(failure = '') {
  const legacy = new Map([[key, JSON.stringify(old)]]);
  const files = new Map([[dir, '']]);
  const check = operation => {
    if (failure === operation) throw new Error(`simulated ${operation} failure`);
  };
  globalThis.noticeFixture = {
    preferences: {
      get: async (name, fallback) => legacy.get(name) ?? fallback,
      delete: async name => { check('preferences'); legacy.delete(name); },
      flush: async () => {},
    },
    fs: {
      OpenMode: { WRITE_ONLY: 1, CREATE: 2, TRUNC: 4 },
      access: async path => files.has(path),
      readText: async path => files.get(path),
      mkdir: async path => files.set(path, ''),
      open: async path => { check('open'); files.set(path, ''); return { fd: path }; },
      write: async (path, bytes) => {
        const content = Buffer.from(bytes);
        files.set(path, content.subarray(0, failure === 'short-write' ? 3 : content.length).toString());
        return failure === 'short-write' ? 3 : content.length;
      },
      fsync: async () => check('fsync'),
      close: async () => {},
      rename: async (from, to) => { check('rename'); files.set(to, files.get(from)); files.delete(from); },
      unlink: async path => files.delete(path),
    },
  };
  return { legacy, files };
}

{
  const { legacy, files } = fixture();
  assert.deepEqual(await NoticeCacheStore.load(sid), old);
  assert.equal(legacy.has(key), false);
  assert.equal(files.has(file), true);
  assert.deepEqual(await NoticeCacheStore.load(sid), old);
  console.log('PASS: successful migration and reopen');
}

for (const failure of ['open', 'short-write', 'fsync', 'rename']) {
  const { legacy, files } = fixture(failure);
  assert.deepEqual(await NoticeCacheStore.load(sid), old);
  assert.equal(legacy.has(key), true);
  assert.equal(files.has(file), false);
  assert.equal(files.has(file + '.tmp'), false);
  assert.deepEqual(await NoticeCacheStore.load(sid), old);

  files.set(file, JSON.stringify(old));
  assert.equal(await NoticeCacheStore.save(sid, updated), false);
  assert.deepEqual(await NoticeCacheStore.load(sid), old);
  console.log(`PASS: ${failure} failure preserves the previous cache`);
}

{
  const { legacy } = fixture('preferences');
  assert.deepEqual(await NoticeCacheStore.load(sid), old);
  assert.equal(legacy.has(key), true);
  assert.deepEqual(await NoticeCacheStore.load(sid), old);
  console.log('PASS: Preferences cleanup failure still returns the migrated cache');
}

{
  fixture();
  const [legacy, written] = await Promise.all([NoticeCacheStore.load(sid), NoticeCacheStore.save(sid, updated)]);
  assert.deepEqual(legacy, old);
  assert.equal(written, true);
  assert.deepEqual(await NoticeCacheStore.load(sid), updated);
  await Promise.all([NoticeCacheStore.save(sid, old), NoticeCacheStore.clear(sid)]);
  assert.equal(await NoticeCacheStore.load(sid), undefined);
  console.log('PASS: overlapping migration, refresh and clear run in order');
}
