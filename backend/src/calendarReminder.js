'use strict';

// Day-before reminders for calendar events.
//
// Everything with a side effect (db, messaging, clock, env, logger) is injected,
// so this module loads without firebase-admin or any credentials.

const crypto = require('crypto');

// The only topics this module may ever publish to.
const TEST_TOPIC = 'calendar_test';
const LIVE_TOPICS = Object.freeze({ en: 'calendar_en', pa: 'calendar_pa' });
const ALLOWED_TOPICS = Object.freeze([TEST_TOPIC, LIVE_TOPICS.en, LIVE_TOPICS.pa]);

const LANGS = Object.freeze(['en', 'pa']);
const ENABLE_FLAG = 'CALENDAR_NOTIFICATIONS_ENABLED';
const SENDS_COLLECTION = 'calendar_sends';
const CALENDAR_SCHEMA = 1;

const IST_OFFSET_MS = (5 * 60 + 30) * 60 * 1000;
const WINDOW_START_HOUR = 17; // inclusive, IST
const WINDOW_END_HOUR = 23; // exclusive, IST

const TYPE_ORDER = Object.freeze({ gurpurab: 0, shaheedi: 1, sangrand: 2 });
const OTHER_TYPE_ORDER = 3;

const MONTHS = Object.freeze({
  en: ['January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'],
  pa: ['ਜਨਵਰੀ', 'ਫ਼ਰਵਰੀ', 'ਮਾਰਚ', 'ਅਪ੍ਰੈਲ', 'ਮਈ', 'ਜੂਨ',
    'ਜੁਲਾਈ', 'ਅਗਸਤ', 'ਸਤੰਬਰ', 'ਅਕਤੂਬਰ', 'ਨਵੰਬਰ', 'ਦਸੰਬਰ'],
});
const TITLE_PREFIX = Object.freeze({ en: 'Tomorrow: ', pa: 'ਭਲਕੇ: ' });

function topicFor({ test, lang }) {
  if (!LANGS.includes(lang)) throw new Error(`Unsupported language: ${lang}`);
  return test === true ? TEST_TOPIC : LIVE_TOPICS[lang];
}

function assertAllowedTopic(topic, test) {
  if (!ALLOWED_TOPICS.includes(topic) || (test && topic !== TEST_TOPIC)) {
    throw new Error(`Refusing to publish to topic: ${topic}`);
  }
}

const isTrue = (value) => value === true || value === 'true';
const isFalse = (value) => value === false || value === 'false';

// The IST wall clock, read through the UTC getters of a shifted Date.
function toIst(now) {
  return new Date(now.getTime() + IST_OFFSET_MS);
}

function istTomorrow(now) {
  const ist = toIst(now);
  ist.setUTCDate(ist.getUTCDate() + 1);
  return ist.toISOString().slice(0, 10);
}

function isWithinSendWindow(now) {
  const hour = toIst(now).getUTCHours();
  return hour >= WINDOW_START_HOUR && hour < WINDOW_END_HOUR;
}

function isValidDate(value) {
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
}

function dateInWords(date, lang) {
  const [year, month, day] = date.split('-').map(Number);
  return `${day} ${MONTHS[lang][month - 1]} ${year}`;
}

// Returns null when no event on that date has a usable title in this language.
function buildNotification(events, date, lang, test) {
  const titles = events
    .filter((e) => e && e.notify === true && e.date === date)
    .map((e) => ({
      title: typeof e.title?.[lang] === 'string' ? e.title[lang].trim() : '',
      order: typeof e.type === 'string' && Object.hasOwn(TYPE_ORDER, e.type) ? TYPE_ORDER[e.type] : OTHER_TYPE_ORDER,
    }))
    .filter((e) => e.title)
    .sort((a, b) => a.order - b.order)
    .map((e) => e.title);

  if (titles.length === 0) return null;

  return {
    lang,
    topic: topicFor({ test, lang }),
    title: `${test ? '[TEST] ' : ''}${TITLE_PREFIX[lang]}${titles[0]}`,
    body: `${titles.join(' • ')} — ${dateInWords(date, lang)}`,
    date,
  };
}

function toMessage({ topic, title, body, date, lang }) {
  // The SDK retries dropped connections itself; a shared id makes a repeat
  // replace the first on the phone. APNs allows at most 64 bytes.
  const collapseId = `calendar_${date}_${lang}`;
  return {
    topic,
    notification: { title, body },
    data: { type: 'calendar', date },
    android: {
      priority: 'high',
      notification: {
        channelId: 'nitnem_daily',
        sound: 'default',
        tag: collapseId,
      },
    },
    apns: {
      headers: { 'apns-collapse-id': collapseId },
      payload: {
        aps: {
          sound: 'default',
          'content-available': 1,
        },
      },
    },
  };
}

const isAlreadyExists = (err) => err?.code === 6 || err?.code === 'already-exists';

// Codes that mean FCM refused the message, so nothing can have been delivered.
// Any code not listed here is treated as unclear and never resent.
const DEFINITE_REJECTIONS = Object.freeze([
  'messaging/invalid-argument',
  'messaging/invalid-recipient',
  'messaging/invalid-payload',
  'messaging/invalid-data-payload-key',
  'messaging/invalid-options',
  'messaging/payload-size-limit-exceeded',
  'messaging/authentication-error',
  'messaging/mismatched-credential',
  'messaging/third-party-auth-error',
  'messaging/message-rate-exceeded',
  'messaging/topics-message-rate-exceeded',
]);

// Outcomes that make the run fail, so that someone looks.
const PROBLEM_STATUSES = Object.freeze(['failed', 'unconfirmed', 'stuck_sending']);

// Takes ownership of a send record. Only one run can ever win.
async function claim(db, ref, record) {
  try {
    await ref.create(record);
    return { claimed: true };
  } catch (err) {
    if (!isAlreadyExists(err)) throw err;
  }
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const status = snap.data()?.status;
    if (status !== 'failed') return { claimed: false, status };
    tx.update(ref, record);
    return { claimed: true };
  });
}

async function sendOnce(notification, { db, messaging, now, logger, test }) {
  const { lang, date, topic } = notification;
  const baseId = `${date}_${lang}`;
  const id = test ? `test_${baseId}_${now.getTime()}` : baseId;

  try {
    const ref = db.collection(SENDS_COLLECTION).doc(id);
    const claimResult = await claim(db, ref, {
      status: 'sending', date, lang, topic, test, updatedAt: now.toISOString(),
    });

    if (!claimResult.claimed) {
      if (claimResult.status === 'sent') {
        return { ...notification, status: 'already_sent' };
      }
      logger.warn('Calendar reminder not resent: record is not in a retryable state', {
        id, recordStatus: claimResult.status,
      });
      return {
        ...notification,
        status: claimResult.status === 'sending' ? 'stuck_sending'
          : claimResult.status === 'unconfirmed' ? 'unconfirmed' : 'skipped',
        note: `${SENDS_COLLECTION}/${id} is '${claimResult.status}'; not resent`,
      };
    }

    let messageId;
    let attempted = false;
    try {
      const message = toMessage(notification);
      assertAllowedTopic(message.topic, test);
      attempted = true;
      messageId = await messaging.send(message);
    } catch (err) {
      // Once send was called, only a definite refusal is safe to retry.
      const status = !attempted || DEFINITE_REJECTIONS.includes(err.code) ? 'failed' : 'unconfirmed';
      await ref
        .update({ status, error: err.message, updatedAt: now.toISOString() })
        .catch((e) => logger.error('Could not record the calendar send error', { id, error: e.message }));
      logger.error('Calendar reminder send error', { id, topic, status, error: err.message });
      return { ...notification, status, error: err.message };
    }

    // The push has gone out. A failed write here leaves 'sending', which is never resent.
    await ref
      .update({ status: 'sent', messageId, updatedAt: now.toISOString() })
      .catch((e) => logger.error('Sent, but could not record it', { id, messageId, error: e.message }));

    logger.info('Calendar reminder sent', { id, topic, messageId });
    return { ...notification, status: 'sent', messageId };
  } catch (err) {
    logger.error('Calendar reminder failed', { id, topic, error: err.message });
    return { ...notification, status: 'failed', error: err.message };
  }
}

const reply = (status, body) => ({ status, body });
const badRequest = (error) => reply(400, { success: false, error });

// Only `test`, `dryRun` and `date` are read from the request.
async function runCalendarReminder({ db, messaging, now, env, logger, body = {} }) {
  const input = body ?? {};
  // A mistyped `test` must not fall through to a live send.
  if (input.test !== undefined && !isTrue(input.test) && !isFalse(input.test)) {
    return badRequest('test must be true or false');
  }
  const test = isTrue(input.test);
  // Sending needs an explicit false; missing or unrecognised is a dry run.
  const requestedDryRun = !isFalse(input.dryRun);

  if (input.date !== undefined) {
    if (!test && !requestedDryRun) return badRequest('date needs test:true or dryRun:true');
    if (!isValidDate(input.date)) return badRequest('date must be a real YYYY-MM-DD date');
  }

  const disabled = !test && env[ENABLE_FLAG] !== 'true';
  const dryRun = requestedDryRun || disabled;
  const date = input.date ?? istTomorrow(now);

  const result = { success: true, dryRun, test, date, notifications: [] };
  if (disabled && !requestedDryRun) {
    result.note = `${ENABLE_FLAG} is not 'true', so this was a dry run and nothing was sent`;
  }

  const snap = await db.collection('app_config').doc('calendar').get();
  if (!snap.exists) {
    return reply(200, { ...result, reason: 'No calendar document' });
  }
  const { schema, validTo, events } = snap.data() ?? {};
  if (!Array.isArray(events)) {
    logger.warn('Calendar document has no events array');
    return reply(200, { ...result, reason: 'Calendar has no events list' });
  }
  if (schema !== CALENDAR_SCHEMA) {
    logger.warn('Calendar document has an unsupported schema', { schema });
    return reply(200, { ...result, reason: `Calendar schema is not the number ${CALENDAR_SCHEMA}` });
  }
  if (!isValidDate(validTo)) {
    logger.warn('Calendar document has no valid validTo date', { validTo });
    return reply(200, { ...result, reason: 'Calendar validTo is missing or not a real YYYY-MM-DD date' });
  }
  // validTo is the last valid day. Both are YYYY-MM-DD, so strings compare as days.
  if (date > validTo) {
    logger.warn('Calendar has expired for this date', { date, validTo });
    return reply(200, { ...result, reason: `${date} is after the calendar's validTo ${validTo}` });
  }

  const notifications = LANGS
    .map((lang) => buildNotification(events, date, lang, test))
    .filter(Boolean);
  if (notifications.length === 0) {
    return reply(200, { ...result, reason: `No events to notify for ${date}` });
  }

  if (dryRun) {
    return reply(200, { ...result, notifications });
  }

  // Something is due but cannot go out now: fail, so the missed send is noticed.
  if (!test && !isWithinSendWindow(now)) {
    const reason = 'Outside the 17:00-23:00 IST send window';
    logger.error('Calendar reminder not sent: outside send window', { date });
    return reply(500, { ...result, success: false, skipped: true, reason });
  }

  for (const notification of notifications) {
    result.notifications.push(
      await sendOnce(notification, { db, messaging, now, logger, test })
    );
  }

  result.success = !result.notifications.some((n) => PROBLEM_STATUSES.includes(n.status));
  return reply(result.success ? 200 : 500, result);
}

const digest = (value) => crypto.createHash('sha256').update(value).digest();

function createCalendarReminderHandler({ db, messaging, env, logger, now = () => new Date() }) {
  return async function calendarReminderHandler(req, res) {
    // This route stays closed when no key is configured.
    const expected = env.SYNC_API_KEY;
    if (!expected) {
      logger.error('SYNC_API_KEY is not set; calendar reminder is disabled');
      return res.status(503).json({ success: false, error: 'Not configured' });
    }
    const provided = req.headers['x-api-key'];
    if (typeof provided !== 'string' || !crypto.timingSafeEqual(digest(provided), digest(expected))) {
      logger.warn('Unauthorized calendar reminder attempt', { ip: req.ip });
      return res.status(401).json({ success: false, error: 'Unauthorized' });
    }

    try {
      const { status, body } = await runCalendarReminder({
        db, messaging, env, logger, now: now(), body: req.body,
      });
      return res.status(status).json(body);
    } catch (err) {
      logger.error('Calendar reminder run failed', { error: err.message });
      return res.status(500).json({ success: false, error: 'Calendar reminder failed' });
    }
  };
}

module.exports = {
  ALLOWED_TOPICS,
  topicFor,
  runCalendarReminder,
  createCalendarReminderHandler,
};
