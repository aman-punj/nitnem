import { memo, useMemo, useState } from 'react'
import {
  countChanged,
  countMissingPunjabi,
  findInvalidKeys,
  isBlank,
  isSameEntry,
  validateEntry,
  type TranslationEntry,
  type TranslationStrings,
} from '../../lib/translations'
import { BUNDLED_TRANSLATIONS, type LoadedTranslations } from '../../lib/translationsService'

interface Props {
  loaded: LoadedTranslations
  draft: TranslationStrings
  /** Must be stable, so that typing re-renders only one row. */
  onChangeEntry: (key: string, entry: TranslationEntry) => void
  onPublish: () => void
  publishing: boolean
  publishBlocked: boolean
  lastPublishedLabel: string
}

const COLUMNS = { display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '12px' }
const TEXTAREA_STYLE = { minHeight: '60px' }

interface RowProps {
  id: string
  base: TranslationEntry
  entry: TranslationEntry
  disabled: boolean
  onChangeEntry: Props['onChangeEntry']
}

const TranslationRow = memo(function TranslationRow({ id, base, entry, disabled, onChangeEntry }: RowProps) {
  const bundled = BUNDLED_TRANSLATIONS.strings[id]
  const changed = !isSameEntry(base, entry)
  const errors = validateEntry(entry, bundled.en)
  const missing = isBlank(entry.pa)

  return (
    <div
      className="card"
      style={{
        padding: '12px 14px',
        marginBottom: 0,
        borderColor: errors.length ? 'var(--error)' : changed ? 'var(--accent)' : undefined,
      }}
    >
      <div className="row spread" style={{ marginBottom: '8px', minHeight: '30px' }}>
        <span className="info-text monospace" style={{ overflowWrap: 'anywhere' }}>{id}</span>
        <div className="row" style={{ gap: '8px' }}>
          {missing && <span className="badge inactive">Missing Punjabi</span>}
          {changed && <span className="badge track">Changed</span>}
          {changed && (
            <button
              className="secondary"
              style={{ padding: '4px 8px', fontSize: '12px' }}
              onClick={() => onChangeEntry(id, base)}
              disabled={disabled}
            >Reset</button>
          )}
        </div>
      </div>
      <div style={COLUMNS}>
        <textarea
          lang="en"
          aria-label={`English, ${id}`}
          rows={2}
          style={TEXTAREA_STYLE}
          value={entry.en}
          disabled={disabled}
          onChange={(e) => onChangeEntry(id, { ...entry, en: e.target.value })}
        />
        <textarea
          lang="pa"
          aria-label={`Punjabi, ${id}`}
          rows={2}
          style={TEXTAREA_STYLE}
          value={entry.pa}
          disabled={disabled}
          onChange={(e) => onChangeEntry(id, { ...entry, pa: e.target.value })}
        />
      </div>
      {missing && !isBlank(bundled.pa) && (
        <p className="info-text" style={{ margin: '4px 0 0' }}>
          If left blank, the app shows its built-in Punjabi: {bundled.pa}
        </p>
      )}
      {errors.map((error) => <div key={error} className="error-text">{error}</div>)}
    </div>
  )
})

export function TranslationsEditor({
  loaded,
  draft,
  onChangeEntry,
  onPublish,
  publishing,
  publishBlocked,
  lastPublishedLabel,
}: Props) {
  const [search, setSearch] = useState('')
  const [missingOnly, setMissingOnly] = useState(false)

  const base = loaded.strings
  const total = Object.keys(draft).length
  const changedCount = useMemo(() => countChanged(base, draft), [base, draft])
  const missingCount = useMemo(() => countMissingPunjabi(draft), [draft])
  const invalidKeys = useMemo(() => findInvalidKeys(draft, BUNDLED_TRANSLATIONS.strings), [draft])

  // Also matches the text as loaded, so a row does not vanish while it is edited.
  const visibleKeys = useMemo(() => {
    const query = search.trim().toLowerCase()
    return Object.keys(draft).filter((key) => {
      const before = base[key]
      const now = draft[key]
      if (missingOnly && !isBlank(before.pa) && !isBlank(now.pa)) return false
      return [key, before.en, before.pa, now.en, now.pa].some((text) => text.toLowerCase().includes(query))
    })
  }, [base, draft, search, missingOnly])

  function handlePublish() {
    const strings = `${changedCount} string${changedCount === 1 ? '' : 's'}`
    if (!confirm(`This changes the text in the live app for all users.\n\n${strings} changed. Publish now?`)) return
    onPublish()
  }

  return (
    <div className="card">
      <div className="row spread" style={{ marginBottom: '16px' }}>
        <div style={{ flex: 1, minWidth: '240px' }}>
          <h3 style={{ margin: 0 }}>Translations</h3>
          <p className="info-text" style={{ margin: '4px 0 0' }}>
            The app's own text. Phones download it in the background and show it from the next launch.
            Keep placeholders such as {'{count}'} as they are.
          </p>
        </div>
        <div className="row" style={{ gap: '12px' }}>
          {changedCount > 0 && <span className="badge track">{changedCount} unsaved</span>}
          <button
            onClick={handlePublish}
            disabled={publishing || publishBlocked || changedCount === 0 || invalidKeys.length > 0}
          >
            {publishing ? 'Publishing…' : 'Publish Translations'}
          </button>
        </div>
      </div>

      {invalidKeys.length > 0 && (
        <p className="error-text" style={{ overflowWrap: 'anywhere' }}>
          Fix before publishing: {invalidKeys.join(', ')}
        </p>
      )}
      {loaded.remoteVersion > 0 && BUNDLED_TRANSLATIONS.version > loaded.remoteVersion && (
        <p className="info-text">
          The text built into the app (version {BUNDLED_TRANSLATIONS.version}) is newer than the published
          text (version {loaded.remoteVersion}). Where they differ, this page shows the published text.
        </p>
      )}

      <div className="row" style={{ marginBottom: '16px' }}>
        <input
          type="search"
          aria-label="Search translations"
          style={{ flex: 1, minWidth: '200px' }}
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          placeholder="Search by key, English or Punjabi…"
        />
        <button
          className={missingOnly ? '' : 'secondary'}
          aria-pressed={missingOnly}
          onClick={() => setMissingOnly(!missingOnly)}
        >
          Missing Punjabi ({missingCount})
        </button>
      </div>

      <div style={{ ...COLUMNS, padding: '0 14px 8px' }}>
        <span className="field-label">English</span>
        <span className="field-label">Punjabi</span>
      </div>
      <div className="stack" style={{ gap: '10px' }}>
        {visibleKeys.map((key) => (
          <TranslationRow
            key={key}
            id={key}
            base={base[key]}
            entry={draft[key]}
            disabled={publishing}
            onChangeEntry={onChangeEntry}
          />
        ))}
        {visibleKeys.length === 0 && <div className="empty-state">No strings match.</div>}
      </div>

      <p className="info-text" style={{ marginTop: '16px' }}>
        Last published: {lastPublishedLabel}
        {loaded.remoteVersion > 0 && ` (version ${loaded.remoteVersion})`}
        {loaded.updatedBy && ` by ${loaded.updatedBy}`}
        &nbsp;·&nbsp; Showing {visibleKeys.length} of {total} strings
      </p>
    </div>
  )
}
