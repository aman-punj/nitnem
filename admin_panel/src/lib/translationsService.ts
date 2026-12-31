import {
  doc,
  getDocFromServer,
  runTransaction,
  serverTimestamp,
  type DocumentSnapshot,
} from 'firebase/firestore'

import bundledJson from '../../../mobile_app/assets/translations/app_strings.json'
import { uploadTranscriptJsonToCloudinary } from './cloudinary'
import { auth, db } from './firebase'
import {
  TRANSLATIONS_SCHEMA,
  findInvalidKeys,
  nextVersion,
  overlayStrings,
  parseTranslationFile,
  type TranslationFile,
  type TranslationStrings,
} from './translations'

const REMOTE_CONFIG_DOCUMENT = doc(db, 'app_config', 'mobile')

export const BUNDLED_TRANSLATIONS = parseTranslationFile(bundledJson)

export type LoadedTranslations = {
  /** Published version when this was loaded, or 0 if nothing is published. */
  remoteVersion: number
  strings: TranslationStrings
  updatedAt?: unknown
  updatedBy?: string
}

type RemoteTranslations = {
  url: string
  version: number
  updatedAt?: unknown
  updatedBy?: string
}

function readRemote(snapshot: DocumentSnapshot): RemoteTranslations | null {
  const value = snapshot.data()?.translations as Partial<RemoteTranslations> | null | undefined
  if (value == null) return null
  if (typeof value.url !== 'string' || !value.url || !Number.isInteger(value.version)) {
    throw new Error('The translations field in app_config/mobile is not valid.')
  }
  return value as RemoteTranslations
}

function assertUnchanged(remote: RemoteTranslations | null, loadedVersion: number): void {
  const version = remote?.version ?? 0
  if (version !== loadedVersion) {
    throw new Error(
      `Someone else published version ${version} after you loaded this page. ` +
        'Nothing was published. Copy your edits, click Refresh, then make them again.',
    )
  }
}

async function downloadText(url: string): Promise<string> {
  const response = await fetch(url)
  if (!response.ok) throw new Error(`Download failed with status ${response.status}.`)
  return response.text()
}

async function fetchPublishedFile(remote: RemoteTranslations): Promise<TranslationFile> {
  try {
    const file = parseTranslationFile(JSON.parse(await downloadText(remote.url)))
    if (file.version !== remote.version) {
      throw new Error(`Expected version ${remote.version}, got ${file.version}.`)
    }
    return file
  } catch (error) {
    const reason = error instanceof Error ? error.message : 'Unknown error.'
    throw new Error(
      `Could not load the published app text, so publishing is blocked to protect it. ${reason}`,
    )
  }
}

export async function fetchTranslations(): Promise<LoadedTranslations> {
  const remote = readRemote(await getDocFromServer(REMOTE_CONFIG_DOCUMENT))
  const published = remote ? await fetchPublishedFile(remote) : null
  return {
    remoteVersion: remote?.version ?? 0,
    strings: overlayStrings(BUNDLED_TRANSLATIONS.strings, published?.strings ?? null),
    updatedAt: remote?.updatedAt,
    updatedBy: remote?.updatedBy,
  }
}

/** Changes the live app's text. [loadedVersion] guards against overwriting someone else. */
export async function publishTranslations(
  strings: TranslationStrings,
  loadedVersion: number,
): Promise<LoadedTranslations> {
  if (findInvalidKeys(strings, BUNDLED_TRANSLATIONS.strings).length > 0) {
    throw new Error('Some strings are not valid. Fix them before publishing.')
  }
  assertUnchanged(readRemote(await getDocFromServer(REMOTE_CONFIG_DOCUMENT)), loadedVersion)

  const version = nextVersion(loadedVersion, BUNDLED_TRANSLATIONS.version)
  const file: TranslationFile = { schema: TRANSLATIONS_SCHEMA, version, strings }
  const text = JSON.stringify(file)
  const { secureUrl } = await uploadTranscriptJsonToCloudinary(
    text,
    `app_strings_v${version}.json`,
    () => {},
  )
  // Cloudinary can return an older file with the same name instead of this one.
  if ((await downloadText(secureUrl)) !== text) {
    throw new Error('The uploaded file does not match your text. Nothing was published.')
  }

  const updatedBy = auth.currentUser?.email ?? 'unknown'
  await runTransaction(db, async (transaction) => {
    assertUnchanged(readRemote(await transaction.get(REMOTE_CONFIG_DOCUMENT)), loadedVersion)
    transaction.set(
      REMOTE_CONFIG_DOCUMENT,
      { translations: { url: secureUrl, version, updatedAt: serverTimestamp(), updatedBy } },
      { merge: true },
    )
  })
  return { remoteVersion: version, strings, updatedAt: new Date(), updatedBy }
}
