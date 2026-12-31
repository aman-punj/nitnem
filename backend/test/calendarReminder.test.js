'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const { spawnSync } = require('node:child_process');
const path = require('node:path');
const {
  ALLOWED_TOPICS,
  topicFor,
  runCalendarReminder,
  createCalendarReminderHandler,
} = require('../src/calendarReminder');

// ── Fakes ────────────────────────────────────────────────────────────────────

const ev = (date, extra = {}) => ({
  id: 'e1', date, type: 'gurpurab', notify: true,
  title: { en: 'Parkash Purab', pa: 'ਪ੍ਰਕਾਸ਼ ਪੁਰਬ' }, ...extra,
});

function fakeDb(events, meta = {}) {
  const docs = new Map();
  if (events !== null) docs.set('app_config/calendar', { schema: 1, validTo: '2027-12-31', events, ...meta });
  let queue = Promise.resolve();
  let writes = 0;

  const ref = (key) => ({
    key,
    async get() {
      const value = docs.get(key);
      return { exists: value !== undefined, data: () => value && { ...value } };
    },
    async create(data) {
      if (docs.has(key)) throw Object.assign(new Error('ALREADY_EXISTS'), { code: 6 });
      writes += 1;
      docs.set(key, { ...data });
    },
    async update(data) {
      writes += 1;
      docs.set(key, { ...docs.get(key), ...data });
    },
  });

  return {
    docs,
    get writes() { return writes; },
    collection: (name) => ({ doc: (id) => ref(`${name}/${id}`) }),
    runTransaction(fn) {
      const run = queue.then(() => fn({
        get: (r) => r.get(),
        update: (r, data) => { r.update(data); },
      }));
      queue = run.catch(() => {});
      return run;
    },
  };
}

function fakeMessaging(shouldFail = () => false, code = 'messaging/invalid-argument') {
  const sent = [];
  return {
    sent,
    async send(message) {
      if (shouldFail(message)) throw Object.assign(new Error('boom'), { code });
      sent.push(message);
      return `msg-${sent.length}`;
    },
  };
}

function fakeLogger() {
  const lines = [];
  const log = (level) => (text, meta) => lines.push({ level, text, meta });
  return { lines, info: log('info'), warn: log('warn'), error: log('error') };
}

const ON = { CALENDAR_NOTIFICATIONS_ENABLED: 'true' };
const EVENING = new Date('2027-01-04T12:30:00Z'); // 18:00 IST
const DAY = '2027-01-05';

function setup({ events = [ev(DAY)], meta, env = ON, now = EVENING, messaging = fakeMessaging() } = {}) {
  const deps = { db: fakeDb(events, meta), messaging, now, env, logger: fakeLogger() };
  // Sends need an explicit dryRun:false; raw() passes the body through untouched.
  const raw = (body) => runCalendarReminder({ ...deps, body });
  const run = (body = {}) => raw({ dryRun: false, ...body });
  return { ...deps, run, raw };
}

const topics = (messaging) => messaging.sent.map((m) => m.topic);

// ── Topics ───────────────────────────────────────────────────────────────────

test('topic allow-list is frozen and complete', () => {
  assert.ok(Object.isFrozen(ALLOWED_TOPICS));
  assert.deepEqual([...ALLOWED_TOPICS], ['calendar_test', 'calendar_en', 'calendar_pa']);
  assert.equal(topicFor({ test: false, lang: 'en' }), 'calendar_en');
  assert.equal(topicFor({ test: false, lang: 'pa' }), 'calendar_pa');
  assert.equal(topicFor({ test: true, lang: 'pa' }), 'calendar_test');
  assert.throws(() => topicFor({ test: false, lang: 'xx' }));
  assert.throws(() => topicFor({ test: false, lang: 'toString' }));
});

test('request cannot supply topic, title or body', async () => {
  const { run, messaging } = setup();
  await run({ topic: 'other', condition: "'x' in topics", token: 't', title: 'T', body: 'B', lang: 'xx' });
  assert.deepEqual(topics(messaging), ['calendar_en', 'calendar_pa']);
  for (const m of messaging.sent) {
    assert.notEqual(m.notification.title, 'T');
    assert.notEqual(m.notification.body, 'B');
    assert.equal(m.condition, undefined);
    assert.equal(m.token, undefined);
  }
});

test('source never names another topic', () => {
  const source = fs.readFileSync(path.join(__dirname, '../src/calendarReminder.js'), 'utf8').toLowerCase();
  for (const name of ['hukamnama', 'announcement', 'live_kirtan', 'kumnama']) {
    assert.ok(!source.includes(name), name);
  }
});

// ── Message ──────────────────────────────────────────────────────────────────

test('live message text and shape', async () => {
  const { run, messaging, db } = setup();
  const { status, body } = await run();
  assert.equal(status, 200);
  assert.equal(body.success, true);
  const [en, pa] = messaging.sent;
  assert.deepEqual(en.notification, { title: 'Tomorrow: Parkash Purab', body: 'Parkash Purab — 5 January 2027' });
  assert.deepEqual(pa.notification, { title: 'ਭਲਕੇ: ਪ੍ਰਕਾਸ਼ ਪੁਰਬ', body: 'ਪ੍ਰਕਾਸ਼ ਪੁਰਬ — 5 ਜਨਵਰੀ 2027' });
  assert.deepEqual(en.data, { type: 'calendar', date: DAY });
  assert.equal(en.android.priority, 'high');
  assert.equal(en.android.notification.channelId, 'nitnem_daily');
  assert.equal(en.apns.payload.aps.sound, 'default');
  for (const [m, lang] of [[en, 'en'], [messaging.sent[1], 'pa']]) {
    assert.equal(m.android.notification.tag, `calendar_${DAY}_${lang}`);
    assert.equal(m.apns.headers['apns-collapse-id'], `calendar_${DAY}_${lang}`);
    assert.ok(Buffer.byteLength(m.apns.headers['apns-collapse-id']) <= 64);
  }
  assert.equal(db.docs.get(`calendar_sends/${DAY}_en`).status, 'sent');
  assert.equal(db.docs.get(`calendar_sends/${DAY}_en`).messageId, 'msg-1');
});

test('two events on one day make one ordered notification per language', async () => {
  const named = (type, name) => ev(DAY, { type, title: { en: name, pa: name } });
  const { run, messaging } = setup({
    events: [named('other', 'D'), named('sangrand', 'C'), named('shaheedi', 'B'), named('gurpurab', 'A')],
  });
  await run();
  assert.equal(messaging.sent.length, 2);
  assert.equal(messaging.sent[0].notification.title, 'Tomorrow: A');
  assert.equal(messaging.sent[0].notification.body, 'A • B • C • D — 5 January 2027');
});

// ── Test mode, switch and dry run ────────────────────────────────────────────

test('test mode only ever uses the test topic, ignores window and switch', async () => {
  const { run, messaging, db } = setup({ env: {}, now: new Date('2027-01-04T01:00:00Z') });
  const { body } = await run({ test: true });
  assert.equal(body.dryRun, false);
  assert.deepEqual(topics(messaging), ['calendar_test', 'calendar_test']);
  assert.ok(messaging.sent.every((m) => m.notification.title.startsWith('[TEST] ')));
  const ids = [...db.docs.keys()].filter((k) => k.startsWith('calendar_sends/'));
  assert.ok(ids.length === 2 && ids.every((k) => k.startsWith('calendar_sends/test_')));
});

test('test sends never block live ones', async () => {
  const { run, messaging } = setup();
  await run({ test: 'true', date: DAY });
  await run();
  assert.deepEqual(topics(messaging).slice(2), ['calendar_en', 'calendar_pa']);
});

test('test mode can try a chosen date', async () => {
  const { run, messaging } = setup({ events: [ev('2027-04-14')] });
  await run({ test: true, date: '2027-04-14' });
  assert.equal(messaging.sent[0].data.date, '2027-04-14');
});

test('date without test needs a dry run', async () => {
  for (const env of [ON, {}]) {
    const { run, messaging } = setup({ env });
    assert.equal((await run({ date: DAY })).status, 400);
    assert.equal((await run({ date: DAY, dryRun: false })).status, 400);
    const ok = await run({ date: DAY, dryRun: true });
    assert.equal(ok.status, 200);
    assert.equal(ok.body.notifications.length, 2);
    assert.equal(messaging.sent.length, 0);
  }
  const { run } = setup();
  assert.equal((await run({ test: true, date: '2027-02-30' })).status, 400);
});

test('switch off or not exactly "true" means dry run', async () => {
  for (const value of [undefined, '', 'false', 'TRUE', '1', true]) {
    const { run, messaging, db } = setup({ env: { CALENDAR_NOTIFICATIONS_ENABLED: value } });
    const { status, body } = await run();
    assert.equal(status, 200);
    assert.equal(body.dryRun, true);
    assert.match(body.note, /dry run/);
    assert.equal(messaging.sent.length, 0);
    assert.equal(db.writes, 0);
  }
});

test('dry run returns the exact content and writes nothing', async () => {
  const { run, messaging, db } = setup();
  const { body } = await run({ dryRun: true });
  assert.equal(messaging.sent.length, 0);
  assert.equal(db.writes, 0);
  assert.deepEqual(body.notifications[0], {
    lang: 'en', topic: 'calendar_en', title: 'Tomorrow: Parkash Purab',
    body: 'Parkash Purab — 5 January 2027', date: DAY,
  });
});

test('booleans are parsed strictly', async () => {
  for (const dryRun of [true, 'true', 'TRUE', 'yes', 1, 0, '', null, {}]) {
    const { run, messaging } = setup();
    assert.equal((await run({ dryRun })).body.dryRun, true, JSON.stringify(dryRun));
    assert.equal(messaging.sent.length, 0);
  }
  for (const dryRun of [false, 'false']) {
    const { run, messaging } = setup();
    await run({ dryRun });
    assert.equal(messaging.sent.length, 2);
  }
  for (const value of ['TRUE', 'yes', 1, null]) {
    const { run, messaging } = setup();
    assert.equal((await run({ test: value })).status, 400);
    assert.equal(messaging.sent.length, 0);
  }
});

// ── Dates and window ─────────────────────────────────────────────────────────

test('tomorrow is calculated in IST', async () => {
  const cases = [
    ['2027-01-04T18:29:00Z', '2027-01-05'],
    ['2027-01-04T18:30:00Z', '2027-01-06'],
    ['2027-01-31T12:30:00Z', '2027-02-01'],
    ['2027-01-30T18:30:00Z', '2027-02-01'],
    ['2026-12-31T12:30:00Z', '2027-01-01'],
    ['2026-12-31T18:30:00Z', '2027-01-02'],
  ];
  for (const [now, expected] of cases) {
    const { run } = setup({ now: new Date(now) });
    assert.equal((await run({ dryRun: true })).body.date, expected, now);
  }
});

test('send window is 17:00 to 23:00 IST, end exclusive', async () => {
  const cases = [
    ['2027-01-04T11:29:59Z', false],
    ['2027-01-04T11:30:00Z', true],
    ['2027-01-04T17:29:59Z', true],
    ['2027-01-04T17:30:00Z', false],
  ];
  for (const [now, allowed] of cases) {
    const { run, messaging } = setup({ now: new Date(now) });
    const { status, body } = await run();
    assert.equal(status, allowed ? 200 : 500, now);
    assert.equal(body.success, allowed);
    assert.equal(messaging.sent.length, allowed ? 2 : 0, now);
    if (!allowed) assert.match(body.reason, /window/);
  }
});

// ── Calendar data ────────────────────────────────────────────────────────────

test('notify false, other days and malformed events are ignored', async () => {
  const { run, messaging } = setup({
    events: [
      null, 5, 'x', {}, { date: DAY, notify: true }, ev(DAY, { title: null }),
      ev(DAY, { title: { en: '  ', pa: 7 } }), ev(DAY, { notify: false }),
      ev(DAY, { notify: 'true' }), ev('2027-01-06'),
    ],
  });
  const { status, body } = await run();
  assert.equal(status, 200);
  assert.match(body.reason, /No events/);
  assert.equal(messaging.sent.length, 0);
});

test('missing document or events list is success with a reason', async () => {
  for (const events of [null, 'oops']) {
    const { run, messaging } = setup({ events });
    const { status, body } = await run();
    assert.equal(status, 200);
    assert.equal(body.success, true);
    assert.ok(body.reason);
    assert.equal(messaging.sent.length, 0);
  }
});

async function assertSkipped(meta, pattern) {
  for (const body of [{}, { test: true }, { dryRun: true }]) {
    const { run, messaging, db, logger } = setup({ meta });
    const res = await run(body);
    const label = `${JSON.stringify(meta)} ${JSON.stringify(body)}`;
    assert.equal(res.status, 200, label);
    assert.match(res.body.reason, pattern, label);
    assert.deepEqual(res.body.notifications, [], label);
    assert.equal(messaging.sent.length, 0, label);
    assert.equal(db.writes, 0, label);
    assert.ok(logger.lines.some((l) => l.level === 'warn'), label);
  }
}

test('a schema other than the number 1 sends nothing', async () => {
  for (const schema of [undefined, null, '1', 2, 0, true]) {
    await assertSkipped({ schema }, /schema/);
  }
});

test('a missing or unreal validTo sends nothing', async () => {
  for (const validTo of [undefined, null, '', 20271231, new Date('2027-12-31'),
    '2027-02-30', '2027-13-01', '2027-12-31T00:00:00Z', ' 2027-12-31', '31-12-2027']) {
    await assertSkipped({ validTo }, /validTo/);
  }
});

test('an event after validTo sends nothing', async () => {
  for (const validTo of ['2027-01-04', '2026-12-31']) {
    await assertSkipped({ validTo }, /after/);
  }
});

test('validTo is inclusive: an event on that day is still sent', async () => {
  const { run, messaging } = setup({ meta: { validTo: DAY } });
  assert.equal((await run()).status, 200);
  assert.deepEqual(topics(messaging), ['calendar_en', 'calendar_pa']);
});

test('outside the window with nothing due stays 200', async () => {
  const { run, messaging } = setup({ events: [], now: new Date('2027-01-04T18:00:00Z') });
  const { status, body } = await run();
  assert.equal(status, 200);
  assert.equal(body.success, true);
  assert.equal(messaging.sent.length, 0);
});

test('a non-string type is treated as other', async () => {
  const bad = ev(DAY, { type: { toString: 1, valueOf: 1 }, title: { en: 'B', pa: 'B' } });
  const { run, messaging } = setup({ events: [bad, ev(DAY, { type: ['sangrand'] }), ev(DAY)] });
  assert.equal((await run()).status, 200);
  assert.equal(messaging.sent[0].notification.title, 'Tomorrow: Parkash Purab');
});

// ── Send once ────────────────────────────────────────────────────────────────

test('running twice sends once', async () => {
  const { run, messaging } = setup();
  await run();
  const second = await run();
  assert.equal(messaging.sent.length, 2);
  assert.deepEqual(second.body.notifications.map((n) => n.status), ['already_sent', 'already_sent']);
});

test('two concurrent runs send once', async () => {
  const { run, messaging } = setup();
  await Promise.all([run(), run()]);
  assert.deepEqual(topics(messaging).sort(), ['calendar_en', 'calendar_pa']);
});

test('a missing dryRun or body is a dry run', async () => {
  for (const body of [undefined, null, {}, { test: true }, { date: DAY }]) {
    const { raw, messaging, db } = setup();
    const res = await raw(body);
    assert.equal(res.status, 200);
    assert.equal(res.body.dryRun, true, JSON.stringify(body));
    assert.equal(messaging.sent.length, 0);
    assert.equal(db.writes, 0);
  }
  const { raw, messaging } = setup();
  await raw({ test: true, dryRun: 'false' });
  assert.deepEqual(topics(messaging), ['calendar_test', 'calendar_test']);
});

test('an unclear send result is never retried and keeps the run red', async () => {
  for (const code of ['messaging/internal-error', 'messaging/unknown-error', 'messaging/server-unavailable',
    'messaging/some-new-code',
    'app/network-error', 'app/network-timeout', undefined]) {
    let failing = true;
    // null stands in for "no code": undefined would pick the fake's default.
    const messaging = fakeMessaging(() => failing, code ?? null);
    const { run, db } = setup({ messaging });
    const first = await run();
    assert.equal(first.status, 500, String(code));
    assert.equal(db.docs.get(`calendar_sends/${DAY}_en`).status, 'unconfirmed');
    assert.equal(db.docs.get(`calendar_sends/${DAY}_en`).error, 'boom');

    failing = false;
    const retry = await run();
    assert.equal(retry.status, 500);
    assert.equal(retry.body.success, false);
    assert.deepEqual(retry.body.notifications.map((n) => n.status), ['unconfirmed', 'unconfirmed']);
    assert.equal(messaging.sent.length, 0);
  }
});

test('an error before send is called is retryable', async () => {
  const { run, db, messaging } = setup();
  const realIncludes = Array.prototype.includes;
  // Force the final topic assertion to refuse.
  Array.prototype.includes = function (value, ...rest) {
    return this === ALLOWED_TOPICS ? false : realIncludes.call(this, value, ...rest);
  };
  try {
    assert.equal((await run()).status, 500);
  } finally {
    Array.prototype.includes = realIncludes;
  }
  assert.equal(messaging.sent.length, 0);
  assert.equal(db.docs.get(`calendar_sends/${DAY}_en`).status, 'failed');
});

test('one language failing does not block the other, and only it is retried', async () => {
  let failing = true;
  const messaging = fakeMessaging((m) => failing && m.topic === 'calendar_en');
  const { run, db } = setup({ messaging });

  const first = await run();
  assert.equal(first.status, 500);
  assert.equal(first.body.success, false);
  assert.deepEqual(topics(messaging), ['calendar_pa']);
  assert.equal(db.docs.get(`calendar_sends/${DAY}_en`).status, 'failed');

  failing = false;
  const second = await run();
  assert.equal(second.status, 200);
  assert.deepEqual(topics(messaging), ['calendar_pa', 'calendar_en']);
  assert.equal(db.docs.get(`calendar_sends/${DAY}_en`).status, 'sent');
});

test('two concurrent retries of a failed record send once', async () => {
  const { run, messaging, db } = setup();
  db.docs.set(`calendar_sends/${DAY}_en`, { status: 'failed' });
  db.docs.set(`calendar_sends/${DAY}_pa`, { status: 'failed' });
  await Promise.all([run(), run()]);
  assert.deepEqual(topics(messaging).sort(), ['calendar_en', 'calendar_pa']);
});

test("a record stuck at 'sending' is reported, logged and not resent", async () => {
  const { run, messaging, db, logger } = setup();
  db.docs.set(`calendar_sends/${DAY}_en`, { status: 'sending' });
  const { status, body } = await run();
  assert.equal(status, 500);
  assert.equal(body.success, false);
  assert.equal(body.notifications[0].status, 'stuck_sending');
  assert.deepEqual(topics(messaging), ['calendar_pa']);
  assert.ok(logger.lines.some((l) => l.level === 'warn' && l.meta.id === `${DAY}_en`));
  assert.equal((await run()).status, 500);
  assert.equal(messaging.sent.length, 1);
});

// ── Handler auth ─────────────────────────────────────────────────────────────

async function call(env, { headers = {}, query = {}, body = { dryRun: true } } = {}) {
  const messaging = fakeMessaging();
  const handler = createCalendarReminderHandler({
    db: fakeDb([ev(DAY)]), messaging, env, logger: fakeLogger(), now: () => EVENING,
  });
  const res = {
    status(code) { this.code = code; return this; },
    json(data) { this.data = data; return this; },
  };
  await handler({ headers, query, body }, res);
  return { ...res, messaging };
}

test('missing or wrong key is rejected; unset key closes the route', async () => {
  const env = { ...ON, SYNC_API_KEY: 'fake-test-key' };
  assert.equal((await call(env, { body: {} })).code, 401);
  assert.equal((await call(env, { headers: { 'x-api-key': 'wrong' }, body: {} })).code, 401);
  assert.equal((await call(env, { query: { key: 'fake-test-key' }, body: {} })).code, 401);
  assert.equal((await call(env, { headers: { 'x-api-key': 'fake-test-key' } })).code, 200);

  for (const unset of [undefined, '']) {
    const res = await call({ ...ON, SYNC_API_KEY: unset }, { headers: { 'x-api-key': '' }, body: {} });
    assert.equal(res.code, 503);
    assert.equal(res.messaging.sent.length, 0);
  }
});

// ── Workflow script, with curl and sleep stubbed ─────────────────────────────

function runWorkflow(curlBody) {
  const yml = fs.readFileSync(path.join(__dirname, '../../.github/workflows/calendar_reminder.yml'), 'utf8');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'calendar-wf-'));
  const response = path.join(dir, 'response.json');
  const script = yml.split('        run: |\n')[1].replace(/^ {10}/gm, '')
    .replaceAll('/tmp/response.json', response);
  const stub = (name, text) => fs.writeFileSync(path.join(dir, name), `#!/bin/sh\n${text}\n`, { mode: 0o755 });
  stub('curl', `echo x >> "${dir}/calls"\nOUT="${response}"\nN=$(wc -l < "${dir}/calls")\n${curlBody}`);
  stub('sleep', 'exit 0');
  const result = spawnSync('bash', ['-e', '-c', script], {
    encoding: 'utf8',
    env: { PATH: `${dir}:${process.env.PATH}`, BACKEND_URL: 'http://fake.invalid', DRY_RUN: 'true' },
  });
  const calls = fs.readFileSync(path.join(dir, 'calls'), 'utf8').trim().split('\n').length;
  fs.rmSync(dir, { recursive: true });
  return { code: result.status, calls, out: result.stdout };
}

const OK = `echo '{"success":true}' > "$OUT"; printf 200`;

test('workflow retries after a curl timeout', () => {
  const res = runWorkflow(`if [ $N -eq 1 ]; then printf 000; exit 28; fi\n${OK}`);
  assert.equal(res.code, 0, res.out);
  assert.equal(res.calls, 2);
});

test('workflow fails after three timeouts', () => {
  const res = runWorkflow('printf 000; exit 28');
  assert.equal(res.code, 1);
  assert.equal(res.calls, 3);
});

test('workflow never reads a stale response', () => {
  const res = runWorkflow(`if [ $N -eq 1 ]; then echo '{"success":true}' > "$OUT"; printf 500; exit 0; fi\nprintf 200`);
  assert.equal(res.code, 1, res.out);
  assert.equal(res.calls, 3);
});
