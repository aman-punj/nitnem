// Pure types, parsing, diffing, and validation for the Sikh calendar
// (Firestore doc: app_config/calendar). No Firebase imports so this module
// can be tested standalone.

export const CALENDAR_SCHEMA = 1

export const CALENDAR_EVENT_TYPES = [
  'gurpurab',
  'shaheedi',
  'sangrand',
  'puranmashi',
  'masya',
  'bhagat',
  'historic',
] as const

export type CalendarEventType = (typeof CALENDAR_EVENT_TYPES)[number]

export interface CalendarEventTitle {
  en: string
  pa: string
}

export interface CalendarEvent {
  id: string
  date: string
  title: CalendarEventTitle
  type: CalendarEventType
  notify: boolean
}

export interface CalendarConfig {
  schema: number
  samvat: number
  validTo: string
  events: CalendarEvent[]
  updatedAt?: unknown
  updatedBy?: string
}

export type CalendarErrorField =
  | 'schema'
  | 'samvat'
  | 'validTo'
  | 'events'
  | 'id'
  | 'date'
  | 'title.en'
  | 'title.pa'
  | 'type'
  | 'notify'

export interface CalendarValidationError {
  message: string
  eventIndex?: number
  field?: CalendarErrorField
}

export interface CalendarDiffCounts {
  added: number
  changed: number
  removed: number
}

export interface CalendarImportPreview {
  calendar: CalendarConfig | null
  diff: CalendarDiffCounts
  errors: CalendarValidationError[]
  parseError?: string
}

export interface CalendarMonthGroup {
  monthKey: string
  label: string
  events: Array<{ event: CalendarEvent; index: number }>
}

const ISO_DATE_RE = /^(\d{4})-(\d{2})-(\d{2})$/
const MS_PER_DAY = 86_400_000
const EXPIRY_WARNING_DAYS = 30
const EVENT_TYPE_SET: ReadonlySet<string> = new Set(CALENDAR_EVENT_TYPES)

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export function emptyCalendar(): CalendarConfig {
  return {
    schema: CALENDAR_SCHEMA,
    samvat: 0,
    validTo: '',
    events: [],
  }
}

export function isCalendarEventType(value: unknown): value is CalendarEventType {
  return typeof value === 'string' && EVENT_TYPE_SET.has(value)
}

/**
 * Checks that `value` is a YYYY-MM-DD string representing a real calendar date.
 * Rejects impossible dates like "2027-02-30" or "2027-02-29".
 */
export function isValidCalendarDate(value: string): boolean {
  const match = ISO_DATE_RE.exec(value)
  if (!match) return false
  const year = Number(match[1])
  const month = Number(match[2])
  const day = Number(match[3])
  if (month < 1 || month > 12 || day < 1 || day > 31) return false
  const parsed = new Date(Date.UTC(year, month - 1, day))
  return (
    parsed.getUTCFullYear() === year &&
    parsed.getUTCMonth() === month - 1 &&
    parsed.getUTCDate() === day
  )
}

function dateToUtcDayNumber(value: string): number {
  const match = ISO_DATE_RE.exec(value)!
  return Math.floor(
    Date.UTC(Number(match[1]), Number(match[2]) - 1, Number(match[3])) / MS_PER_DAY,
  )
}

function formatRowLabel(event: CalendarEvent, index: number): string {
  const rowNum = index + 1
  const idPart = event.id.trim() ? `id "${event.id.trim()}"` : 'empty id'
  const datePart = event.date.trim() ? `, ${event.date.trim()}` : ''
  return `Row ${rowNum} (${idPart}${datePart})`
}

export function sortCalendarEvents(events: CalendarEvent[]): CalendarEvent[] {
  return [...events].sort((a, b) => {
    const aValid = isValidCalendarDate(a.date.trim())
    const bValid = isValidCalendarDate(b.date.trim())
    if (aValid && !bValid) return 1
    if (!aValid && bValid) return -1
    const dateCmp = a.date.trim().localeCompare(b.date.trim())
    if (dateCmp !== 0) return dateCmp
    return a.id.trim().localeCompare(b.id.trim())
  })
}

export function formatMonthLabel(monthKey: string): string {
  const match = /^(\d{4})-(\d{2})$/.exec(monthKey)
  if (!match) return monthKey
  const date = new Date(Date.UTC(Number(match[1]), Number(match[2]) - 1, 1))
  return date.toLocaleDateString('en-US', {
    month: 'long',
    year: 'numeric',
    timeZone: 'UTC',
  })
}

/**
 * Groups events by YYYY-MM month, sorted chronologically.
 * Events with invalid or missing dates are grouped first so they stay visible.
 */
export function groupEventsByMonth(events: CalendarEvent[]): CalendarMonthGroup[] {
  const indexed = events.map((event, index) => ({ event, index }))
  indexed.sort((a, b) => {
    const aValid = isValidCalendarDate(a.event.date.trim())
    const bValid = isValidCalendarDate(b.event.date.trim())
    if (aValid && !bValid) return 1
    if (!aValid && bValid) return -1
    const dateCmp = a.event.date.trim().localeCompare(b.event.date.trim())
    if (dateCmp !== 0) return dateCmp
    return a.event.id.trim().localeCompare(b.event.id.trim())
  })

  const groups = new Map<string, CalendarMonthGroup>()
  for (const item of indexed) {
    const trimmedDate = item.event.date.trim()
    const valid = isValidCalendarDate(trimmedDate)
    const key = valid ? trimmedDate.slice(0, 7) : 'invalid-date'
    let group = groups.get(key)
    if (!group) {
      group = {
        monthKey: key,
        label: valid ? formatMonthLabel(key) : 'Invalid or missing date',
        events: [],
      }
      groups.set(key, group)
    }
    group.events.push(item)
  }
  return Array.from(groups.values())
}

/**
 * Validates a calendar before publishing. Returns an empty array if valid.
 * Blocks on: wrong schema, invalid samvat, invalid validTo, no events, not a real date,
 * missing English or Punjabi title, empty or duplicate id, unknown type,
 * or event date after validTo.
 */
export function validateCalendar(calendar: CalendarConfig): CalendarValidationError[] {
  const errors: CalendarValidationError[] = []

  if (calendar.schema !== CALENDAR_SCHEMA) {
    errors.push({
      field: 'schema',
      message: `Wrong schema: expected the number ${CALENDAR_SCHEMA}, got ${
        typeof calendar.schema === 'string'
          ? `the text "${calendar.schema}"`
          : String(calendar.schema)
      }.`,
    })
  }

  if (!Number.isInteger(calendar.samvat) || calendar.samvat <= 0) {
    errors.push({
      field: 'samvat',
      message: 'Samvat must be a positive whole number (e.g. 558).',
    })
  }

  const validTo = typeof calendar.validTo === 'string' ? calendar.validTo.trim() : ''
  const hasValidTo = isValidCalendarDate(validTo)
  if (!hasValidTo) {
    errors.push({
      field: 'validTo',
      message: validTo
        ? `validTo "${validTo}" is not a real calendar date (use YYYY-MM-DD).`
        : 'validTo is required (use YYYY-MM-DD).',
    })
  }

  if (!Array.isArray(calendar.events)) {
    errors.push({
      field: 'events',
      message: 'Events must be an array.',
    })
    return errors
  }

  if (calendar.events.length === 0) {
    errors.push({
      field: 'events',
      message: 'At least one event is required (an empty list would clear the live calendar).',
    })
  }

  const idFirstIndex = new Map<string, number>()
  calendar.events.forEach((event, index) => {
    const label = formatRowLabel(event, index)
    const id = typeof event.id === 'string' ? event.id.trim() : ''
    const date = typeof event.date === 'string' ? event.date.trim() : ''
    const titleEn = typeof event.title?.en === 'string' ? event.title.en.trim() : ''
    const titlePa = typeof event.title?.pa === 'string' ? event.title.pa.trim() : ''

    if (!id) {
      errors.push({
        eventIndex: index,
        field: 'id',
        message: `${label}: ID is required.`,
      })
    } else if (idFirstIndex.has(id)) {
      const firstRow = idFirstIndex.get(id)! + 1
      errors.push({
        eventIndex: index,
        field: 'id',
        message: `${label}: duplicate ID "${id}" (also used on Row ${firstRow}).`,
      })
    } else {
      idFirstIndex.set(id, index)
    }

    if (!isValidCalendarDate(date)) {
      errors.push({
        eventIndex: index,
        field: 'date',
        message: date
          ? `${label}: "${date}" is not a real calendar date (use YYYY-MM-DD).`
          : `${label}: date is required (use YYYY-MM-DD).`,
      })
    } else if (hasValidTo && date > validTo) {
      errors.push({
        eventIndex: index,
        field: 'date',
        message: `${label}: date "${date}" is after validTo "${validTo}".`,
      })
    }

    if (!titleEn) {
      errors.push({
        eventIndex: index,
        field: 'title.en',
        message: `${label}: English title is required.`,
      })
    }

    if (!titlePa) {
      errors.push({
        eventIndex: index,
        field: 'title.pa',
        message: `${label}: Punjabi title is required.`,
      })
    }

    if (!isCalendarEventType(event.type)) {
      errors.push({
        eventIndex: index,
        field: 'type',
        message: `${label}: unknown type "${String(event.type)}". Allowed: ${CALENDAR_EVENT_TYPES.join(', ')}.`,
      })
    }

    if (typeof event.notify !== 'boolean') {
      errors.push({
        eventIndex: index,
        field: 'notify',
        message: `${label}: notify must be true or false.`,
      })
    }
  })

  return errors
}

/**
 * Returns a non-blocking warning message when `validTo` is already past or
 * within 30 days. Returns null when `validTo` is invalid/empty or >30 days away.
 */
export function getValidToWarning(validTo: string, today?: string | Date): string | null {
  const trimmed = typeof validTo === 'string' ? validTo.trim() : ''
  if (!isValidCalendarDate(trimmed)) return null

  let todayDay: number
  if (typeof today === 'string') {
    if (!isValidCalendarDate(today.trim())) return null
    todayDay = dateToUtcDayNumber(today.trim())
  } else {
    const now = today ?? new Date()
    todayDay = Math.floor(
      Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) / MS_PER_DAY,
    )
  }

  const diffDays = dateToUtcDayNumber(trimmed) - todayDay
  if (diffDays < 0) {
    const ago = Math.abs(diffDays)
    return `Warning: validTo (${trimmed}) passed ${ago} day${ago === 1 ? '' : 's'} ago.`
  }
  if (diffDays === 0) {
    return `Warning: validTo (${trimmed}) is today.`
  }
  if (diffDays <= EXPIRY_WARNING_DAYS) {
    return `Warning: validTo (${trimmed}) is in ${diffDays} day${diffDays === 1 ? '' : 's'}.`
  }
  return null
}

function eventsEqual(a: CalendarEvent, b: CalendarEvent): boolean {
  return (
    a.date.trim() === b.date.trim() &&
    a.title.en.trim() === b.title.en.trim() &&
    a.title.pa.trim() === b.title.pa.trim() &&
    a.type === b.type &&
    a.notify === b.notify
  )
}

/**
 * Counts added, changed, and removed events when replacing `current` with `incoming`,
 * matching events by trimmed `id`.
 */
export function diffCalendarEvents(
  current: CalendarEvent[],
  incoming: CalendarEvent[],
): CalendarDiffCounts {
  const currentById = new Map<string, CalendarEvent>()
  for (const event of current) {
    const id = event.id.trim()
    if (id && !currentById.has(id)) {
      currentById.set(id, event)
    }
  }

  const matchedIds = new Set<string>()
  let added = 0
  let changed = 0

  for (const event of incoming) {
    const id = event.id.trim()
    if (id && currentById.has(id) && !matchedIds.has(id)) {
      matchedIds.add(id)
      if (!eventsEqual(currentById.get(id)!, event)) {
        changed += 1
      }
    } else {
      added += 1
    }
  }

  const removed = currentById.size - matchedIds.size
  return { added, changed, removed }
}

/**
 * Parses an already-decoded JSON value into a CalendarConfig (preserving invalid
 * field values so they show up as validation errors instead of disappearing silently).
 */
export function parseCalendarImport(data: unknown): {
  calendar: CalendarConfig | null
  errors: CalendarValidationError[]
  parseError?: string
} {
  if (!isRecord(data)) {
    return {
      calendar: null,
      errors: [],
      parseError: 'Calendar JSON must be an object.',
    }
  }

  if (!Array.isArray(data.events)) {
    return {
      calendar: null,
      errors: [],
      parseError: 'Calendar JSON must contain an "events" array.',
    }
  }

  const extraErrors: CalendarValidationError[] = []
  const events: CalendarEvent[] = data.events.map((raw, index) => {
    if (!isRecord(raw)) {
      extraErrors.push({
        eventIndex: index,
        field: 'events',
        message: `Row ${index + 1}: event must be an object.`,
      })
      return {
        id: '',
        date: '',
        title: { en: '', pa: '' },
        type: '' as CalendarEventType,
        notify: false,
      }
    }

    const title = isRecord(raw.title) ? raw.title : {}
    if (raw.title !== undefined && !isRecord(raw.title)) {
      extraErrors.push({
        eventIndex: index,
        field: 'title.en',
        message: `Row ${index + 1}: title must be an object with "en" and "pa" strings.`,
      })
    }

    return {
      id: typeof raw.id === 'string' ? raw.id : '',
      date: typeof raw.date === 'string' ? raw.date : '',
      title: {
        en: typeof title.en === 'string' ? title.en : '',
        pa: typeof title.pa === 'string' ? title.pa : '',
      },
      type: (typeof raw.type === 'string' ? raw.type : String(raw.type ?? '')) as CalendarEventType,
      notify: raw.notify as boolean,
    }
  })

  const calendar: CalendarConfig = {
    schema: data.schema as number,
    samvat: data.samvat as number,
    validTo: typeof data.validTo === 'string' ? data.validTo : '',
    events,
  }

  const validationErrors = validateCalendar(calendar)
  const errors = [...extraErrors, ...validationErrors]
  return { calendar, errors }
}

/**
 * Parses a raw JSON string and previews the diff against `current` without mutating either.
 */
export function previewCalendarImport(
  current: CalendarConfig,
  rawText: string,
): CalendarImportPreview {
  let decoded: unknown
  try {
    decoded = JSON.parse(rawText)
  } catch (error) {
    return {
      calendar: null,
      diff: { added: 0, changed: 0, removed: 0 },
      errors: [],
      parseError: error instanceof Error ? `Invalid JSON: ${error.message}` : 'Invalid JSON file.',
    }
  }

  const parsed = parseCalendarImport(decoded)
  if (!parsed.calendar) {
    return {
      calendar: null,
      diff: { added: 0, changed: 0, removed: 0 },
      errors: parsed.errors,
      parseError: parsed.parseError,
    }
  }

  return {
    calendar: {
      ...parsed.calendar,
      events: sortCalendarEvents(parsed.calendar.events),
    },
    diff: diffCalendarEvents(current.events, parsed.calendar.events),
    errors: parsed.errors,
  }
}
