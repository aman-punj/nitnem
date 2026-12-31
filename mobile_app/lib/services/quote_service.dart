import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/quote_model.dart';
import 'shared_prefs_service.dart';

class QuoteService {
  /// App text keys for the quotes shown when none could be loaded.
  static const fallbackKeys = [
    'quote.fallback_1',
    'quote.fallback_2',
    'quote.fallback_3',
    'quote.fallback_4',
  ];

  final FirebaseFirestore _firestore;

  QuoteService({FirebaseFirestore? firestoreInstance})
      : _firestore = firestoreInstance ?? FirebaseFirestore.instance;

  /// Empty when there are no published or saved quotes.
  Future<List<QuoteModel>> fetchQuotes() async {
    try {
      final doc = await _firestore.collection('app_config').doc('quotes').get();
      if (doc.exists && doc.data() != null) {
        final raw = doc.data()!['quotes'] as List<dynamic>?;
        if (raw != null && raw.isNotEmpty) {
          final quotes = raw
              .whereType<Map<String, dynamic>>()
              .map(QuoteModel.fromMap)
              .where((q) => q.text.isNotEmpty)
              .toList();
          if (quotes.isNotEmpty) {
            await SharedPrefsService.cacheQuotes(
              quotes.map((q) => q.toMap()).toList(),
            );
            return quotes;
          }
        }
      }
    } catch (e) {
      debugPrint('QuoteService fetch error: $e');
    }

    // Use the quotes saved from the last successful fetch.
    final cached = SharedPrefsService.getCachedQuotes();
    if (cached != null && cached.isNotEmpty) {
      return cached
          .map(QuoteModel.fromMap)
          .where((q) => q.text.isNotEmpty)
          .toList();
    }
    return [];
  }
}
