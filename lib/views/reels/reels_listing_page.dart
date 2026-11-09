import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
// GetX's own `Trans.tr()` extension on String collides with
// easy_localization's — hide it so 'foo'.tr() unambiguously resolves to
// easy_localization (the one used everywhere else in this file/app).
import 'package:get/get.dart' hide Trans;

import '../../src/features/reels/view_model/reels_controller.dart';
import '../../src/shared/presentation/widgets/reel_widgets.dart';
import 'reels_page.dart';

/// Searchable grid of every reel — tapping one opens the full-screen
/// vertical reel feed ([ReelsPage]) jumped to that clip.
class ReelsListingPage extends StatefulWidget {
  const ReelsListingPage({super.key});

  @override
  State<ReelsListingPage> createState() => _ReelsListingPageState();
}

class _ReelsListingPageState extends State<ReelsListingPage> {
  static const _languageOptions = <String, String>{
    'kn': 'ಕನ್ನಡ',
    'hi': 'हिंदी',
    'mr': 'मराठी',
  };

  final ReelsController _controller = Get.find<ReelsController>();

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // null = no filter ("All languages") — the default, so a user opening
  // the dashboard sees everything rather than only their app's locale.
  String? _selectedLanguage;

  // Re-shuffled once per page visit (the first time clips are available),
  // so the dashboard shows a fresh order each visit instead of the same
  // clips up top every time. Indexes (not the clips themselves) are
  // shuffled so they still point at the right entry in the controller's
  // clip list when a tile is tapped into the full-screen ReelsPage.
  List<int>? _shuffledIndexes;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<int> _filteredIndexes(List<ReelClip> allClips) {
    _shuffledIndexes ??= List.generate(allClips.length, (i) => i)..shuffle();
    final order = _shuffledIndexes!;
    final query = _searchQuery.trim().toLowerCase();
    final language = _selectedLanguage;
    return [
      for (final i in order)
        if ((language == null || allClips[i].language == language) &&
            (query.isEmpty ||
                allClips[i].label.tr().toLowerCase().contains(query)))
          i,
    ];
  }

  Widget _buildLanguageFilterRow() {
    Widget chip(String? code, String label) {
      final selected = _selectedLanguage == code;
      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _selectedLanguage = code),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            chip(null, 'All'),
            for (final entry in _languageOptions.entries)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: chip(entry.key, entry.value),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: SizedBox(
            height: 40,
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search_Reels'.tr(),
                hintStyle: const TextStyle(color: Colors.white70),
                prefixIcon: const Icon(Icons.search, color: Colors.white),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white.withOpacity(0.2),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(20),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
        ),
      ),
      body: Obx(() {
        if (_controller.isLoading.value && _controller.clips.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (_controller.clips.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    (_controller.errorMessage.value ?? 'No_Reels_found').tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16, color: Colors.grey),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _controller.load,
                    child: Text('Retry'.tr()),
                  ),
                ],
              ),
            ),
          );
        }

        final allClips = _controller.clips;
        final indexes = _filteredIndexes(allClips);

        return Column(
          children: [
            _buildLanguageFilterRow(),
            Expanded(
              child: indexes.isEmpty
                  ? Center(
                      child: Text(
                        'No_Reels_found'.tr(),
                        style:
                            const TextStyle(fontSize: 16, color: Colors.grey),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: indexes.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        childAspectRatio: 9 / 16,
                      ),
                      itemBuilder: (context, gridIndex) {
                        final clipIndex = indexes[gridIndex];
                        final clip = allClips[clipIndex];
                        return GestureDetector(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              // Passing the same (possibly search/language
                              // -filtered) shuffled order the grid is
                              // showing means swiping in the full-screen
                              // feed continues that same tour instead of
                              // falling back to raw clip order.
                              builder: (_) => ReelsPage(
                                initialIndex: gridIndex,
                                order: indexes,
                              ),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: ReelListThumb(clip: clip),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      }),
    );
  }
}
