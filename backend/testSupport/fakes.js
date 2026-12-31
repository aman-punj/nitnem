'use strict';

// Offline fakes for the sync tests: firebase-admin (in memory) and fetch.
// Requiring this file has no effect until install() is called.

const Module = require('node:module');

const DELETE = Symbol('delete');
const SERVER_TIME = 'SERVER_TIME';
const clone = (value) => (value === undefined ? undefined : structuredClone(value));
const tick = () => new Promise((resolve) => setImmediate(resolve));

const state = {};

function reset() {
  Object.assign(state, {
    docs: new Map(),
    versions: new Map(),
    writes: [], // { path, op }
    events: [], // 'commit' | 'send' in order
    sent: [],
    sendErrors: [], // each send takes one; an Error rejects it
    onSend: null,
    routes: new Map(),
    requests: [],
    unexpected: [],
    sleeps: [],
    txAttempts: 0,
    failCommit: null,
  });
}

function apply(path, data, { merge = false, update = false } = {}) {
  const old = state.docs.get(path);
  if (update && !old) throw new Error(`NOT_FOUND: ${path}`);
  const next = merge || update ? { ...old } : {};
  for (const [key, value] of Object.entries(data)) {
    if (value === undefined) throw new Error(`undefined field ${key}`);
    if (value === DELETE) {
      if (!merge && !update) throw new Error('delete() needs merge or update');
      delete next[key];
    } else next[key] = value;
  }
  state.docs.set(path, next);
  state.versions.set(path, (state.versions.get(path) ?? 0) + 1);
  state.writes.push({ path, op: update ? 'update' : 'set' });
}

function snapshot(path) {
  const data = clone(state.docs.get(path));
  return { exists: data !== undefined, data: () => data };
}

function docRef(path) {
  return {
    path,
    async get() {
      await tick();
      return snapshot(path);
    },
    async set(data, options) {
      await tick();
      apply(path, data, options);
    },
    async update(data) {
      await tick();
      apply(path, data, { update: true });
    },
  };
}

// Optimistic transaction: retried when a document it read changed before commit.
async function runTransaction(callback) {
  for (let attempt = 0; attempt < 5; attempt++) {
    state.txAttempts++;
    const reads = new Map();
    const pending = [];
    const tx = {
      async get(ref) {
        if (pending.length) throw new Error('transaction read after write');
        await tick();
        reads.set(ref.path, state.versions.get(ref.path) ?? 0);
        return snapshot(ref.path);
      },
      set(ref, data, options) {
        pending.push([ref.path, data, options]);
      },
      update(ref, data) {
        pending.push([ref.path, data, { update: true }]);
      },
    };
    const result = await callback(tx);
    await tick();
    if ([...reads].some(([p, v]) => (state.versions.get(p) ?? 0) !== v)) continue;
    if (state.failCommit) throw state.failCommit;
    for (const write of pending) apply(...write);
    if (pending.length) state.events.push('commit');
    return result;
  }
  throw new Error('transaction contention');
}

const firestore = () => ({
  collection: (name) => ({
    doc: (id) => docRef(`${name}/${id}`),
    async add(data) {
      const ref = docRef(`${name}/auto-${state.docs.size + 1}`);
      await ref.set(data);
      return ref;
    },
  }),
  runTransaction,
});
firestore.FieldValue = { serverTimestamp: () => SERVER_TIME, delete: () => DELETE };

const fakeAdmin = {
  firestore,
  messaging: () => ({
    async send(message) {
      await tick();
      if (state.onSend) await state.onSend();
      const error = state.sendErrors.shift();
      if (error) throw error;
      state.sent.push(message);
      state.events.push('send');
      return `message-${state.sent.length}`;
    },
  }),
};

async function fakeFetch(input) {
  const url = new URL(String(input));
  const key = url.origin + url.pathname;
  state.requests.push(String(input));
  await tick();
  const route = state.routes.get(key);
  if (!route) {
    state.unexpected.push(key);
    throw new Error(`UNEXPECTED URL ${key}`);
  }
  const reply = typeof route === 'function' ? await route() : route;
  if (reply.throws) throw new Error(reply.throws);
  return {
    ok: reply.status >= 200 && reply.status < 300,
    status: reply.status,
    async json() {
      if (reply.raw !== undefined) return JSON.parse(reply.raw);
      return clone(reply.body);
    },
  };
}

function install() {
  const load = Module._load;
  Module._load = function (request, ...rest) {
    if (request === 'firebase-admin') return fakeAdmin;
    return load.call(this, request, ...rest);
  };
  global.fetch = fakeFetch;
  // Retry delays run at once, but are recorded.
  const realSetTimeout = global.setTimeout;
  global.setTimeout = (fn, ms, ...args) => {
    if (ms >= 1000) {
      state.sleeps.push(ms);
      return realSetTimeout(fn, 0, ...args);
    }
    return realSetTimeout(fn, ms, ...args);
  };
  const realLog = console.log;
  console.log = (first, ...rest) => {
    if (typeof first === 'string' && first.startsWith('{"ts":')) return;
    realLog(first, ...rest);
  };
}

// ── Response builders ───────────────────────────────────────────────────────

const GN = 'https://api.gurbaninow.com/v2/hukamnama';
const BD = 'https://api.banidb.com/v2/hukamnamas';
const path = (date) => date.split('-').map(Number).join('/');
const parts = (date) => date.split('-').map(Number);

function gurbaniNow(date, lines, { ang = 661 } = {}) {
  const [year, monthno, day] = parts(date);
  return {
    status: 200,
    body: {
      date: { gregorian: { monthno, date: day, year } },
      hukamnamainfo: { pageno: ang },
      hukamnama: lines.map((unicode, i) => ({
        line: {
          gurmukhi: { unicode },
          translation: {
            english: { default: `english ${i}` },
            punjabi: { default: { unicode: `ਅਰਥ ${i}` } },
          },
        },
      })),
      error: false,
    },
  };
}

const notPublished = () => ({
  status: 500,
  body: { error: { status_code: 500, message: 'Hukamnama not available for this day.' } },
});

function baniDb(date, lines, { ang = 661 } = {}) {
  const [year, month, day] = parts(date);
  return {
    status: 200,
    body: {
      date: { gregorian: { month, date: day, year } },
      shabads: [
        { shabadInfo: { pageNo: ang }, verses: lines.map((unicode) => ({ verse: { unicode } })) },
      ],
    },
  };
}

const world = {
  gn: (date, reply) => state.routes.set(`${GN}/${path(date)}`, reply),
  bd: (date, reply) => state.routes.set(`${BD}/${path(date)}`, reply),
};

reset();

module.exports = { install, reset, state, world, gurbaniNow, baniDb, notPublished, SERVER_TIME };
