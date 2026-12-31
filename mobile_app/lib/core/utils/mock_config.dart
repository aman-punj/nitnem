import 'package:flutter/foundation.dart';

/// Whether the app should use local JSON mock data instead of Firebase
/// Firestore.
///
/// Turn it on for local development with:
///
///     flutter run --dart-define=USE_MOCK_DATA=true
///
/// It defaults to off. It can never be on in release builds, because
/// [kDebugMode] is false there.
///
/// This matters because opening the app on live data can make it call the
/// live backend's /sync-hukamnama endpoint, which can send a real
/// notification to users. Mock mode avoids that path.
bool get useMockData =>
    kDebugMode && const bool.fromEnvironment('USE_MOCK_DATA');
