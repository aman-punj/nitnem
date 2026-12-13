enum ContentType { prayer, youtube_live, shabad, audio_stream }

ContentType contentTypeFromString(String? value) {
  switch (value) {
    case 'youtube_live':
      return ContentType.youtube_live;
    case 'shabad':
      return ContentType.shabad;
    case 'audio_stream':
      return ContentType.audio_stream;
    case 'prayer':
    default:
      return ContentType.prayer;
  }
}

String contentTypeToString(ContentType type) {
  switch (type) {
    case ContentType.youtube_live:
      return 'youtube_live';
    case ContentType.shabad:
      return 'shabad';
    case ContentType.audio_stream:
      return 'audio_stream';
    case ContentType.prayer:
      return 'prayer';
  }
}

class LocalizedTitles {
  final String en;
  final String pa;
  final String hi;

  const LocalizedTitles({
    required this.en,
    required this.pa,
    required this.hi,
  });

  factory LocalizedTitles.fromMap(Map<String, dynamic> map) {
    return LocalizedTitles(
      en: map['en'] ?? '',
      pa: map['pa'] ?? '',
      hi: map['hi'] ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'en': en,
      'pa': pa,
      'hi': hi,
    };
  }

  String getForLanguage(String languageCode) {
    switch (languageCode) {
      case 'pa':
      case 'pn':
        return pa;
      case 'hi':
        return hi;
      case 'en':
      default:
        return en;
    }
  }
}

class VersionedFile {
  final String url;
  final int version;

  const VersionedFile({
    required this.url,
    required this.version,
  });

  factory VersionedFile.fromMap(Map<String, dynamic> map) {
    return VersionedFile(
      url: map['url'] ?? '',
      version: map['version'] ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'url': url,
      'version': version,
    };
  }
}

class PrayerTrack {
  final String id;
  final String title;
  final VersionedFile? audio;
  final Map<String, VersionedFile> transcripts;

  const PrayerTrack({
    required this.id,
    required this.title,
    this.audio,
    required this.transcripts,
  });

  factory PrayerTrack.fromMap(Map<String, dynamic> map) {
    final transcriptMap = <String, VersionedFile>{};
    if (map['transcripts'] != null) {
      (map['transcripts'] as Map<String, dynamic>).forEach((key, value) {
        transcriptMap[key] = VersionedFile.fromMap(value);
      });
    }

    return PrayerTrack(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      audio: map['audio'] != null ? VersionedFile.fromMap(map['audio']) : null,
      transcripts: transcriptMap,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'audio': audio?.toMap(),
      'transcripts':
          transcripts.map((key, value) => MapEntry(key, value.toMap())),
    };
  }
}

class ContentItem {
  final String id;
  final ContentType type;
  final LocalizedTitles titles;
  final bool enabled;
  final String activeTrackId;
  final Map<String, PrayerTrack> tracks;
  final String? youtubeUrl;
  final String? audioUrl;
  final String? artist;
  final String? sourceName;
  final int? durationSeconds;
  final String? thumbnail;
  final String? iconUrl;
  final String? iconKey;
  final String categoryId;
  final int displayOrder;

  const ContentItem({
    required this.id,
    required this.type,
    required this.titles,
    required this.enabled,
    this.activeTrackId = '',
    this.tracks = const {},
    this.youtubeUrl,
    this.audioUrl,
    this.artist,
    this.sourceName,
    this.durationSeconds,
    this.thumbnail,
    this.iconUrl,
    this.iconKey,
    this.categoryId = 'uncategorized',
    this.displayOrder = 100,
  });

  bool get isOnlineAudio =>
      type == ContentType.shabad || type == ContentType.audio_stream;

  bool get isLiveAudio => type == ContentType.audio_stream;

  String get resolvedAudioUrl {
    if (audioUrl != null && audioUrl!.trim().isNotEmpty) {
      return audioUrl!.trim();
    }
    if (tracks.isNotEmpty) {
      final track = tracks[activeTrackId] ?? tracks.values.first;
      final trackUrl = track.audio?.url;
      if (trackUrl != null && trackUrl.trim().isNotEmpty) {
        return trackUrl.trim();
      }
    }
    return '';
  }

  factory ContentItem.fromMap(Map<String, dynamic> map) {
    final type = contentTypeFromString(map['type'] as String?);

    final trackMap = <String, PrayerTrack>{};
    if (map['tracks'] != null) {
      (map['tracks'] as Map<String, dynamic>).forEach((key, value) {
        trackMap[key] = PrayerTrack.fromMap(value);
      });
    }

    final rawAudioUrl = (map['audio_url'] ?? map['audioUrl']) as String?;
    final rawSourceName = (map['source_name'] ?? map['sourceName']) as String?;
    final rawDuration = map['duration_seconds'] ?? map['durationSeconds'];
    final isStreamType =
        type == ContentType.shabad || type == ContentType.audio_stream;
    final effectiveEnabled = isStreamType
        ? ((map['stream_enabled'] as bool?) ?? (map['enabled'] as bool?) ?? false)
        : ((map['enabled'] as bool?) ?? true);

    return ContentItem(
      id: map['id'] ?? '',
      type: type,
      titles: LocalizedTitles.fromMap(map['titles'] ?? {}),
      enabled: effectiveEnabled,
      activeTrackId: map['active_track'] ?? '',
      tracks: trackMap,
      youtubeUrl: map['youtube_url'],
      audioUrl: rawAudioUrl,
      artist: map['artist'] as String?,
      sourceName: rawSourceName,
      durationSeconds: rawDuration is num ? rawDuration.toInt() : null,
      thumbnail: map['thumbnail'],
      iconUrl: map['iconUrl'] as String?,
      iconKey: map['iconKey'] as String?,
      categoryId: map['categoryId'] ?? 'uncategorized',
      displayOrder: map['displayOrder'] ?? 100,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'type': contentTypeToString(type),
      'titles': titles.toMap(),
      // Keep `enabled: false` for stream types so legacy Play Store builds
      // querying `enabled == true` never load shabad/audio_stream docs.
      'enabled': isOnlineAudio ? false : enabled,
      if (isOnlineAudio) 'stream_enabled': enabled,
      'active_track': activeTrackId,
      'tracks': tracks.map((key, value) => MapEntry(key, value.toMap())),
      'youtube_url': youtubeUrl,
      if (audioUrl != null) 'audio_url': audioUrl,
      if (artist != null) 'artist': artist,
      if (sourceName != null) 'source_name': sourceName,
      if (durationSeconds != null) 'duration_seconds': durationSeconds,
      'thumbnail': thumbnail,
      if (iconUrl != null) 'iconUrl': iconUrl,
      if (iconKey != null) 'iconKey': iconKey,
      'categoryId': categoryId,
      'displayOrder': displayOrder,
    };
  }
}
