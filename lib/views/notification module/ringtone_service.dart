import 'dart:async';

import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

/// Plays the phone's own default ringtone (whatever the user picked in
/// Settings → Sound), not a sound bundled with the app.
class RingtoneService {
  static final FlutterRingtonePlayer _player = FlutterRingtonePlayer();
  static Timer? _autoStop;

  /// New booking request: rings like an incoming call until [stop] is
  /// called (the request popup / notification page stops it), with a
  /// safety cut-off so it can never ring forever.
  static Future<void> start() => _ring(const Duration(seconds: 45));

  /// One-off alert (e.g. "your order was accepted"): rings briefly, then
  /// stops by itself.
  static Future<void> ringOnce() => _ring(const Duration(seconds: 8));

  static Future<void> _ring(Duration maxDuration) async {
    _autoStop?.cancel();
    try {
      await _player.playRingtone(looping: true);
      _autoStop = Timer(maxDuration, stop);
    } catch (_) {
      // Sound is best-effort; the notification itself still shows.
    }
  }

  static Future<void> stop() async {
    _autoStop?.cancel();
    _autoStop = null;
    try {
      await _player.stop();
    } catch (_) {}
  }
}
