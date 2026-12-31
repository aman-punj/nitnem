import { ChangeEvent, useEffect, useMemo, useRef, useState } from 'react'
import {
  CALENDAR_EVENT_TYPES,
  CALENDAR_SCHEMA,
  diffCalendarEvents,
  getValidToWarning,
  groupEventsByMonth,
  isValidCalendarDate,
  previewCalendarImport,
  sortCalendarEvents,
  validateCalendar,
  type CalendarConfig,
  type CalendarEvent,
  type CalendarEventType,
  type CalendarImportPreview,
  type CalendarValidationError,
} from '../../lib/calendarValidation'

interface Props {
  config: CalendarConfig
  onChange: (next: CalendarConfig) => void
  onFormOpenChange?: (open: boolean) => void
  saving: boolean
  dirty: boolean
  lastPublishedLabel: string
}

const EVENT_TYPE_LABELS: Record<CalendarEventType, string> = {
  gurpurab: 'Gurpurab',
  shaheedi: 'Shaheedi',
  sangrand: 'Sangrand',
  puranmashi: 'Puranmashi',
  masya: 'Masya',
  bhagat: 'Bhagat',
  historic: 'Historic',
}

const REMINDER_NOTE =
  'Ticked events send a reminder at about 6 pm India time the evening before.'

function blankEvent(): CalendarEvent {
  return {
    id: '',
    date: '',
    title: { en: '', pa: '' },
    type: 'gurpurab',
    notify: false,
  }
}

export function CalendarEditor({
  config,
  onChange,
  onFormOpenChange,
  saving,
  dirty,
  lastPublishedLabel,
}: Props) {
  const [editingIndex, setEditingIndex] = useState<number | null>(null)
  const [isAdding, setIsAdding] = useState(false)
  const [draft, setDraft] = useState<CalendarEvent>(blankEvent())
  const [importPreview, setImportPreview] = useState<{
    fileName: string
    result: CalendarImportPreview
  } | null>(null)
  const fileInputRef = useRef<HTMLInputElement | null>(null)

  const formOpen = isAdding || editingIndex !== null
  const controlsLocked = saving || formOpen

  useEffect(() => {
    onFormOpenChange?.(formOpen)
  }, [formOpen, onFormOpenChange])

  useEffect(() => {
    return () => {
      onFormOpenChange?.(false)
    }
  }, [onFormOpenChange])

  const monthGroups = useMemo(() => groupEventsByMonth(config.events), [config.events])
  const validationErrors = useMemo(() => validateCalendar(config), [config])
  const expiryWarning = useMemo(() => getValidToWarning(config.validTo), [config.validTo])
  const liveImportDiff = useMemo(
    () =>
      importPreview?.result.calendar
        ? diffCalendarEvents(config.events, importPreview.result.calendar.events)
        : null,
    [importPreview, config.events],
  )

  // Do not show red validation errors on a brand-new empty calendar before any edit.
  const showValidation =
    dirty ||
    config.events.length > 0 ||
    config.validTo.trim() !== '' ||
    config.schema !== CALENDAR_SCHEMA

  const errorsByRow = useMemo(() => {
    const map = new Map<number, CalendarValidationError[]>()
    for (const err of validationErrors) {
      if (err.eventIndex === undefined) continue
      const existing = map.get(err.eventIndex)
      if (existing) existing.push(err)
      else map.set(err.eventIndex, [err])
    }
    return map
  }, [validationErrors])

  function startAdd() {
    if (controlsLocked) return
    setDraft(blankEvent())
    setIsAdding(true)
    setEditingIndex(null)
  }

  function startEdit(index: number) {
    if (controlsLocked) return
    const ev = config.events[index]
    if (!ev) return
    setDraft({
      id: ev.id,
      date: ev.date,
      title: { en: ev.title.en, pa: ev.title.pa },
      type: ev.type,
      notify: ev.notify === true,
    })
    setEditingIndex(index)
    setIsAdding(false)
  }

  function cancelEdit() {
    if (saving) return
    setEditingIndex(null)
    setIsAdding(false)
    setDraft(blankEvent())
  }

  function commitEdit() {
    if (saving) return
    if (!isAdding && (editingIndex === null || editingIndex < 0 || editingIndex >= config.events.length)) {
      cancelEdit()
      return
    }
    const nextEvents = [...config.events]
    if (isAdding) {
      nextEvents.push(draft)
    } else if (editingIndex !== null) {
      nextEvents[editingIndex] = draft
    }
    onChange({ ...config, events: sortCalendarEvents(nextEvents) })
    setEditingIndex(null)
    setIsAdding(false)
    setDraft(blankEvent())
  }

  function deleteEvent(index: number) {
    if (controlsLocked) return
    const ev = config.events[index]
    if (!ev) return
    const label = ev.title.en.trim() || ev.id.trim() || `Row ${index + 1}`
    if (!confirm(`Delete "${label}"?`)) return
    const nextEvents = config.events.filter((_, i) => i !== index)
    onChange({ ...config, events: nextEvents })
  }

  function toggleNotify(index: number, notify: boolean) {
    if (controlsLocked) return
    const nextEvents = config.events.map((ev, i) => (i === index ? { ...ev, notify } : ev))
    onChange({ ...config, events: nextEvents })
  }

  async function handleFileSelected(event: ChangeEvent<HTMLInputElement>) {
    const file = event.target.files?.[0]
    event.target.value = ''
    if (!file || controlsLocked) return
    try {
      const text = await file.text()
      const result = previewCalendarImport(config, text)
      setImportPreview({ fileName: file.name, result })
    } catch (error) {
      setImportPreview({
        fileName: file.name,
        result: {
          calendar: null,
          diff: { added: 0, changed: 0, removed: 0 },
          errors: [],
          parseError: error instanceof Error ? error.message : 'Failed to read file.',
        },
      })
    }
  }

  function applyImport() {
    if (controlsLocked || !importPreview?.result.calendar) return
    const incoming = importPreview.result.calendar
    onChange({
      ...incoming,
      events: sortCalendarEvents(incoming.events),
      updatedAt: config.updatedAt,
      updatedBy: config.updatedBy,
    })
    setEditingIndex(null)
    setIsAdding(false)
    setDraft(blankEvent())
    setImportPreview(null)
  }

  function renderEventForm(isNew: boolean) {
    const useTextDate = draft.date.trim() !== '' && !isValidCalendarDate(draft.date.trim())
    return (
      <div className="stack" style={{ gap: '12px' }}>
        <div className="field-grid">
          <div className="field-group">
            <label className="field-label">Event ID</label>
            <input
              type="text"
              className="monospace"
              value={draft.id}
              disabled={saving}
              onChange={(e) => setDraft({ ...draft, id: e.target.value })}
              placeholder="e.g. vaisakhi-2027"
              autoFocus={isNew}
            />
          </div>
          <div className="field-group">
            <label className="field-label">Date (YYYY-MM-DD)</label>
            <input
              type={useTextDate ? 'text' : 'date'}
              value={draft.date}
              disabled={saving}
              onChange={(e) => setDraft({ ...draft, date: e.target.value })}
              placeholder="YYYY-MM-DD"
            />
          </div>
          <div className="field-group">
            <label className="field-label">Type</label>
            <select
              value={draft.type}
              disabled={saving}
              onChange={(e) => setDraft({ ...draft, type: e.target.value as CalendarEventType })}
            >
              {!CALENDAR_EVENT_TYPES.includes(draft.type) && (
                <option value={draft.type}>Unknown ({String(draft.type)})</option>
              )}
              {CALENDAR_EVENT_TYPES.map((type) => (
                <option key={type} value={type}>
                  {EVENT_TYPE_LABELS[type]}
                </option>
              ))}
            </select>
          </div>
        </div>

        <div className="field-grid">
          <div className="field-group">
            <label className="field-label">Title (English)</label>
            <input
              type="text"
              lang="en"
              value={draft.title.en}
              disabled={saving}
              onChange={(e) => setDraft({ ...draft, title: { ...draft.title, en: e.target.value } })}
              placeholder="e.g. Vaisakhi"
            />
          </div>
          <div className="field-group">
            <label className="field-label">Title (Punjabi)</label>
            <input
              type="text"
              lang="pa"
              value={draft.title.pa}
              disabled={saving}
              onChange={(e) => setDraft({ ...draft, title: { ...draft.title, pa: e.target.value } })}
              placeholder="e.g. ਵਿਸਾਖੀ"
            />
          </div>
        </div>

        <label className="row" style={{ gap: '8px', cursor: saving ? 'not-allowed' : 'pointer', alignItems: 'center' }}>
          <input
            type="checkbox"
            checked={draft.notify === true}
            disabled={saving}
            onChange={(e) => setDraft({ ...draft, notify: e.target.checked })}
            style={{ width: 'auto' }}
          />
          <span style={{ fontSize: '14px', fontWeight: 500 }}>Send evening-before reminder</span>
        </label>
        <p className="info-text" style={{ margin: '-6px 0 0' }}>{REMINDER_NOTE}</p>

        <div className="row" style={{ gap: '8px' }}>
          <button onClick={commitEdit} disabled={saving}>{isNew ? 'Add Event' : 'Save'}</button>
          <button className="secondary" onClick={cancelEdit} disabled={saving}>Cancel</button>
        </div>
      </div>
    )
  }

  const validToIsInvalidText =
    config.validTo.trim() !== '' && !isValidCalendarDate(config.validTo.trim())

  return (
    <div className="stack">
      <div className="card">
        <div className="row spread" style={{ marginBottom: '16px' }}>
          <div style={{ flex: 1, minWidth: '240px' }}>
            <h3 style={{ margin: 0 }}>Sikh Calendar</h3>
            <p className="info-text" style={{ marginTop: '4px' }}>
              Manage Nanakshahi calendar events stored in <span className="monospace">app_config/calendar</span>.
              {' '}{REMINDER_NOTE}
            </p>
          </div>
          <div className="row" style={{ gap: '8px' }}>
            {formOpen && <span className="badge track">Event open</span>}
            {dirty && <span className="badge track">Unsaved</span>}
            <input
              ref={fileInputRef}
              type="file"
              accept=".json,application/json"
              style={{ display: 'none' }}
              disabled={controlsLocked}
              onChange={(e) => void handleFileSelected(e)}
            />
            <button
              className="secondary"
              onClick={() => fileInputRef.current?.click()}
              disabled={controlsLocked}
            >
              Import JSON
            </button>
          </div>
        </div>

        {/* Expiry warning (non-blocking) */}
        {expiryWarning && (
          <div
            style={{
              padding: '12px 14px',
              marginBottom: '16px',
              borderRadius: '10px',
              border: '1px solid var(--warning)',
              background: 'rgba(255, 217, 61, 0.16)',
              color: '#6b4e00',
              fontSize: '13px',
              fontWeight: 500,
            }}
          >
            {expiryWarning} Publishing is still allowed.
          </div>
        )}

        {/* Import preview */}
        {importPreview && (
          <div
            className="card"
            style={{
              padding: '16px',
              marginBottom: '16px',
              borderColor: importPreview.result.parseError ? 'var(--error)' : 'var(--accent)',
              background: 'var(--surface)',
            }}
          >
            <div className="row spread" style={{ marginBottom: '10px' }}>
              <h4 style={{ margin: 0 }}>Import preview: {importPreview.fileName}</h4>
              <span className="badge inactive">Working copy only</span>
            </div>

            {importPreview.result.parseError ? (
              <div className="stack" style={{ gap: '10px' }}>
                <p className="error-text" style={{ margin: 0 }}>{importPreview.result.parseError}</p>
                <div className="row">
                  <button className="secondary" onClick={() => setImportPreview(null)}>Dismiss</button>
                </div>
              </div>
            ) : (
              <div className="stack" style={{ gap: '12px' }}>
                <div className="row" style={{ gap: '8px', flexWrap: 'wrap' }}>
                  <span className="badge active">+{liveImportDiff?.added ?? 0} added</span>
                  <span className="badge track">~{liveImportDiff?.changed ?? 0} changed</span>
                  <span className="badge inactive">-{liveImportDiff?.removed ?? 0} removed</span>
                  <span className="info-text">
                    Schema: {String(importPreview.result.calendar?.schema)} ·
                    {' '}Samvat: {String(importPreview.result.calendar?.samvat)} ·
                    {' '}Valid to: {importPreview.result.calendar?.validTo || '(missing)'}
                  </span>
                </div>

                {importPreview.result.errors.length > 0 && (
                  <div
                    style={{
                      padding: '10px 12px',
                      borderRadius: '8px',
                      border: '1px solid var(--error)',
                      background: 'rgba(204, 51, 0, 0.05)',
                    }}
                  >
                    <div className="error-text" style={{ fontWeight: 600, marginTop: 0, marginBottom: '6px' }}>
                      {importPreview.result.errors.length} validation error{importPreview.result.errors.length === 1 ? '' : 's'} (publishing will remain blocked until fixed):
                    </div>
                    <ul style={{ margin: 0, paddingLeft: '18px' }}>
                      {importPreview.result.errors.map((err, idx) => (
                        <li key={idx} className="error-text" style={{ marginTop: '2px' }}>{err.message}</li>
                      ))}
                    </ul>
                  </div>
                )}

                <p className="info-text" style={{ margin: 0 }}>
                  Confirming replaces your working copy only. Import never publishes automatically.
                </p>

                <div className="row" style={{ gap: '8px' }}>
                  <button onClick={applyImport} disabled={controlsLocked}>Replace working copy</button>
                  <button className="secondary" onClick={() => setImportPreview(null)} disabled={saving}>Cancel</button>
                </div>
              </div>
            )}
          </div>
        )}

        {/* Metadata */}
        <div className="field-grid" style={{ marginBottom: '20px' }}>
          <div className="field-group">
            <label className="field-label">Nanakshahi Samvat</label>
            <input
              type="number"
              min={1}
              step={1}
              value={Number.isFinite(config.samvat) && config.samvat > 0 ? config.samvat : ''}
              disabled={controlsLocked}
              onChange={(e) => {
                if (controlsLocked) return
                const raw = e.target.value
                onChange({ ...config, samvat: raw === '' ? 0 : Number(raw) })
              }}
              placeholder="e.g. 558"
            />
          </div>
          <div className="field-group">
            <label className="field-label">Valid To (YYYY-MM-DD)</label>
            <input
              type={validToIsInvalidText ? 'text' : 'date'}
              value={config.validTo}
              disabled={controlsLocked}
              onChange={(e) => {
                if (controlsLocked) return
                onChange({ ...config, validTo: e.target.value })
              }}
              placeholder="YYYY-MM-DD"
            />
          </div>
          <div className="field-group">
            <label className="field-label">Schema</label>
            <input
              type="text"
              value={String(config.schema)}
              disabled
              className="monospace"
            />
          </div>
        </div>

        {/* Validation errors summary */}
        {showValidation && validationErrors.length > 0 && (
          <div
            style={{
              padding: '12px 14px',
              marginBottom: '16px',
              borderRadius: '10px',
              border: '1px solid var(--error)',
              background: 'rgba(204, 51, 0, 0.05)',
            }}
          >
            <div className="error-text" style={{ fontWeight: 600, marginTop: 0, marginBottom: '6px' }}>
              Fix {validationErrors.length} error{validationErrors.length === 1 ? '' : 's'} before publishing:
            </div>
            <ul style={{ margin: 0, paddingLeft: '18px' }}>
              {validationErrors.map((err, idx) => (
                <li key={idx} className="error-text" style={{ marginTop: '2px' }}>{err.message}</li>
              ))}
            </ul>
          </div>
        )}

        {/* Events list grouped by month */}
        {config.events.length === 0 && !isAdding && (
          <div className="empty-state" style={{ marginBottom: '16px' }}>
            No calendar events yet. Add an event below or import a JSON file.
          </div>
        )}

        <div className="stack" style={{ gap: '20px', marginBottom: '16px' }}>
          {monthGroups.map((group) => (
            <div key={group.monthKey} className="stack" style={{ gap: '10px' }}>
              <div className="row spread" style={{ borderBottom: '1px solid var(--border)', paddingBottom: '6px' }}>
                <h4 style={{ margin: 0 }}>{group.label}</h4>
                <span className="info-text">
                  {group.events.length} event{group.events.length === 1 ? '' : 's'}
                </span>
              </div>
              {group.events.map(({ event: ev, index }) => {
                const rowErrors = showValidation ? (errorsByRow.get(index) ?? []) : []
                const isEditing = editingIndex === index
                return (
                  <div
                    key={`${ev.id || 'no-id'}-${index}`}
                    className="card"
                    style={{
                      padding: '12px 14px',
                      marginBottom: 0,
                      borderColor: isEditing
                        ? 'var(--accent)'
                        : rowErrors.length > 0
                          ? 'var(--error)'
                          : undefined,
                    }}
                  >
                    {isEditing ? (
                      renderEventForm(false)
                    ) : (
                      <div className="stack" style={{ gap: '8px' }}>
                        <div className="row spread" style={{ alignItems: 'flex-start', gap: '12px' }}>
                          <div style={{ flex: 1, minWidth: '200px' }}>
                            <div className="row" style={{ gap: '8px', marginBottom: '4px', flexWrap: 'wrap' }}>
                              <span className="monospace" style={{ fontWeight: 600 }}>
                                {ev.date || '(no date)'}
                              </span>
                              <span className="badge type">
                                {EVENT_TYPE_LABELS[ev.type] ?? `Unknown: ${String(ev.type)}`}
                              </span>
                              <span className="info-text monospace">
                                Row {index + 1} · {ev.id || '(no id)'}
                              </span>
                            </div>
                            <div style={{ fontWeight: 600 }}>{ev.title.en || '(missing English title)'}</div>
                            <div lang="pa" className="info-text" style={{ color: 'var(--fg)', marginTop: '2px' }}>
                              {ev.title.pa || '(missing Punjabi title)'}
                            </div>
                          </div>
                          <div className="row" style={{ gap: '8px', flexShrink: 0, alignItems: 'center' }}>
                            <label
                              className="row"
                              style={{ gap: '6px', cursor: controlsLocked ? 'not-allowed' : 'pointer', fontSize: '13px', alignItems: 'center' }}
                              title={REMINDER_NOTE}
                            >
                              <input
                                type="checkbox"
                                checked={ev.notify === true}
                                disabled={controlsLocked}
                                onChange={(e) => toggleNotify(index, e.target.checked)}
                                style={{ width: 'auto' }}
                                aria-label={`Notify evening before for ${ev.title.en || ev.id || `Row ${index + 1}`}`}
                              />
                              <span>Notify</span>
                            </label>
                            <button
                              className="secondary"
                              style={{ padding: '4px 8px', fontSize: '12px' }}
                              disabled={controlsLocked}
                              onClick={() => startEdit(index)}
                            >
                              Edit
                            </button>
                            <button
                              className="secondary"
                              style={{ padding: '4px 8px', fontSize: '12px', color: controlsLocked ? undefined : 'var(--error)' }}
                              disabled={controlsLocked}
                              onClick={() => deleteEvent(index)}
                            >
                              Delete
                            </button>
                          </div>
                        </div>
                        {rowErrors.length > 0 && (
                          <div>
                            {rowErrors.map((err, errIdx) => (
                              <div key={errIdx} className="error-text" style={{ marginTop: '2px' }}>
                                {err.message}
                              </div>
                            ))}
                          </div>
                        )}
                      </div>
                    )}
                  </div>
                )
              })}
            </div>
          ))}
        </div>

        {/* Add new event form */}
        {isAdding ? (
          <div className="card" style={{ borderColor: 'var(--accent)', padding: '14px', marginBottom: 0 }}>
            <h4 style={{ margin: '0 0 12px' }}>New Event</h4>
            {renderEventForm(true)}
          </div>
        ) : (
          <button className="secondary" onClick={startAdd} disabled={controlsLocked}>
            + Add Event
          </button>
        )}

        <p className="info-text" style={{ marginTop: '16px', marginBottom: 0 }}>
          Last published: {lastPublishedLabel}
          {config.updatedBy ? ` by ${config.updatedBy}` : ''}
          &nbsp;·&nbsp;
          {saving
            ? 'Saving…'
            : formOpen
              ? 'Save or cancel the open event before publishing.'
              : dirty
                ? validationErrors.length > 0
                  ? 'Fix errors above before publishing.'
                  : 'Click "Publish Changes" in the toolbar to save.'
                : 'Up to date'}
          &nbsp;·&nbsp; {config.events.length} event{config.events.length !== 1 ? 's' : ''} total
        </p>
      </div>
    </div>
  )
}
