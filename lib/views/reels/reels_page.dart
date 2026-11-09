import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../../src/features/reels/view_model/reels_controller.dart';
import '../../src/shared/presentation/widgets/reel_widgets.dart';
import '../services/image_caching.dart';

const String _kPlayStoreUrl =
    'https://play.google.com/store/apps/details?id=com.prachintek.kisandesk';

/// Full-screen vertical reel feed — swipe up/down to move between clips,
/// TikTok/Shorts-style. Pass [initialIndex] to jump straight to a specific
/// clip. Pass [order] to control which clips appear and in what sequence
/// (e.g. the shuffled order shown on the Reels dashboard); [initialIndex]
/// is then a position within [order], not a raw index into the clip list.
/// When [order] is omitted it defaults to the natural 0..N-1 sequence, so
/// callers that already work with raw clip indices
/// (e.g. the Home banner carousel) don't need to change. Clips come from
/// the shared [ReelsController] (Firestore-backed), so this screen assumes
/// they're already loaded by the time it's pushed — both callers only
/// navigate here once the controller's clip list is non-empty.
///
/// [YoutubePlayerParams.showControls] is set to false (see
/// [_controllerFor]), which hides YouTube's native control bar entirely —
/// settings, captions, volume, and the title/channel overlay — via the
/// IFrame Player API's `controls=0`. That still leaves the play/pause
/// tap target, which our own controlsBuilder overlay replaces instead
/// (see below).
///
/// This screen deliberately does *not* use [PageView] to move between
/// clips (a sliding page-transition animation), even though that was
/// tried. On mobile, the plugin doesn't render its WebView inline in our
/// widget tree — it renders into its own [OverlayPortal], a layer
/// composited *above* the entire normal widget tree, tracking a
/// placeholder in our tree via a [LayerLink] (see the `isMobile` branch
/// of `_YoutubePlayerState.build()` in youtube_player_iframe). That
/// tracking does not reliably stay in sync with a [PageView]'s scroll
/// *animation* — the practical symptom was a frozen sliver of the
/// outgoing clip's video staying pinned at the top of the screen instead
/// of sliding away with the rest of that page during a swipe. A swipe
/// swaps [_currentPosition] via [setState] — an instant cut, not a
/// slide — so no video widget ever needs to track a moving target.
///
/// The clip at `_currentPosition + 1` is kept mounted too (see
/// [_mountedPositions]), just invisible ([Opacity] 0 + [IgnorePointer]),
/// so its WebView and the YouTube IFrame handshake — the slow part of
/// starting a clip — are already warming up in the background before the
/// user swipes to it, instead of only starting cold at the moment of the
/// swipe. Critically, this preload widget is never animated or moved
/// (its Stack position is exactly as static as the current one's), which
/// is what makes it safe despite the PageView/OverlayPortal problem
/// above: that bug was specifically about *animated* position tracking
/// during a scroll, not about having a second mounted player per se.
/// Only the forward direction is preloaded (not `_currentPosition - 1`)
/// to limit how many WebViews are ever alive at once — swiping backward
/// still cold-starts.
///
/// The swipe gesture itself is a [GestureDetector] passed via the
/// plugin's `controlsBuilder` parameter (see [_handleVideoSwipe]) — that
/// param renders *inside the same overlay* as the WebView, stacked
/// directly on top of it, so it reliably wins hit-testing (a
/// [GestureDetector] wrapping [YoutubePlayer] directly, or placed as a
/// sibling "in front of" it in the local widget tree, does not — neither
/// actually lives in the same overlay as the real WebView). That also
/// means the video's native tap-to-reveal-controls chrome is unreachable,
/// so tapping is reimplemented by hand (toggling play/pause via the
/// controller — see [_toggleTapPlayback]) instead.
class ReelsPage extends StatefulWidget {
  final int initialIndex;
  final List<int>? order;

  const ReelsPage({super.key, this.initialIndex = 0, this.order});

  @override
  State<ReelsPage> createState() => _ReelsPageState();
}

class _ReelsPageState extends State<ReelsPage> with WidgetsBindingObserver {
  final ReelsController _reelsController = Get.find<ReelsController>();

  late final List<int> _order;
  late int _currentPosition;
  final Map<int, YoutubePlayerController> _controllers = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _order =
        widget.order ?? List.generate(_reelsController.clips.length, (i) => i);
    _currentPosition = widget.initialIndex;
    WidgetsBinding.instance.addPostFrameCallback((_) => _playCurrent());
  }

  ReelClip _clipAt(int position) => _reelsController.clips[_order[position]];

  /// Which positions should have a mounted (WebView-backed) controller
  /// right now: the current clip, plus the next one so it's already
  /// warming up. See the class doc comment for why this is safe despite
  /// the PageView/OverlayPortal issue that ruled out true preloading via
  /// PageView.allowImplicitScrolling.
  Set<int> get _mountedPositions {
    final next = _currentPosition + 1;
    return {
      _currentPosition,
      if (next < _order.length) next,
    };
  }

  YoutubePlayerController _controllerFor(int position) {
    return _controllers.putIfAbsent(
      position,
      () => YoutubePlayerController.fromVideoId(
        videoId: _clipAt(position).youtubeVideoId,
        // Never autoplay at creation time — a controller created here to
        // preload the *next* clip must stay silent/paused until it
        // actually becomes current (see _playCurrent), otherwise it'd
        // start playing (and making sound) in the background before the
        // user has swiped to it.
        autoPlay: false,
        params: const YoutubePlayerParams(
          showFullscreenButton: false,
          loop: true,
          mute: false,
          // Maps to the IFrame Player API's controls=0 — hides YouTube's
          // native control bar entirely: settings (gear), captions (CC),
          // volume, and the title/channel overlay, none of which fit a
          // reels-style feed. Since our own controlsBuilder overlay
          // already handles tap-to-play/pause and swipe, nothing is lost
          // by turning this off.
          showControls: false,
          showVideoAnnotations: false,
        ),
      ),
    );
  }

  /// Calls playVideo() once [controller] has actually finished loading
  /// the specific video, instead of firing it blindly after one frame.
  ///
  /// Every controller here is created with autoPlay: false, which uses
  /// cueVideoById() internally rather than loadVideoById() — the video
  /// still has to finish loading before playVideo() has any effect, and
  /// the plugin's own readiness gate (JsBridge — see class doc comment)
  /// only covers the *player* being ready, not this *specific video*
  /// having finished cueing. Swiping to an already-preloaded clip works
  /// because it's had seconds to finish cueing while sitting invisible;
  /// the very first clip shown when this screen opens has had none, so a
  /// playVideo() call fired one frame after creation was landing before
  /// cueing completed and being silently ignored by the player. Waiting
  /// for the first real state transition (away from `unknown`, the
  /// initial "nothing loaded yet" state) is what YouTube's own IFrame API
  /// uses to signal a video has finished cueing.
  Future<void> _playWhenReady(
    YoutubePlayerController controller,
    int position,
  ) async {
    if (controller.value.playerState == PlayerState.unknown) {
      await controller.stream
          .firstWhere((value) => value.playerState != PlayerState.unknown)
          .timeout(const Duration(seconds: 10),
              onTimeout: () => controller.value);
    }
    if (!mounted || _currentPosition != position) return;
    controller.playVideo();
  }

  void _playCurrent() {
    if (!mounted) return;
    final position = _currentPosition;
    _playWhenReady(_controllerFor(position), position);
  }

  void _evictFarControllers() {
    final keep = _mountedPositions;
    final stale = _controllers.keys.where((p) => !keep.contains(p)).toList();
    for (final p in stale) {
      _controllers.remove(p)?.close();
    }
  }

  void _goTo(int position) {
    if (position < 0 ||
        position >= _order.length ||
        position == _currentPosition) {
      return;
    }
    _controllers[_currentPosition]?.pauseVideo();
    setState(() => _currentPosition = position);
    _evictFarControllers();
    // The controller for the new position always needs an explicit
    // playVideo() call (autoPlay is always false at creation — see
    // _controllerFor — so a preloading controller doesn't play/make
    // sound before it's actually current). _playCurrent -> _playWhenReady
    // handles waiting for it to actually be ready if it wasn't already
    // preloaded (e.g. a backward swipe).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _currentPosition != position) return;
      _playCurrent();
    });
  }

  void _handleVideoSwipe(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity.abs() < 300) return;
    _goTo(velocity.isNegative ? _currentPosition + 1 : _currentPosition - 1);
  }

  void _toggleTapPlayback(int position) {
    final controller = _controllers[position];
    if (controller == null) return;
    if (controller.value.playerState == PlayerState.playing) {
      controller.pauseVideo();
    } else {
      controller.playVideo();
    }
  }

  void _shareApp() {
    Share.share(
      'Check out KisanDesk — the farming marketplace app! '
      'Download it here: $_kPlayStoreUrl',
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _controllers[_currentPosition]?.pauseVideo();
    } else if (state == AppLifecycleState.resumed) {
      // The embedded WebView's rendering surface can go stale/blank across
      // a background→foreground cycle (a known webview_flutter/platform-
      // view limitation). Drop every mounted controller (current + the
      // preloaded next one) so they get recreated fresh — with brand new
      // surfaces — on the next build, instead of reusing ones that may
      // be stuck.
      for (final controller in _controllers.values) {
        controller.close();
      }
      _controllers.clear();
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) => _playCurrent());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final controller in _controllers.values) {
      controller.close();
    }
    super.dispose();
  }

  Widget _buildPlayer(int position) {
    final isCurrent = position == _currentPosition;
    return IgnorePointer(
      key: ValueKey(position),
      ignoring: !isCurrent,
      child: Opacity(
        opacity: isCurrent ? 1 : 0,
        child: YoutubePlayer(
          controller: _controllerFor(position),
          enableFullScreenOnVerticalDrag: false,
          // The plugin shows its own loading overlay (a ColoredBox
          // behind the video's thumbnail) while a controller
          // initializes, defaulting to
          // Theme.of(context).colorScheme.surface — light white in this
          // app's theme, which is what was showing as a washed-out
          // white screen. Matching it to the screen's actual black
          // background fixes that.
          backgroundColor: Colors.black,
          // Only the current clip needs the tap/swipe overlay — the
          // preloading one is invisible and IgnorePointer-wrapped, so
          // it'd never receive these anyway, but skipping it avoids
          // building an unused GestureDetector per preloaded clip.
          controlsBuilder: isCurrent
              ? (context, isFullscreen) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _toggleTapPlayback(position),
                    onVerticalDragEnd: _handleVideoSwipe,
                  )
              : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clip = _clipAt(_currentPosition);
    final mountedPositions = _mountedPositions.toList()..sort();

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: Material(
                      color: Colors.white12,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: _shareApp,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.share,
                                  color: Colors.white, size: 18),
                              const SizedBox(width: 6),
                              Text(
                                tr('Share'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      // Shows immediately (a small cached JPEG) while the
                      // much heavier WebView-backed player is still
                      // loading, so this is never a blank black box.
                      CachedImageWidget(
                        imageUrl: clip.thumbnailUrl,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                      ),
                      // Current clip, plus the next one preloading
                      // invisibly underneath it — see _buildPlayer and
                      // the class doc comment.
                      for (final position in mountedPositions)
                        _buildPlayer(position),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
