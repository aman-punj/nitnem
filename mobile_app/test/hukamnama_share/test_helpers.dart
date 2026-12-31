import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/core/hukamnama_share/share_image_layout.dart';
import 'package:nitnem/models/hukamnama_model.dart';

bool _fontsLoaded = false;

/// Loads the real bundled Mukta Mahee font weights for accurate text metrics.
Future<void> loadShareImageTestFonts() async {
  if (_fontsLoaded) return;
  final loader = FontLoader(ShareImageMetrics.fontFamily);
  for (final path in const [
    'assets/fonts/MuktaMahee-Regular.ttf',
    'assets/fonts/MuktaMahee-Medium.ttf',
    'assets/fonts/MuktaMahee-SemiBold.ttf',
    'assets/fonts/MuktaMahee-Bold.ttf',
  ]) {
    final bytes = File(path).readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
  _fontsLoaded = true;
}

/// Serves bundled Mukta Mahee weights to `google_fonts` lookups for Inter in
/// offline tests so `SacredTypography` never hits the network or fails tests.
void stubGoogleFontsWithMuktaMahee() {
  const map = <String, String>{
    'Inter-Regular.ttf': 'assets/fonts/MuktaMahee-Regular.ttf',
    'Inter-Medium.ttf': 'assets/fonts/MuktaMahee-Medium.ttf',
    'Inter-SemiBold.ttf': 'assets/fonts/MuktaMahee-SemiBold.ttf',
    'Inter-Bold.ttf': 'assets/fonts/MuktaMahee-Bold.ttf',
    'PlayfairDisplay-Regular.ttf': 'assets/fonts/MuktaMahee-Regular.ttf',
    'PlayfairDisplay-Medium.ttf': 'assets/fonts/MuktaMahee-Medium.ttf',
    'PlayfairDisplay-SemiBold.ttf': 'assets/fonts/MuktaMahee-SemiBold.ttf',
    'PlayfairDisplay-Bold.ttf': 'assets/fonts/MuktaMahee-Bold.ttf',
  };
  final manifest = <String, List<Map<String, Object>>>{
    for (final key in map.keys)
      key: [
        {'asset': key},
      ],
  };
  final encodedManifest = const StandardMessageCodec().encodeMessage(manifest);

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler('flutter/assets', (message) async {
    if (message == null) return null;
    final key = utf8.decode(
      message.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes),
    );
    if (key == 'AssetManifest.bin') {
      return encodedManifest;
    }
    if (key == 'AssetManifest.json') {
      final jsonMap = {
        for (final k in map.keys) k: [k],
      };
      return ByteData.sublistView(utf8.encode(jsonEncode(jsonMap)));
    }
    final mappedPath = map[key];
    if (mappedPath != null) {
      return ByteData.sublistView(File(mappedPath).readAsBytesSync());
    }
    final file = File(key);
    if (file.existsSync()) {
      return ByteData.sublistView(file.readAsBytesSync());
    }
    return null;
  });
}

/// Loads all fixture Hukamnamas from test/hukamnama_share/fixtures/hukamnamas.json.
Map<String, HukamnamaModel> loadHukamnamaFixtures() {
  final raw = File('test/hukamnama_share/fixtures/hukamnamas.json')
      .readAsStringSync();
  final decoded = jsonDecode(raw) as Map<String, dynamic>;
  return {
    for (final entry in decoded.entries)
      entry.key: HukamnamaModel.fromMap(entry.value as Map<String, dynamic>),
  };
}
