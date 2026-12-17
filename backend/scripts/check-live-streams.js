#!/usr/bin/env node
'use strict';

/**
 * Local CLI wrapper for probing live streams in Firestore without starting the HTTP server.
 *
 * Usage:
 *   FIREBASE_SERVICE_ACCOUNT='<json>' node scripts/check-live-streams.js
 *
 * Optional env vars:
 *   DRY_RUN=true
 *   TARGET_CONTENT_ID=<id>
 */

const fs = require('node:fs');
const admin = require('firebase-admin');
const { checkLiveStreams } = require('../src/liveStreamChecker');

function initFirebase() {
  let serviceAccountJson = process.env.FIREBASE_SERVICE_ACCOUNT;
  if (!serviceAccountJson && process.env.GOOGLE_APPLICATION_CREDENTIALS) {
    serviceAccountJson = fs.readFileSync(process.env.GOOGLE_APPLICATION_CREDENTIALS, 'utf8');
  }
  if (!serviceAccountJson) {
    throw new Error('FIREBASE_SERVICE_ACCOUNT (or GOOGLE_APPLICATION_CREDENTIALS) must be set.');
  }

  const serviceAccount = JSON.parse(serviceAccountJson);
  admin.initializeApp({ credential: admin.credential.cert(serviceAccount) });
}

async function main() {
  initFirebase();
  const dryRun = String(process.env.DRY_RUN ?? 'false').toLowerCase() === 'true';
  const targetContentId = (process.env.TARGET_CONTENT_ID ?? '').trim();

  const summary = await checkLiveStreams({ dryRun, targetContentId });
  console.log(JSON.stringify(summary, null, 2));
}

main().catch((err) => {
  console.error('Live stream health check failed:', err);
  process.exit(1);
});
