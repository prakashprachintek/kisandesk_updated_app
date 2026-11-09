import 'package:flutter/material.dart';
import 'package:mainproject1/views/home/HomePage.dart';

/// Wrap a screen's root widget with this so the back button/gesture never
/// exits the app unexpectedly. If there's something to pop, it pops as
/// normal; if this screen ended up as the root of the navigation stack
/// (e.g. after a `pushAndRemoveUntil` during checkout), it lands the user
/// on Home instead of falling through to the platform default, which either
/// exits the app immediately or can crash into this app's GetX route
/// bookkeeping when it's out of sync with the plain Navigator stack.
class HomeFallbackBackHandler extends StatelessWidget {
  final Widget child;

  const HomeFallbackBackHandler({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (navigator.canPop()) {
          navigator.pop();
        } else {
          navigator.pushReplacement(
            MaterialPageRoute(builder: (_) => const HomePage()),
          );
        }
      },
      child: child,
    );
  }
}
