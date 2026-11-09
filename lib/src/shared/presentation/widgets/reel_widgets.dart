import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:mainproject1/views/services/image_caching.dart';

/// A short farmer-facing YouTube Short, played via YouTube's own IFrame
/// Player (package:youtube_player_iframe) — there's no stable direct video
/// file URL to hotlink, so embedding YouTube's own player is the only
/// reliable, ToS-compliant way to show the actual content.
class ReelClip {
  final String label;

  /// The 11-character YouTube video ID (e.g. from youtube.com/watch?v={id}
  /// or youtube.com/shorts/{id}).
  final String youtubeVideoId;

  /// Best-effort language tag ('en', 'hi', 'kn', 'mr') matching the app's
  /// supported locales — detected server-side (see
  /// tool/detect_language.js) from YouTube's own language metadata when
  /// present, falling back to a script heuristic on the title. Used to
  /// let users filter the Reels dashboard by language.
  final String language;

  /// YouTube's own thumbnail CDN — stable and non-expiring.
  String get thumbnailUrl =>
      'https://i.ytimg.com/vi/$youtubeVideoId/hqdefault.jpg';

  const ReelClip({
    required this.youtubeVideoId,
    required this.label,
    this.language = 'en',
  });
}

// The reel catalogue itself is no longer hardcoded here — it's fetched at
// runtime from Firestore (see ReelRepository / ReelsController) and kept
// up to date by tool/fetch_youtube_reels.js, so new clips show up for
// everyone without an app release. See lib/src/features/reels/.

/// Lightweight static tile used in the Reels listing grid — a real YouTube
/// thumbnail with a play icon, not a live video preview. A grid can show
/// many of these at once, so intentionally avoids spinning up a WebView
/// (or several) just to browse; actual playback happens once you tap into
/// the full-screen reel feed.
class ReelListThumb extends StatelessWidget {
  final ReelClip clip;

  const ReelListThumb({super.key, required this.clip});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CachedImageWidget(
            imageUrl: clip.thumbnailUrl,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          ),
          const Center(
            child:
                Icon(Icons.play_circle_fill, color: Colors.white70, size: 40),
          ),
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Text(
              clip.label.tr(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bundled KisanDesk logo shown in place of the Home banner carousel
/// while its content (Firestore-backed reel clips) is still loading — a
/// plain bundled asset renders instantly with no decode/initialization
/// delay of its own, unlike a looping video, which could still show a
/// brief blank gap while the video itself loaded.
class ReelBannerLoadingPlaceholder extends StatelessWidget {
  final double height;

  const ReelBannerLoadingPlaceholder({super.key, required this.height});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Image.asset(
        'assets/NewLogo.png',
        fit: BoxFit.contain,
      ),
    );
  }
}

/// Static preview used for the Home banner carousel tile — just the real
/// YouTube thumbnail plus a play icon. The banner carousel autoplays and
/// can cycle through several clips, so a live video/WebView per tile would
/// be wasteful; tapping the tile opens the full-screen reel feed where
/// actual playback happens.
class ReelBannerPreview extends StatelessWidget {
  final ReelClip clip;

  const ReelBannerPreview({super.key, required this.clip});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CachedImageWidget(
          imageUrl: clip.thumbnailUrl,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
        ),
        const Positioned(
          right: 10,
          bottom: 10,
          child: Icon(Icons.play_circle_fill, color: Colors.white, size: 32),
        ),
      ],
    );
  }
}
