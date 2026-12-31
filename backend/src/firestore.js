'use strict';

const admin = require('firebase-admin');
const logger = require('./logger');

const hukamnamaDoc = (id) => admin.firestore().collection('hukamnama').doc(id);

/** The saved Gurmukhi text of one day, or null when that day was never saved. */
async function readSavedText(dateKey) {
  const doc = await hukamnamaDoc(dateKey).get();
  return doc.exists ? (doc.data()?.gurmukhi ?? null) : null;
}

/**
 * Writes hukamnama data to:
 *   hukamnama/today          — stable reference the mobile app reads
 *   hukamnama/{YYYY-MM-DD}   — historical archive
 *
 * In the same transaction it claims the day's notification by setting `fcmSent`,
 * so when runs overlap only one of them gets `shouldNotify: true`.
 * If sending then fails, call releaseNotification so a later run can try again.
 */
async function storeHukamnama(data) {
  const payload = {
    date: data.date,
    gurmukhi: data.gurmukhi,
    translationEnglish: data.translationEnglish,
    translationPunjabi: data.translationPunjabi,
    source: data.source,
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };

  const result = await admin.firestore().runTransaction(async (tx) => {
    const saved = (await tx.get(hukamnamaDoc('today'))).data();

    // A slow run that started before midnight must not undo the new day's save.
    if (saved?.date > data.date) return { status: 'superseded', shouldNotify: false };

    const sameDay = saved?.date === data.date;
    // `fcmSent` only counts for the day it was saved with.
    const shouldNotify = !(sameDay && saved.fcmSent === true);

    let status = 'saved';
    if (sameDay) status = saved.gurmukhi === data.gurmukhi ? 'unchanged' : 'corrected';

    const claim = shouldNotify
      ? { fcmSent: true, fcmSentAt: admin.firestore.FieldValue.serverTimestamp() }
      : {};
    tx.set(hukamnamaDoc('today'), { ...payload, ...claim }, { merge: true });
    tx.set(hukamnamaDoc(data.date), payload);

    return { status, shouldNotify };
  });

  logger.info('Stored Hukamnama', { date: data.date, ...result });
  return result;
}

/** Gives back one day's notification claim after a failed send. */
async function releaseNotification(dateKey) {
  await admin.firestore().runTransaction(async (tx) => {
    const saved = (await tx.get(hukamnamaDoc('today'))).data();
    // A newer day may have been saved and notified while the send was failing.
    if (saved?.date !== dateKey) return;

    tx.update(hukamnamaDoc('today'), {
      fcmSent: false,
      fcmSentAt: admin.firestore.FieldValue.delete(),
    });
  });
}

module.exports = { readSavedText, storeHukamnama, releaseNotification };
