import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import 'fpo_agro_partner_home_page.dart';

/// Parses a number the API may send as an int, a double or a string.
double parseAmount(Object? value) => double.tryParse('${value ?? 0}') ?? 0;

/// Whole-rupee amount with Indian digit grouping, e.g. "₹98,820" or
/// "-₹98,820".
String formatRupees(double amount) {
  final digits = NumberFormat.decimalPattern('en_IN').format(amount.abs().round());
  return '${amount < 0 ? '-' : ''}₹$digits';
}

/// `dd-MM-yyyy` in the phone's timezone. The API sends UTC timestamps, so
/// converting matters for orders placed around midnight. Unparseable values
/// are shown as they came.
String formatApiDate(String raw) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  return DateFormat('dd-MM-yyyy').format(parsed.toLocal());
}

/// Centered error message with a retry button.
class PartnerErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const PartnerErrorView({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey[700]),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(backgroundColor: kFpoBrandColor),
              child: Text(
                tr('retry'),
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
