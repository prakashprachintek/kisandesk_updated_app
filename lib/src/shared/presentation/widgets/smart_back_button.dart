import 'package:flutter/material.dart';
import 'package:mainproject1/views/home/HomePage.dart';
import 'package:mainproject1/views/services/user_session.dart';

/// Shared "go back" logic for partner-mode pages that may be reached
/// either via a normal push (something to pop back to) or directly via
/// `pushAndRemoveUntil` (empty stack, e.g. a remembered-choice shortcut
/// straight from the Partner home tile): pop if there's something to pop
/// back to, otherwise reset role to farmer and return to HomePage. Used
/// by both [SmartBackButton] (an AppBar leading arrow) and [SmartPopScope]
/// (hardware/gesture back), so tapping the arrow and pressing back behave
/// identically instead of the hardware back falling through to Android's
/// default "exit the app" behavior on an empty stack.
Future<void> handleSmartBack(BuildContext context) async {
  if (Navigator.canPop(context)) {
    Navigator.pop(context);
    return;
  }
  await UserSession.setRole(UserSession.kRoleFarmer);
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => const HomePage()),
    (route) => false,
  );
}

/// An AppBar leading button using [handleSmartBack].
class SmartBackButton extends StatelessWidget {
  const SmartBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () => handleSmartBack(context),
    );
  }
}

/// Wraps a partner-mode page so hardware/gesture back also uses
/// [handleSmartBack] instead of Android's default behavior — which, on
/// the empty back stack these pages are often reached with (via
/// `pushAndRemoveUntil`), would otherwise close the whole app.
class SmartPopScope extends StatelessWidget {
  final Widget child;

  const SmartPopScope({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        handleSmartBack(context);
      },
      child: child,
    );
  }
}
