import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/content_item.dart';

class FirebaseContentService {
  final FirebaseFirestore _firestore;

  FirebaseContentService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  Future<List<ContentItem>> fetchContentCatalog() async {
    try {
      final results = await Future.wait([
        _firestore
            .collection('content')
            .where('enabled', isEqualTo: true)
            .get(),
        _firestore
            .collection('content')
            .where('stream_enabled', isEqualTo: true)
            .get(),
      ]);

      final byId = <String, ContentItem>{};
      for (final snapshot in results) {
        for (final doc in snapshot.docs) {
          final item = ContentItem.fromMap(doc.data());
          if (item.enabled && item.titles.en.isNotEmpty) {
            byId[item.id] = item;
          }
        }
      }

      final items = byId.values.toList();

      // Sort by displayOrder ascending - only ordering logic
      items.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

      return items;
    } catch (e) {
      print('Error fetching content catalog: $e');
      return [];
    }
  }

  Future<ContentItem?> fetchContentById(String id) async {
    try {
      final doc = await _firestore.collection('content').doc(id).get();
      if (doc.exists && doc.data() != null) {
        return ContentItem.fromMap(doc.data()!);
      }
    } catch (e) {
      print('Error fetching content by id: $e');
    }
    return null;
  }
}
