import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../shared/presentation/widgets/reel_widgets.dart';

/// Reads the farmer-facing reel catalogue from the `reels` Firestore
/// collection. Nothing here is hardcoded — clips are added/removed purely
/// by writing documents to Firestore (see tool/fetch_youtube_reels.js),
/// with no app release required.
///
/// Expected document shape:
///   { "youtubeVideoId": "e5RIk5IyvHw", "label": "Some Short's Title",
///     "language": "kn" }
class ReelRepository {
  final FirebaseFirestore _firestore;

  ReelRepository(this._firestore);

  Future<List<ReelClip>> fetchAll() async {
    final snapshot = await _firestore.collection('reels').get();
    return [
      for (final doc in snapshot.docs)
        if (doc.data()['youtubeVideoId'] is String)
          ReelClip(
            youtubeVideoId: doc.data()['youtubeVideoId'] as String,
            label: (doc.data()['label'] as String?) ?? doc.id,
            language: (doc.data()['language'] as String?) ?? 'en',
          ),
    ];
  }
}
