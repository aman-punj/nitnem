int? _parseOptionalInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

Map<String, dynamic> _asStringMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

class AppConfig {
  final Versions versions;
  final Messages messages;
  final Maintenance maintenance;
  final StoreUrl storeUrl;
  final Features features;
  final String backendUrl;
  final TranslationsConfig? translations;

  const AppConfig({
    required this.versions,
    required this.messages,
    required this.maintenance,
    required this.storeUrl,
    required this.features,
    this.backendUrl = '',
    this.translations,
  });

  factory AppConfig.fromMap(Map<String, dynamic> map) {
    return AppConfig(
      versions: Versions.fromMap(_asStringMap(map['versions'])),
      messages: Messages.fromMap(_asStringMap(map['messages'])),
      maintenance: Maintenance.fromMap(_asStringMap(map['maintenance'])),
      storeUrl: StoreUrl.fromMap(_asStringMap(map['storeUrl'])),
      features: Features.fromMap(_asStringMap(map['features'])),
      backendUrl: (map['backendUrl'] as String?) ?? '',
      translations: TranslationsConfig.fromMap(_asStringMap(map['translations'])),
    );
  }
}

/// Where the published app text is, and which version it is.
class TranslationsConfig {
  final String url;
  final int version;

  const TranslationsConfig({required this.url, required this.version});

  static TranslationsConfig? fromMap(Map<String, dynamic> map) {
    final url = map['url'];
    final version = _parseOptionalInt(map['version']);
    if (url is! String || url.isEmpty || version == null) return null;
    return TranslationsConfig(url: url, version: version);
  }
}

class Versions {
  final int latest;
  final int? minorUpdate;
  final int? forceUpdate;

  const Versions({
    required this.latest,
    this.minorUpdate,
    this.forceUpdate,
  });

  factory Versions.fromMap(Map<String, dynamic> map) {
    return Versions(
      latest: _parseOptionalInt(map['latest']) ?? 0,
      minorUpdate: _parseOptionalInt(map['minorUpdate']),
      forceUpdate: _parseOptionalInt(map['forceUpdate']),
    );
  }
}

class Messages {
  final UpdateMessage? minorUpdate;
  final UpdateMessage? forceUpdate;
  final UpdateMessage? maintenance;

  const Messages({
    this.minorUpdate,
    this.forceUpdate,
    this.maintenance,
  });

  factory Messages.fromMap(Map<String, dynamic> map) {
    final minorMap = _asStringMap(map['minorUpdate']);
    final forceMap = _asStringMap(map['forceUpdate']);
    final maintenanceMap = _asStringMap(map['maintenance']);
    return Messages(
      minorUpdate: map['minorUpdate'] != null ? UpdateMessage.fromMap(minorMap) : null,
      forceUpdate: map['forceUpdate'] != null ? UpdateMessage.fromMap(forceMap) : null,
      maintenance: map['maintenance'] != null ? UpdateMessage.fromMap(maintenanceMap) : null,
    );
  }
}

class UpdateMessage {
  final String title;
  final String body;
  final String primaryButton;
  final String? secondaryButton;

  const UpdateMessage({
    required this.title,
    required this.body,
    required this.primaryButton,
    this.secondaryButton,
  });

  factory UpdateMessage.fromMap(Map<String, dynamic> map) {
    return UpdateMessage(
      title: (map['title'] as String?) ?? '',
      body: (map['body'] as String?) ?? '',
      primaryButton: (map['primaryButton'] as String?) ?? '',
      secondaryButton: map['secondaryButton'] as String?,
    );
  }
}

class Maintenance {
  final bool enabled;

  const Maintenance({
    required this.enabled,
  });

  factory Maintenance.fromMap(Map<String, dynamic> map) {
    return Maintenance(
      enabled: map['enabled'] == true,
    );
  }
}

class StoreUrl {
  final String android;
  final String ios;

  const StoreUrl({
    required this.android,
    required this.ios,
  });

  factory StoreUrl.fromMap(Map<String, dynamic> map) {
    return StoreUrl(
      android: (map['android'] ?? '') as String,
      ios: (map['ios'] ?? '') as String,
    );
  }
}

class Features {
  final bool hukamnamaEnabled;
  final bool kofiEnabled;

  const Features({
    required this.hukamnamaEnabled,
    required this.kofiEnabled,
  });

  factory Features.fromMap(Map<String, dynamic> map) {
    return Features(
      hukamnamaEnabled: map['hukamnamaEnabled'] as bool? ?? true,
      kofiEnabled: map['kofiEnabled'] as bool? ?? false,
    );
  }
}

class Menu {
  final List<String> enabledItems;

  const Menu({required this.enabledItems});

  factory Menu.fromMap(Map<String, dynamic> map) {
    return Menu(
      enabledItems: (map['enabledItems'] as List<dynamic>?)?.map((e) => e as String).toList() ?? [],
    );
  }
}
