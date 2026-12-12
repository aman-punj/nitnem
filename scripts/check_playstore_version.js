'use strict';

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const ANDROID_PUBLISHER_BASE =
  'https://androidpublisher.googleapis.com/androidpublisher/v3';
const ANDROID_PUBLISHER_SCOPE =
  'https://www.googleapis.com/auth/androidpublisher';

function base64UrlEncode(input) {
  const buf = Buffer.isBuffer(input) ? input : Buffer.from(input, 'utf8');
  return buf
    .toString('base64')
    .replace(/=/g, '')
    .replace(/\+/g, '-')
    .replace(/\//g, '_');
}

async function getAccessToken(serviceAccount) {
  const tokenUri =
    serviceAccount.token_uri || 'https://oauth2.googleapis.com/token';
  const now = Math.floor(Date.now() / 1000);

  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claimSet = base64UrlEncode(
    JSON.stringify({
      iss: serviceAccount.client_email,
      scope: ANDROID_PUBLISHER_SCOPE,
      aud: tokenUri,
      iat: now,
      exp: now + 3600,
    })
  );

  const unsignedJwt = `${header}.${claimSet}`;
  const signer = crypto.createSign('RSA-SHA256');
  signer.update(unsignedJwt);
  signer.end();
  const signature = base64UrlEncode(signer.sign(serviceAccount.private_key));
  const assertion = `${unsignedJwt}.${signature}`;

  const body = new URLSearchParams({
    grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
    assertion,
  });

  const res = await fetch(tokenUri, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: body.toString(),
  });

  const data = await res.json().catch(() => ({}));
  if (!res.ok || !data.access_token) {
    throw new Error(
      `Failed to obtain Google OAuth access token (${res.status}): ${JSON.stringify(data)}`
    );
  }
  return data.access_token;
}

async function playApiRequest(accessToken, urlPath, options = {}) {
  const res = await fetch(`${ANDROID_PUBLISHER_BASE}${urlPath}`, {
    ...options,
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Type': 'application/json',
      ...(options.headers || {}),
    },
  });

  const text = await res.text();
  let data = {};
  if (text) {
    try {
      data = JSON.parse(text);
    } catch {
      data = { raw: text };
    }
  }

  if (!res.ok) {
    const err = new Error(
      `Google Play API error (${res.status}) on ${options.method || 'GET'} ${urlPath}: ${JSON.stringify(data)}`
    );
    err.status = res.status;
    err.data = data;
    throw err;
  }

  return data;
}

function extractVersionName(releaseName) {
  if (!releaseName || typeof releaseName !== 'string') {
    return null;
  }
  const trimmed = releaseName.trim();
  if (/^\d+(?:\.\d+)*$/.test(trimmed)) {
    return trimmed;
  }
  // Google Play default release names sometimes look like "6 (1.0.0)"
  const parenMatch = trimmed.match(/^\d+\s*\(([^)]+)\)$/);
  if (parenMatch && /^\d+(?:\.\d+)*$/.test(parenMatch[1].trim())) {
    return parenMatch[1].trim();
  }
  return null;
}

function compareVersionNames(a, b) {
  const partsA = a.split('.').map((n) => parseInt(n, 10));
  const partsB = b.split('.').map((n) => parseInt(n, 10));
  const len = Math.max(partsA.length, partsB.length);
  for (let i = 0; i < len; i += 1) {
    const numA = Number.isFinite(partsA[i]) ? partsA[i] : 0;
    const numB = Number.isFinite(partsB[i]) ? partsB[i] : 0;
    if (numA !== numB) {
      return numA > numB ? 1 : -1;
    }
  }
  return 0;
}

/**
 * Increments the last numeric segment of a versionName while preserving
 * leading zero-padding (e.g. "1.1.05" -> "1.1.06", "1.0.0" -> "1.0.1").
 */
function incrementVersionName(versionName) {
  const dotMatch = versionName.match(/^(.*\.)?(\d+)$/);
  if (dotMatch) {
    const prefix = dotMatch[1] || '';
    const digits = dotMatch[2];
    const next = String(parseInt(digits, 10) + 1).padStart(digits.length, '0');
    return `${prefix}${next}`;
  }

  const genericMatch = versionName.match(/^(.*?)(\d+)([^.\d]*)$/);
  if (genericMatch) {
    const [, prefix, digits, suffix] = genericMatch;
    const next = String(parseInt(digits, 10) + 1).padStart(digits.length, '0');
    return `${prefix}${next}${suffix}`;
  }

  throw new Error(`Cannot auto-increment non-numeric versionName: "${versionName}"`);
}

function parsePubspecVersion(pubspecContent) {
  const match = pubspecContent.match(/^version:\s*([^\s#]+)(.*)$/m);
  if (!match) {
    throw new Error('Could not find a "version:" field in pubspec.yaml');
  }

  const rawVersion = match[1].trim();
  const [versionName, codeStr] = rawVersion.split('+');
  if (!versionName) {
    throw new Error(`Invalid version string in pubspec.yaml: "${rawVersion}"`);
  }

  const versionCode = codeStr !== undefined ? parseInt(codeStr, 10) : 1;
  if (!Number.isInteger(versionCode) || versionCode < 1) {
    throw new Error(
      `Invalid build number (+versionCode) in pubspec.yaml: "${rawVersion}"`
    );
  }

  return {
    rawVersion,
    versionName,
    versionCode,
    trailing: match[2] || '',
  };
}

function updatePubspecVersion(pubspecContent, newFullVersion) {
  return pubspecContent.replace(
    /^(version:\s*)([^\s#]+)(.*)$/m,
    `$1${newFullVersion}$3`
  );
}

function resolveTargetVersion({
  localVersionName,
  localVersionCode,
  maxPlayVersionCode,
  latestPlayReleaseName,
  autoBump,
}) {
  if (localVersionCode > maxPlayVersionCode) {
    return {
      bumped: false,
      versionName: localVersionName,
      versionCode: localVersionCode,
      fullVersion: `${localVersionName}+${localVersionCode}`,
    };
  }

  if (!autoBump) {
    throw new Error(
      `Version code ${localVersionCode} in pubspec.yaml is not higher than ` +
        `Google Play's highest version code (${maxPlayVersionCode}). ` +
        `Bump pubspec.yaml or enable auto_bump_version.`
    );
  }

  const nextVersionCode = maxPlayVersionCode + 1;
  let nextVersionName;

  if (
    latestPlayReleaseName &&
    compareVersionNames(localVersionName, latestPlayReleaseName) > 0
  ) {
    // User already bumped versionName locally, only forgot +versionCode
    nextVersionName = localVersionName;
  } else if (
    latestPlayReleaseName &&
    compareVersionNames(latestPlayReleaseName, localVersionName) > 0
  ) {
    nextVersionName = incrementVersionName(latestPlayReleaseName);
  } else {
    nextVersionName = incrementVersionName(localVersionName);
  }

  return {
    bumped: true,
    versionName: nextVersionName,
    versionCode: nextVersionCode,
    fullVersion: `${nextVersionName}+${nextVersionCode}`,
  };
}

async function fetchPlayStoreVersionInfo(accessToken, packageName) {
  const pkg = encodeURIComponent(packageName);
  let edit;
  try {
    edit = await playApiRequest(accessToken, `/applications/${pkg}/edits`, {
      method: 'POST',
      body: JSON.stringify({}),
    });
  } catch (err) {
    if (err.status === 404) {
      throw new Error(
        `App "${packageName}" was not found in Google Play Console. ` +
          `For a brand-new app, create the app in Play Console and upload the very first .aab manually once before using the API.`
      );
    }
    throw err;
  }

  const editId = edit.id;
  try {
    const [bundlesRes, tracksRes] = await Promise.all([
      playApiRequest(accessToken, `/applications/${pkg}/edits/${editId}/bundles`),
      playApiRequest(accessToken, `/applications/${pkg}/edits/${editId}/tracks`),
    ]);

    let maxPlayVersionCode = 0;
    const versionCodeToName = new Map();

    for (const bundle of bundlesRes.bundles || []) {
      const code = Number(bundle.versionCode);
      if (Number.isFinite(code) && code > maxPlayVersionCode) {
        maxPlayVersionCode = code;
      }
    }

    for (const track of tracksRes.tracks || []) {
      for (const release of track.releases || []) {
        const parsedName = extractVersionName(release.name);
        for (const vc of release.versionCodes || []) {
          const code = Number(vc);
          if (!Number.isFinite(code)) continue;
          if (code > maxPlayVersionCode) {
            maxPlayVersionCode = code;
          }
          if (parsedName && !versionCodeToName.has(code)) {
            versionCodeToName.set(code, parsedName);
          }
        }
      }
    }

    const latestPlayReleaseName =
      versionCodeToName.get(maxPlayVersionCode) || null;

    return { maxPlayVersionCode, latestPlayReleaseName };
  } finally {
    await playApiRequest(
      accessToken,
      `/applications/${pkg}/edits/${editId}`,
      { method: 'DELETE' }
    ).catch(() => {});
  }
}

function writeGithubOutputs(outputs) {
  const outputFile = process.env.GITHUB_OUTPUT;
  if (!outputFile) return;

  const lines = Object.entries(outputs).map(([k, v]) => `${k}=${v}`);
  fs.appendFileSync(outputFile, `${lines.join('\n')}\n`, 'utf8');
}

async function main() {
  const keyPath = process.env.GOOGLE_PLAY_KEY_PATH;
  const packageName = process.env.PACKAGE_NAME;
  const pubspecPath =
    process.env.PUBSPEC_PATH ||
    path.resolve(__dirname, '../mobile_app/pubspec.yaml');
  const autoBump = String(process.env.AUTO_BUMP || 'false').toLowerCase() === 'true';

  if (!keyPath || !fs.existsSync(keyPath)) {
    throw new Error(`Google Play service account key not found at: ${keyPath}`);
  }
  if (!packageName) {
    throw new Error('PACKAGE_NAME environment variable is required');
  }
  if (!fs.existsSync(pubspecPath)) {
    throw new Error(`pubspec.yaml not found at: ${pubspecPath}`);
  }

  const serviceAccount = JSON.parse(fs.readFileSync(keyPath, 'utf8'));
  const pubspecContent = fs.readFileSync(pubspecPath, 'utf8');
  const local = parsePubspecVersion(pubspecContent);

  console.log(`Local pubspec.yaml version: ${local.rawVersion}`);
  console.log(`Querying Google Play Console for ${packageName}...`);

  const accessToken = await getAccessToken(serviceAccount);
  const { maxPlayVersionCode, latestPlayReleaseName } =
    await fetchPlayStoreVersionInfo(accessToken, packageName);

  console.log(
    `Google Play highest versionCode: ${maxPlayVersionCode}` +
      (latestPlayReleaseName ? ` (release name: ${latestPlayReleaseName})` : '')
  );

  const resolved = resolveTargetVersion({
    localVersionName: local.versionName,
    localVersionCode: local.versionCode,
    maxPlayVersionCode,
    latestPlayReleaseName,
    autoBump,
  });

  if (resolved.bumped) {
    const updatedPubspec = updatePubspecVersion(
      pubspecContent,
      resolved.fullVersion
    );
    fs.writeFileSync(pubspecPath, updatedPubspec, 'utf8');
    console.log(
      `Auto-bumped version: ${local.rawVersion} -> ${resolved.fullVersion}`
    );
  } else {
    console.log(
      `Version check passed (${local.versionCode} > ${maxPlayVersionCode}). Using ${resolved.fullVersion}.`
    );
  }

  writeGithubOutputs({
    version_name: resolved.versionName,
    version_code: String(resolved.versionCode),
    full_version: resolved.fullVersion,
    bumped: String(resolved.bumped),
    play_max_version_code: String(maxPlayVersionCode),
  });
}

if (require.main === module) {
  main().catch((err) => {
    console.error(`::error::${err.message}`);
    process.exit(1);
  });
}

module.exports = {
  extractVersionName,
  compareVersionNames,
  incrementVersionName,
  parsePubspecVersion,
  updatePubspecVersion,
  resolveTargetVersion,
};
