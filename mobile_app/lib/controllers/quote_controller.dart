import 'dart:math';
import 'package:get/get.dart';
import '../models/quote_model.dart';
import '../services/localization_service.dart';
import '../services/quote_service.dart';

class QuoteController extends GetxController {
  final QuoteService _service;

  final _homeQuote = Rxn<QuoteModel>();
  final _settingsQuote = Rxn<QuoteModel>();
  final _fallbackKeys = <String>[].obs;

  QuoteController({QuoteService? service})
      : _service = service ?? QuoteService();

  /// Quote shown at the bottom of the home screen.
  QuoteModel get homeQuote => _homeQuote.value ?? _fallbackQuote(0);

  /// Quote shown at the bottom of the settings screen.
  QuoteModel get quote => _settingsQuote.value ?? _fallbackQuote(1);

  /// Translated when read, so it follows a language change.
  QuoteModel _fallbackQuote(int index) => QuoteModel(
        text: index < _fallbackKeys.length ? tr(_fallbackKeys[index]) : '',
      );

  @override
  void onInit() {
    super.onInit();
    _load();
  }

  Future<void> _load() async {
    final quotes = await _service.fetchQuotes();
    if (quotes.isEmpty) {
      _fallbackKeys.value = List.of(QuoteService.fallbackKeys)
        ..shuffle(Random());
      return;
    }
    final shuffled = List<QuoteModel>.from(quotes)..shuffle(Random());
    _homeQuote.value = shuffled[0];
    // Only assign a settings quote if we have at least 2, ensuring they differ.
    if (shuffled.length > 1) {
      _settingsQuote.value = shuffled[1];
    }
  }

  Future<void> refreshQuotes() async {
    await _load();
  }
}
