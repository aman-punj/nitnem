// Pure logic for the app's own text. No Firebase imports, so it can be checked
// on its own. The file format is read by the app in localization_service.dart.

export const TRANSLATIONS_SCHEMA = 1

export type TranslationEntry = { en: string; pa: string }
export type TranslationStrings = Record<string, TranslationEntry>
export type TranslationFile = {
  schema: number
  version: number
  strings: TranslationStrings
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export function isBlank(text: string): boolean {
  return text.trim() === ''
}

/** Throws unless [data] is a file the app would accept. */
export function parseTranslationFile(data: unknown): TranslationFile {
  if (
    !isRecord(data) ||
    data.schema !== TRANSLATIONS_SCHEMA ||
    !Number.isInteger(data.version) ||
    !isRecord(data.strings)
  ) {
    throw new Error('Not a supported app text file.')
  }
  const strings: TranslationStrings = {}
  for (const [key, value] of Object.entries(data.strings)) {
    if (!isRecord(value)) continue
    strings[key] = {
      en: typeof value.en === 'string' ? value.en : '',
      pa: typeof value.pa === 'string' ? value.pa : '',
    }
  }
  if (Object.keys(strings).length === 0) throw new Error('The app text file has no strings.')
  return { schema: TRANSLATIONS_SCHEMA, version: data.version as number, strings }
}

/**
 * Published text on top of the bundled text. Keys the app no longer has are
 * dropped. Blank published text falls back to the bundled text, as in the app.
 */
export function overlayStrings(
  bundled: TranslationStrings,
  published: TranslationStrings | null,
): TranslationStrings {
  const merged: TranslationStrings = {}
  for (const [key, base] of Object.entries(bundled)) {
    const live = published?.[key]
    merged[key] = {
      en: live && !isBlank(live.en) ? live.en : base.en,
      pa: live && !isBlank(live.pa) ? live.pa : base.pa,
    }
  }
  return merged
}

export function isSameEntry(a: TranslationEntry, b: TranslationEntry): boolean {
  return a.en === b.en && a.pa === b.pa
}

export function countChanged(base: TranslationStrings, draft: TranslationStrings): number {
  return Object.keys(draft).filter((key) => !isSameEntry(base[key], draft[key])).length
}

export function countMissingPunjabi(strings: TranslationStrings): number {
  return Object.values(strings).filter((entry) => isBlank(entry.pa)).length
}

function placeholders(text: string): string[] {
  return [...new Set(Array.from(text.matchAll(/\{(\w+)\}/g), (match) => match[1]))].sort()
}

export function validateEntry(entry: TranslationEntry, bundledEnglish: string): string[] {
  const expected = placeholders(bundledEnglish)
  const hasExpected = (text: string) => placeholders(text).join() === expected.join()
  const rule = expected.length
    ? `must contain exactly these placeholders: ${expected.map((name) => `{${name}}`).join(', ')}`
    : 'must not contain a {placeholder}'

  const errors: string[] = []
  if (isBlank(entry.en)) errors.push('English cannot be blank.')
  else if (!hasExpected(entry.en)) errors.push(`English ${rule}.`)
  if (!isBlank(entry.pa) && !hasExpected(entry.pa)) errors.push(`Punjabi ${rule}.`)
  return errors
}

export function findInvalidKeys(
  strings: TranslationStrings,
  bundled: TranslationStrings,
): string[] {
  return Object.keys(strings).filter(
    (key) => validateEntry(strings[key], bundled[key].en).length > 0,
  )
}

/** Higher than both, because the app ignores anything it already has. */
export function nextVersion(remoteVersion: number, bundledVersion: number): number {
  return Math.max(remoteVersion, bundledVersion) + 1
}
