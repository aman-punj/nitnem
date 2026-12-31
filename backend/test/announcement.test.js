'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { install, reset, state, SERVER_TIME } = require('../testSupport/fakes');

install();
const { sendAnnouncement } = require('../src/announcementHandler');

// ── Helpers ──────────────────────────────────────────────────────────────────

async function post(body, user = { email: 'admin@example.test' }) {
  const res = {
    code: 200,
    body: undefined,
    status(code) { this.code = code; return this; },
    json(payload) { this.body = payload; return this; },
  };
  await sendAnnouncement({ body, user }, res);
  return res;
}

const records = () => [...state.docs]
  .filter(([key]) => key.startsWith('announcements/'))
  .map(([, data]) => data);

const INPUT = { title: '  Gurpurab  ', body: '\n Parkash Purab today \t' };

test.beforeEach(reset);

// ── Topic ────────────────────────────────────────────────────────────────────

test('no topic in the request: one send to "announcement"', async () => {
  const res = await post(INPUT);

  assert.equal(res.code, 200);
  assert.deepEqual(res.body, { success: true, fcmMessageId: 'message-1' });
  assert.equal(state.sent.length, 1);
  const [message] = state.sent;
  assert.equal(message.topic, 'announcement');
  assert.deepEqual(message.notification, { title: 'Gurpurab', body: 'Parkash Purab today' });
  assert.equal(message.android.notification.channelId, 'nitnem_daily');
});

for (const topic of ['kumnama', 'some_other_topic']) {
  test(`requested topic "${topic}" is ignored`, async () => {
    const res = await post({ ...INPUT, topic });

    assert.equal(res.code, 200);
    assert.deepEqual(state.sent.map((m) => m.topic), ['announcement']);
    assert.deepEqual(records().map((r) => r.topic), ['announcement']);
  });
}

test('handler topic matches the topic the app subscribes to', async () => {
  const dart = fs.readFileSync(path.join(
    __dirname, '../../mobile_app/lib/controllers/notification_settings_controller.dart',
  ), 'utf8');
  const match = dart.match(/_fcmTopicAnnouncement\s*=\s*['"]([^'"]+)['"]/);
  assert.ok(match, '_fcmTopicAnnouncement not found in the app');

  await post(INPUT);

  assert.equal(state.sent[0].topic, match[1]);
});

// ── History record ───────────────────────────────────────────────────────────

test('the record is saved as pending, then marked sent with the message id', async () => {
  let atSend;
  state.onSend = () => { atSend = records().map((r) => ({ ...r })); };

  await post(INPUT);

  const pending = {
    title: 'Gurpurab',
    body: 'Parkash Purab today',
    topic: 'announcement',
    status: 'pending',
    createdAt: SERVER_TIME,
    createdBy: 'admin@example.test',
  };
  assert.deepEqual(atSend, [pending]);
  assert.deepEqual(records(), [
    { ...pending, status: 'sent', fcmMessageId: 'message-1', sentAt: SERVER_TIME },
  ]);
});

// ── Errors ───────────────────────────────────────────────────────────────────

const INVALID = {
  'no request body': undefined,
  'missing title': { body: 'b' },
  'missing body': { title: 't' },
  'blank title': { title: '   ', body: 'b' },
  'blank body': { title: 't', body: ' \n ' },
  'empty title': { title: '', body: 'b' },
  'empty body': { title: 't', body: '' },
};

for (const [name, input] of Object.entries(INVALID)) {
  test(`${name}: 400, nothing sent or saved`, async () => {
    const res = await post(input);

    assert.equal(res.code, 400);
    assert.ok(res.body.error);
    assert.equal(state.sent.length, 0);
    assert.equal(state.writes.length, 0);
  });
}

test('FCM failure: 500 and the record is marked failed', async () => {
  state.sendErrors.push(new Error('fcm down'));

  const res = await post(INPUT);

  assert.equal(res.code, 500);
  assert.deepEqual(res.body, { success: false, error: 'fcm down' });
  assert.equal(state.sent.length, 0);
  assert.equal(records().length, 1);
  assert.equal(records()[0].status, 'failed');
  assert.equal(records()[0].error, 'fcm down');
  assert.equal(records()[0].fcmMessageId, undefined);
});
