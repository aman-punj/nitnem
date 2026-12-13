export type ContentType = 'prayer' | 'youtube_live' | 'shabad' | 'audio_stream'

export type LocalizedTitles = {
  en: string
  pa: string
  hi: string
}

export type VersionedFile = {
  url: string
  version: number
}

export type PrayerTrack = {
  id: string
  title: string
  audio?: VersionedFile
  transcripts: {
    pa?: VersionedFile
    hi?: VersionedFile
    en?: VersionedFile
  }
  duration?: number
}

export type PrayerContentData = {
  id: string
  type: 'prayer'
  titles: LocalizedTitles
  enabled: boolean
  active_track: string
  tracks: Record<string, PrayerTrack>
  iconUrl?: string
  categoryId?: string
  displayOrder: number
  updated_at?: unknown
}

export type YoutubeLiveContentData = {
  id: string
  type: 'youtube_live'
  titles: LocalizedTitles
  youtube_url: string
  enabled: boolean
  thumbnail?: string
  categoryId?: string
  displayOrder: number
  updated_at?: unknown
}

export type ShabadContentData = {
  id: string
  type: 'shabad'
  titles: LocalizedTitles
  audio_url: string
  artist?: string
  source_name?: string
  duration_seconds?: number
  enabled: boolean
  stream_enabled?: boolean
  thumbnail?: string
  iconUrl?: string
  categoryId?: string
  displayOrder: number
  updated_at?: unknown
}

export type AudioStreamContentData = {
  id: string
  type: 'audio_stream'
  titles: LocalizedTitles
  audio_url: string
  artist?: string
  source_name?: string
  enabled: boolean
  stream_enabled?: boolean
  thumbnail?: string
  iconUrl?: string
  categoryId?: string
  displayOrder: number
  updated_at?: unknown
}

export type ContentItem =
  | PrayerContentData
  | YoutubeLiveContentData
  | ShabadContentData
  | AudioStreamContentData

export function isContentEnabled(item: ContentItem): boolean {
  if (item.type === 'shabad' || item.type === 'audio_stream') {
    return item.stream_enabled ?? item.enabled
  }
  return item.enabled
}

export function contentDisplayTitle(item: ContentItem): string {
  return item.titles.en || item.id
}
