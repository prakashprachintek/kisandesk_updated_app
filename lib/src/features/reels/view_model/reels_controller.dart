import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../../shared/presentation/widgets/reel_widgets.dart';
import '../data/reel_repository.dart';

/// Single source of truth for the reel catalogue, shared by the Home
/// banner, the Reels dashboard grid, and the full-screen swipe feed — kept
/// as one GetX singleton (registered in DependencyInjection) so all three
/// read the same fetched list instead of each hitting Firestore on its own.
///
/// Falls back to the last successful fetch (cached in Hive) when Firestore
/// is unreachable, so the reels screen still works offline/on a flaky
/// connection instead of going blank.
class ReelsController extends GetxController {
  static const _cacheBoxName = 'reels_cache';
  static const _cacheKey = 'clips';

  final ReelRepository _repository;

  ReelsController(this._repository);

  final clips = <ReelClip>[].obs;
  final isLoading = true.obs;
  final errorMessage = RxnString();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    isLoading.value = true;
    errorMessage.value = null;
    try {
      await Hive.initFlutter();
      final box = await Hive.openBox(_cacheBoxName);

      final fetched = await _repository.fetchAll();
      if (fetched.isEmpty) {
        throw StateError('No reels found in Firestore');
      }
      clips.assignAll(fetched);
      await box.put(_cacheKey, [
        for (final clip in fetched)
          {'id': clip.youtubeVideoId, 'label': clip.label},
      ]);
    } catch (e) {
      final box = await Hive.openBox(_cacheBoxName);
      final cached = box.get(_cacheKey) as List<dynamic>?;
      if (cached != null && cached.isNotEmpty) {
        clips.assignAll([
          for (final raw in cached.cast<Map>())
            ReelClip(
              youtubeVideoId: raw['id'] as String,
              label: raw['label'] as String,
            ),
        ]);
      } else {
        errorMessage.value = 'Could_not_load_reels';
      }
    } finally {
      isLoading.value = false;
    }
  }

  /// A fresh shuffled ordering (indexes into [clips]) each time it's
  /// called — used by the dashboard grid and the Home banner so repeat
  /// visits don't show the same lineup.
  List<int> shuffledOrder() =>
      List.generate(clips.length, (i) => i)..shuffle();
}
