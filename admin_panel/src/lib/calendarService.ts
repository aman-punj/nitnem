import { doc, getDoc, serverTimestamp, setDoc } from 'firebase/firestore'
import { auth, db } from './firebase'
import {
  CALENDAR_SCHEMA,
  emptyCalendar,
  sortCalendarEvents,
  validateCalendar,
  type CalendarConfig,
  type CalendarEvent,
  type CalendarEventType,
} from './calendarValidation'

export * from './calendarValidation'

const CALENDAR_DOCUMENT = doc(db, 'app_config', 'calendar')

export async function fetchCalendar(): Promise<CalendarConfig> {
  const snapshot = await getDoc(CALENDAR_DOCUMENT)
  if (!snapshot.exists()) {
    return emptyCalendar()
  }
  const data = snapshot.data() as Record<string, unknown>
  const rawEvents = Array.isArray(data.events) ? data.events : []
  const events: CalendarEvent[] = rawEvents
    .filter((entry): entry is Record<string, unknown> => typeof entry === 'object' && entry !== null)
    .map((entry) => {
      const title =
        typeof entry.title === 'object' && entry.title !== null
          ? (entry.title as Record<string, unknown>)
          : {}
      return {
        id: typeof entry.id === 'string' ? entry.id : '',
        date: typeof entry.date === 'string' ? entry.date : '',
        title: {
          en: typeof title.en === 'string' ? title.en : '',
          pa: typeof title.pa === 'string' ? title.pa : '',
        },
        type: (typeof entry.type === 'string' ? entry.type : '') as CalendarEventType,
        notify: entry.notify === true,
      }
    })

  return {
    schema: data.schema === undefined ? CALENDAR_SCHEMA : (data.schema as number),
    samvat: typeof data.samvat === 'number' ? data.samvat : 0,
    validTo: typeof data.validTo === 'string' ? data.validTo : '',
    events: sortCalendarEvents(events),
    updatedAt: data.updatedAt,
    updatedBy: typeof data.updatedBy === 'string' ? data.updatedBy : undefined,
  }
}

export async function saveCalendar(config: CalendarConfig): Promise<CalendarConfig> {
  const errors = validateCalendar(config)
  if (errors.length > 0) {
    throw new Error(`Cannot publish calendar: ${errors[0].message}`)
  }

  const payload: CalendarConfig = {
    schema: CALENDAR_SCHEMA,
    samvat: config.samvat,
    validTo: config.validTo.trim(),
    events: sortCalendarEvents(config.events).map((event) => ({
      id: event.id.trim(),
      date: event.date.trim(),
      title: {
        en: event.title.en.trim(),
        pa: event.title.pa.trim(),
      },
      type: event.type,
      notify: event.notify === true,
    })),
    updatedAt: serverTimestamp(),
    updatedBy: auth.currentUser?.email ?? 'unknown',
  }

  await setDoc(CALENDAR_DOCUMENT, payload)
  return payload
}
