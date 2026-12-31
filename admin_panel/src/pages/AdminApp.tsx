import { useCallback, useEffect, useMemo, useState } from 'react'
import {
  DndContext,
  closestCenter,
  KeyboardSensor,
  PointerSensor,
  useSensor,
  useSensors,
  DragEndEvent,
} from '@dnd-kit/core'
import {
  arrayMove,
  SortableContext,
  sortableKeyboardCoordinates,
  verticalListSortingStrategy,
  useSortable,
} from '@dnd-kit/sortable'
import { CSS } from '@dnd-kit/utilities'

import { fetchContentList, upsertContentItem, deleteContentItem } from '../lib/contentService'
import { ContentItem } from '../lib/contentTypes'
import { 
  fetchRemoteConfig, 
  saveRemoteConfig,
  fetchMenuSettings,
  saveMenuSettings 
} from '../lib/remoteConfigService'
import { 
  DEFAULT_REMOTE_CONFIG, 
  type RemoteConfig,
  DEFAULT_MENU_SETTINGS,
  type MenuSettings
} from '../lib/remoteConfigTypes'
import { PrayerCard } from '../components/admin/PrayerCard'
import { ContentEditor } from '../components/admin/ContentEditor'
import { RemoteConfigEditor } from '../components/admin/RemoteConfigEditor'
import { MenuSettingsEditor } from '../components/admin/MenuSettingsEditor'
import { SupportAdminPanel } from '../components/admin/SupportAdminPanel'
import { fetchNotificationSettings, saveNotificationSettings } from '../lib/notificationsService'
import { DEFAULT_NOTIFICATION_SETTINGS, type NotificationSettings } from '../lib/notificationsTypes'
import { NotificationsEditor } from '../components/admin/NotificationsEditor'
import { fetchQuotes, saveQuotes, type QuotesConfig } from '../lib/quotesService'
import { QuotesEditor } from '../components/admin/QuotesEditor'
import {
  emptyCalendar,
  fetchCalendar,
  saveCalendar,
  validateCalendar,
  type CalendarConfig,
} from '../lib/calendarService'
import { CalendarEditor } from '../components/admin/CalendarEditor'
import { countChanged, type TranslationEntry, type TranslationStrings } from '../lib/translations'
import { fetchTranslations, publishTranslations, type LoadedTranslations } from '../lib/translationsService'
import { TranslationsEditor } from '../components/admin/TranslationsEditor'

type AdminSection = 'config' | 'content' | 'menu' | 'notifications' | 'quotes' | 'calendar' | 'translations' | 'support'

const OPEN_FORM_CALENDAR_ERROR = 'Calendar will not be published: save or cancel the open event first.'

function SortableItem({ item, onEdit, onDelete }: { item: ContentItem; onEdit: () => void; onDelete: () => void }) {
  const {
    attributes,
    listeners,
    setNodeRef,
    transform,
    transition,
    isDragging,
  } = useSortable({ id: item.id })

  const style = {
    transform: CSS.Transform.toString(transform),
    transition,
    zIndex: isDragging ? 100 : 1,
    opacity: isDragging ? 0.5 : 1,
  }

  return (
    <div ref={setNodeRef} style={style}>
      <PrayerCard
        item={item}
        onEdit={onEdit}
        onDelete={onDelete}
        dragHandleProps={{ ...attributes, ...listeners }}
      />
    </div>
  )
}

export function AdminApp() {
  const [section, setSection] = useState<AdminSection>('config')

  const [items, setItems] = useState<ContentItem[]>([])
  const [loadingItems, setLoadingItems] = useState(false)
  const [itemsError, setItemsError] = useState('')
  const [search, setSearch] = useState('')

  const [editingItem, setEditingItem] = useState<ContentItem | null>(null)
  const [isAddingNew, setIsAddingNew] = useState(false)

  const [remoteConfig, setRemoteConfig] = useState<RemoteConfig>(DEFAULT_REMOTE_CONFIG)
  const [remoteConfigLoading, setRemoteConfigLoading] = useState(false)
  const [remoteConfigError, setRemoteConfigError] = useState('')
  const [dirtyRemoteConfig, setDirtyRemoteConfig] = useState(false)

  const [menuSettings, setMenuSettings] = useState<MenuSettings>(DEFAULT_MENU_SETTINGS)
  const [menuLoading, setMenuLoading] = useState(false)
  const [menuError, setMenuError] = useState('')
  const [dirtyMenu, setDirtyMenu] = useState(false)

  const [notifSettings, setNotifSettings] = useState<NotificationSettings>(DEFAULT_NOTIFICATION_SETTINGS)
  const [notifLoading, setNotifLoading] = useState(false)
  const [notifError, setNotifError] = useState('')
  const [dirtyNotif, setDirtyNotif] = useState(false)

  const [quotesConfig, setQuotesConfig] = useState<QuotesConfig>({ quotes: [] })
  const [quotesLoading, setQuotesLoading] = useState(false)
  const [quotesError, setQuotesError] = useState('')
  const [dirtyQuotes, setDirtyQuotes] = useState(false)

  const [calendarConfig, setCalendarConfig] = useState<CalendarConfig>(() => emptyCalendar())
  const [calendarLoaded, setCalendarLoaded] = useState(false)
  const [calendarLoadEpoch, setCalendarLoadEpoch] = useState(0)
  const [calendarLoading, setCalendarLoading] = useState(false)
  const [calendarError, setCalendarError] = useState('')
  const [dirtyCalendar, setDirtyCalendar] = useState(false)
  const [calendarFormOpen, setCalendarFormOpen] = useState(false)
  const calendarValidationErrors = useMemo(
    () => (calendarLoaded && dirtyCalendar ? validateCalendar(calendarConfig) : []),
    [calendarConfig, calendarLoaded, dirtyCalendar],
  )
  const calendarBlockedReason = useMemo(() => {
    if (calendarFormOpen) {
      return OPEN_FORM_CALENDAR_ERROR
    }
    if (!dirtyCalendar) return null
    if (!calendarLoaded) {
      return 'Calendar was not published: load failed. Retry in Calendar.'
    }
    if (calendarValidationErrors.length > 0) {
      return `Calendar will not be published: ${calendarValidationErrors.length} error${calendarValidationErrors.length === 1 ? '' : 's'} — fix in Calendar.`
    }
    return null
  }, [calendarFormOpen, dirtyCalendar, calendarLoaded, calendarValidationErrors])
  const calendarPublishable = dirtyCalendar && calendarLoaded && !calendarFormOpen && calendarValidationErrors.length === 0
  const otherDirty = dirtyRemoteConfig || dirtyMenu || dirtyNotif || dirtyQuotes

  const [translations, setTranslations] = useState<LoadedTranslations | null>(null)
  const [translationsDraft, setTranslationsDraft] = useState<TranslationStrings>({})
  const [translationsLoading, setTranslationsLoading] = useState(false)
  const [translationsLoadError, setTranslationsLoadError] = useState('')
  const [translationsPublishError, setTranslationsPublishError] = useState('')
  const [publishingTranslations, setPublishingTranslations] = useState(false)
  const changedTranslations = useMemo(
    () => (translations ? countChanged(translations.strings, translationsDraft) : 0),
    [translations, translationsDraft],
  )

  const [publishing, setPublishing] = useState(false)

  const sensors = useSensors(
    useSensor(PointerSensor),
    useSensor(KeyboardSensor, {
      coordinateGetter: sortableKeyboardCoordinates,
    })
  )

  const sortedItems = useMemo<ContentItem[]>(() => {
    const sorted = [...items].sort((a, b) => {
      return (a.displayOrder ?? 0) - (b.displayOrder ?? 0)
    })

    return search.trim().toLowerCase()
      ? sorted.filter((item: ContentItem) => {
          return (
            item.titles.en?.toLowerCase().includes(search.toLowerCase()) ||
            item.titles.pa?.toLowerCase().includes(search.toLowerCase()) ||
            item.titles.hi?.toLowerCase().includes(search.toLowerCase()) ||
            item.id.toLowerCase().includes(search.toLowerCase())
          )
        })
      : sorted
  }, [items, search])

  useEffect(() => {
    void loadContentList()
    void loadRemoteConfig()
    void loadMenuSettings()
    void loadNotifSettings()
    void loadQuotes()
    void loadCalendar()
    void loadTranslations()
  }, [])

  async function loadContentList(): Promise<void> {
    setLoadingItems(true)
    setItemsError('')
    try {
      const list = await fetchContentList()
      setItems(list)
    } catch (error) {
      setItemsError(error instanceof Error ? error.message : 'Failed to load content list.')
    } finally {
      setLoadingItems(false)
    }
  }

  async function loadRemoteConfig(): Promise<void> {
    setRemoteConfigLoading(true)
    setRemoteConfigError('')
    try {
      const data = await fetchRemoteConfig()
      setRemoteConfig(data)
      setDirtyRemoteConfig(false)
    } catch (error) {
      setRemoteConfigError(error instanceof Error ? error.message : 'Failed to load remote config.')
    } finally {
      setRemoteConfigLoading(false)
    }
  }

  async function loadQuotes(): Promise<void> {
    setQuotesLoading(true)
    setQuotesError('')
    try {
      const data = await fetchQuotes()
      setQuotesConfig(data)
      setDirtyQuotes(false)
    } catch (error) {
      setQuotesError(error instanceof Error ? error.message : 'Failed to load quotes.')
    } finally {
      setQuotesLoading(false)
    }
  }

  async function loadCalendar(): Promise<void> {
    setCalendarLoading(true)
    setCalendarLoaded(false)
    setCalendarError('')
    try {
      const data = await fetchCalendar()
      setCalendarConfig(data)
      setDirtyCalendar(false)
      setCalendarFormOpen(false)
      setCalendarLoadEpoch((n) => n + 1)
      setCalendarLoaded(true)
    } catch (error) {
      setCalendarError(error instanceof Error ? error.message : 'Failed to load calendar.')
      setCalendarLoaded(false)
    } finally {
      setCalendarLoading(false)
    }
  }

  function handleRetryCalendar() {
    if ((dirtyCalendar || calendarFormOpen) && !confirm('Retry loading the calendar and discard unsaved calendar changes?')) {
      return
    }
    void loadCalendar()
  }

  const handleCalendarChange = useCallback((next: CalendarConfig) => {
    setCalendarConfig(next)
    setDirtyCalendar(true)
    setCalendarError('')
  }, [])

  const handleCalendarFormOpenChange = useCallback((open: boolean) => {
    setCalendarFormOpen(open)
    if (!open) {
      setCalendarError((prev) => (prev === OPEN_FORM_CALENDAR_ERROR ? '' : prev))
    }
  }, [])

  function selectSection(next: AdminSection) {
    if (
      section === 'calendar' &&
      next !== 'calendar' &&
      calendarFormOpen &&
      !confirm('Discard the open calendar event form and leave Calendar?')
    ) {
      return
    }
    setSection(next)
  }

  async function loadTranslations(): Promise<void> {
    setTranslationsLoading(true)
    setTranslationsLoadError('')
    setTranslationsPublishError('')
    try {
      const data = await fetchTranslations()
      setTranslations(data)
      setTranslationsDraft(data.strings)
    } catch (error) {
      setTranslationsLoadError(error instanceof Error ? error.message : 'Failed to load translations.')
    } finally {
      setTranslationsLoading(false)
    }
  }

  const handleTranslationChange = useCallback((key: string, entry: TranslationEntry) => {
    setTranslationsDraft((draft) => ({ ...draft, [key]: entry }))
  }, [])

  async function handlePublishTranslations(): Promise<void> {
    if (!translations) return
    setPublishingTranslations(true)
    setTranslationsPublishError('')
    try {
      const saved = await publishTranslations(translationsDraft, translations.remoteVersion)
      setTranslations(saved)
      setTranslationsDraft(saved.strings)
    } catch (error) {
      setTranslationsPublishError(error instanceof Error ? error.message : 'Failed to publish translations.')
    } finally {
      setPublishingTranslations(false)
    }
  }

  function refreshAll() {
    const warnings: string[] = []
    if (changedTranslations > 0) warnings.push(`${changedTranslations} unsaved translation change(s)`)
    if (dirtyCalendar || calendarFormOpen) warnings.push('unsaved calendar change(s)')
    if (warnings.length > 0 && !confirm(`Refresh and discard ${warnings.join(' and ')}?`)) return
    void loadRemoteConfig()
    void loadMenuSettings()
    void loadNotifSettings()
    void loadQuotes()
    void loadCalendar()
    void loadTranslations()
  }

  async function loadNotifSettings(): Promise<void> {
    setNotifLoading(true)
    setNotifError('')
    try {
      const data = await fetchNotificationSettings()
      setNotifSettings(data)
      setDirtyNotif(false)
    } catch (error) {
      setNotifError(error instanceof Error ? error.message : 'Failed to load notification settings.')
    } finally {
      setNotifLoading(false)
    }
  }

  async function loadMenuSettings(): Promise<void> {
    setMenuLoading(true)
    setMenuError('')
    try {
      const data = await fetchMenuSettings()
      setMenuSettings(data)
      setDirtyMenu(false)
    } catch (error) {
      setMenuError(error instanceof Error ? error.message : 'Failed to load menu settings.')
    } finally {
      setMenuLoading(false)
    }
  }

  async function publishChanges(): Promise<void> {
    const canPublishCalendar = calendarPublishable
    const skipCalendarReason = dirtyCalendar ? calendarBlockedReason : null

    if (!otherDirty && !canPublishCalendar) {
      if (skipCalendarReason) setCalendarError(skipCalendarReason)
      return
    }

    setPublishing(true)
    if (canPublishCalendar) setCalendarError('')
    try {
      if (dirtyRemoteConfig) {
        const saved = await saveRemoteConfig(remoteConfig)
        setRemoteConfig(saved)
        setDirtyRemoteConfig(false)
      }
      if (dirtyMenu) {
        const saved = await saveMenuSettings(menuSettings)
        setMenuSettings(saved)
        setDirtyMenu(false)
      }
      if (dirtyNotif) {
        const saved = await saveNotificationSettings(notifSettings)
        setNotifSettings(saved)
        setDirtyNotif(false)
      }
      if (dirtyQuotes) {
        const saved = await saveQuotes(quotesConfig)
        setQuotesConfig(saved)
        setDirtyQuotes(false)
      }
    } catch (error) {
      console.error('Failed to publish changes:', error)
      setRemoteConfigError(error instanceof Error ? error.message : 'Failed to publish changes.')
      setPublishing(false)
      return
    }
    if (canPublishCalendar) {
      try {
        const saved = await saveCalendar(calendarConfig)
        setCalendarConfig(saved)
        setDirtyCalendar(false)
      } catch (error) {
        console.error('Failed to publish calendar:', error)
        setCalendarError(error instanceof Error ? error.message : 'Failed to publish calendar.')
      }
    } else if (skipCalendarReason) {
      setCalendarError(skipCalendarReason)
    }
    setPublishing(false)
  }

  function handleRemoteConfigChange(nextConfig: RemoteConfig) {
    setRemoteConfig(nextConfig)
    setDirtyRemoteConfig(true)
  }

  function handleMenuSettingsChange(nextSettings: MenuSettings) {
    setMenuSettings(nextSettings)
    setDirtyMenu(true)
  }

  const handleDragEnd = async (event: DragEndEvent) => {
    const { active, over } = event
    if (!over || active.id === over.id) return

    const activeItem = items.find((i: ContentItem) => i.id === active.id)
    const overItem = items.find((i: ContentItem) => i.id === over.id)
    if (!activeItem || !overItem) return

    const fullSectionItems = items
      .sort((a: ContentItem, b: ContentItem) => (a.displayOrder ?? 0) - (b.displayOrder ?? 0))

    const oldIndex = fullSectionItems.findIndex((i: ContentItem) => i.id === active.id)
    const newIndex = fullSectionItems.findIndex((i: ContentItem) => i.id === over.id)

    const reorderedSection = arrayMove(fullSectionItems, oldIndex, newIndex)

    const updatedItems = reorderedSection.map((item: ContentItem, index: number) => ({
      ...item,
      displayOrder: index,
    }))

    const nextItems = items.map((item: ContentItem) => {
      const updated = updatedItems.find((u: ContentItem) => u.id === item.id)
      return updated || item
    })
    setItems(nextItems)

    try {
      await Promise.all(updatedItems.map((item: ContentItem) => upsertContentItem(item)))
    } catch (error) {
      console.error('Failed to persist new order:', error)
      await loadContentList()
    }
  }

  const handleSaveItem = async (item: ContentItem) => {
    await upsertContentItem(item)
    await loadContentList()
    setEditingItem(null)
    setIsAddingNew(false)
  }

  const handleDeleteItem = async (item: ContentItem) => {
    if (!confirm(`Are you sure you want to permanently delete "${item.titles.en}"?`)) {
      return
    }

    try {
      await deleteContentItem(item.id)
      await loadContentList()
    } catch (error) {
      console.error('Failed to delete item:', error)
      setItemsError('Failed to delete item.')
    }
  }

  function formatTimestampLabel(value: unknown) {
    if (!value) return 'Never published'
    const timestamp = value as any
    if (timestamp?.toDate) {
      return timestamp.toDate().toLocaleString()
    }
    if (timestamp instanceof Date) {
      return timestamp.toLocaleString()
    }
    if (typeof timestamp === 'string') {
      return timestamp
    }
    return 'Recently'
  }

  return (
    <div className="app fade-in">
      <header style={{ marginBottom: '24px' }}>
        <h1 style={{ margin: '0 0 4px' }}>Nitnem Admin</h1>
        <p className="info-text" style={{ margin: 0 }}>Bani Sagar control center</p>
      </header>

      {/* Shared Toolbar */}
      <div className="row spread top-bar" style={{ marginBottom: '24px' }}>
        <div className="stack" style={{ flex: 1, minWidth: 0 }}>
          <span className="eyebrow">Controls</span>
          <div className="row" style={{ gap: '12px', flexWrap: 'wrap' }}>
            <span className="info-text">
              Last Config Update: {formatTimestampLabel(remoteConfig.updatedAt)} | 
              Last Menu Update: {formatTimestampLabel(menuSettings.updatedAt)}
            </span>
            {(otherDirty || dirtyCalendar || calendarFormOpen || changedTranslations > 0) && <span className="badge accent">Unsaved changes</span>}
            {(calendarBlockedReason || calendarError) && (
              <span className="error-text" style={{ marginTop: 0 }}>
                {calendarBlockedReason ?? calendarError}
              </span>
            )}
          </div>
        </div>
        <div className="row" style={{ gap: '12px', flexWrap: 'wrap' }}>
          <button className="secondary" onClick={refreshAll} disabled={remoteConfigLoading || menuLoading || notifLoading || quotesLoading || calendarLoading || translationsLoading || publishing || publishingTranslations}>
            Refresh
          </button>
          <button onClick={() => void publishChanges()} disabled={(!otherDirty && !calendarPublishable) || publishing || remoteConfigLoading || menuLoading || notifLoading || quotesLoading || calendarLoading}>
            {publishing ? 'Publishing...' : 'Publish Changes'}
          </button>
        </div>
      </div>

      <div className="admin-layout">
        <aside className="admin-sidebar card">
          <button
            className={section === 'config' ? '' : 'secondary'}
            onClick={() => selectSection('config')}
          >
            App Config
          </button>
          <button
            className={section === 'content' ? '' : 'secondary'}
            onClick={() => selectSection('content')}
          >
            Content
          </button>
          <button
            className={section === 'menu' ? '' : 'secondary'}
            onClick={() => selectSection('menu')}
          >
            Menu
          </button>
          <button
            className={section === 'notifications' ? '' : 'secondary'}
            onClick={() => selectSection('notifications')}
          >
            Notifications
          </button>
          <button
            className={section === 'quotes' ? '' : 'secondary'}
            onClick={() => selectSection('quotes')}
          >
            Quotes
          </button>
          <button
            className={section === 'calendar' ? '' : 'secondary'}
            onClick={() => selectSection('calendar')}
          >
            Calendar
          </button>
          <button
            className={section === 'translations' ? '' : 'secondary'}
            onClick={() => selectSection('translations')}
          >
            Translations
          </button>
          <button
            className={section === 'support' ? '' : 'secondary'}
            onClick={() => selectSection('support')}
          >
            Support
          </button>
        </aside>
        <main className="stack" style={{ flex: 1 }}>
          {section === 'config' && (
            <div className="stack">
              {remoteConfigError && <div className="card error-text">{remoteConfigError}</div>}
              {remoteConfigLoading ? (
                <div className="card empty-state">Loading configuration...</div>
              ) : (
                <RemoteConfigEditor
                  appConfig={remoteConfig}
                  onChange={handleRemoteConfigChange}
                  saving={publishing}
                  lastPublishedLabel={formatTimestampLabel(remoteConfig.updatedAt)}
                  updatedBy={remoteConfig.updatedBy ?? ''}
                  dirty={dirtyRemoteConfig}
                />
              )}
            </div>
          )}

          {section === 'content' && (
            <div className="stack">
              {(editingItem || isAddingNew) ? (
                <ContentEditor
                  item={editingItem}
                  onSave={handleSaveItem}
                  onClose={() => { setEditingItem(null); setIsAddingNew(false); }}
                />
              ) : (
                <div className="stack">
                  <div className="row spread">
                    <div className="row" style={{ flex: 1 }}>
                      <input
                        style={{ flex: 1, maxWidth: '400px' }}
                        value={search}
                        onChange={(e) => setSearch(e.target.value)}
                        placeholder="Search prayers by title or ID..."
                      />
                      {loadingItems && <span className="info-text">Refreshing...</span>}
                    </div>
                    <button onClick={() => setIsAddingNew(true)}>+ Add Content</button>
                  </div>

                  {itemsError && <div className="card error-text">{itemsError}</div>}

                  {!loadingItems && items.length === 0 && (
                    <div className="card empty-state">
                      No content found. Create your first prayer or YouTube live item!
                    </div>
                  )}

                  <DndContext
                    sensors={sensors}
                    collisionDetection={closestCenter}
                    onDragEnd={handleDragEnd}
                  >
                    <div className="stack" style={{ marginTop: '20px' }}>
                      <h2 style={{ fontSize: '1.2rem' }}>All Content</h2>
                      <SortableContext items={sortedItems.map((i: ContentItem) => i.id)} strategy={verticalListSortingStrategy}>
                        <div className="grid">
                          {sortedItems.map((item: ContentItem) => (
                            <SortableItem key={item.id} item={item} onEdit={() => setEditingItem(item)} onDelete={() => handleDeleteItem(item)} />
                          ))}
                        </div>
                      </SortableContext>
                    </div>
                  </DndContext>
                </div>
              )}
            </div>
          )}
          {section === 'menu' && (
            <div className="stack">
                {menuError && <div className="card error-text">{menuError}</div>}
                {menuLoading ? (
                  <div className="card empty-state">Loading menu settings...</div>
                ) : (
                  <MenuSettingsEditor
                    settings={menuSettings}
                    onChange={handleMenuSettingsChange}
                  />
                )}
            </div>
          )}
          {section === 'notifications' && (
            <div className="stack">
              {notifError && <div className="card error-text">{notifError}</div>}
              {notifLoading ? (
                <div className="card empty-state">Loading notification settings…</div>
              ) : (
                <NotificationsEditor
                  settings={notifSettings}
                  onChange={next => { setNotifSettings(next); setDirtyNotif(true) }}
                  saving={publishing}
                  dirty={dirtyNotif}
                  lastPublishedLabel={formatTimestampLabel(notifSettings.updatedAt)}
                />
              )}
            </div>
          )}
          {section === 'quotes' && (
            <div className="stack">
              {quotesError && <div className="card error-text">{quotesError}</div>}
              {quotesLoading ? (
                <div className="card empty-state">Loading quotes…</div>
              ) : (
                <QuotesEditor
                  config={quotesConfig}
                  onChange={next => { setQuotesConfig(next); setDirtyQuotes(true) }}
                  saving={publishing}
                  dirty={dirtyQuotes}
                  lastPublishedLabel={formatTimestampLabel(quotesConfig.updatedAt)}
                />
              )}
            </div>
          )}
          {section === 'calendar' && (
            <div className="stack">
              {calendarLoading ? (
                <div className="card empty-state">Loading calendar…</div>
              ) : !calendarLoaded ? (
                <div className="card stack" style={{ gap: '12px' }}>
                  <div className="error-text" style={{ marginTop: 0 }}>
                    {calendarError || 'Calendar could not be loaded.'}
                  </div>
                  <div className="row">
                    <button className="secondary" onClick={handleRetryCalendar}>
                      Retry
                    </button>
                  </div>
                </div>
              ) : (
                <>
                  {calendarError && <div className="card error-text">{calendarError}</div>}
                  <CalendarEditor
                    key={calendarLoadEpoch}
                    config={calendarConfig}
                    onChange={handleCalendarChange}
                    onFormOpenChange={handleCalendarFormOpenChange}
                    saving={publishing}
                    dirty={dirtyCalendar}
                    lastPublishedLabel={formatTimestampLabel(calendarConfig.updatedAt)}
                  />
                </>
              )}
            </div>
          )}
          {section === 'translations' && (
            <div className="stack">
              {translationsLoadError && <div className="card error-text">{translationsLoadError}</div>}
              {translationsPublishError && <div className="card error-text">{translationsPublishError}</div>}
              {translationsLoading ? (
                <div className="card empty-state">Loading translations…</div>
              ) : translations && (
                <TranslationsEditor
                  loaded={translations}
                  draft={translationsDraft}
                  onChangeEntry={handleTranslationChange}
                  onPublish={() => void handlePublishTranslations()}
                  publishing={publishingTranslations}
                  publishBlocked={translationsLoadError !== ''}
                  lastPublishedLabel={formatTimestampLabel(translations.updatedAt)}
                />
              )}
            </div>
          )}
          {section === 'support' && <SupportAdminPanel />}
        </main>
      </div>
    </div>
  )
}
