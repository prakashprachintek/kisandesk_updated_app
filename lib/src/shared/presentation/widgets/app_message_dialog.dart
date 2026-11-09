import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// Shows a modal success/error message dialog. Prefer this over a
/// SnackBar for messages the user must actually notice — a SnackBar can be
/// missed, gets lost if the screen navigates away right after showing it
/// (or, worse, crashes if that navigation tears down its Scaffold while
/// the SnackBar animation is still in flight), and is easy to swipe away
/// by accident.
Future<void> showAppMessageDialog(
  BuildContext context, {
  required String message,
  String? title,
  bool isError = false,
}) {
  final accentColor = isError ? Colors.red : Colors.green;

  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      icon: Icon(
        isError ? Icons.error_outline : Icons.check_circle_outline,
        color: accentColor,
        size: 42,
      ),
      title: title != null
          ? Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold),
            )
          : null,
      content: Text(message, textAlign: TextAlign.center),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(
            'OK'.tr(),
            style: TextStyle(fontWeight: FontWeight.bold, color: accentColor),
          ),
        ),
      ],
    ),
  );
}

/// Shows a Yes/No confirmation dialog. Returns true only if the user
/// explicitly confirms.
Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String message,
  String? title,
  String? confirmLabel,
  String? cancelLabel,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: title != null
          ? Text(title, style: const TextStyle(fontWeight: FontWeight.bold))
          : null,
      content: Text(message),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(cancelLabel ?? 'No'.tr()),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(
            confirmLabel ?? 'Yes'.tr(),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}
