import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:mainproject1/src/shared/presentation/widgets/smart_back_button.dart';

/// Shown when a logged-in partner account's `user_category` (from
/// `verify_otp`) doesn't match any known dashboard — Dealer, Retailer,
/// Delivery, Machine partner, or internal. E.g. a newly created backend
/// account that's still being provisioned.
class PartnerAccountPendingPage extends StatelessWidget {
  const PartnerAccountPendingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return SmartPopScope(
      child: Scaffold(
        appBar: AppBar(
          leading: const SmartBackButton(),
          title: Text(
            tr('Partner_Dashboard'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr('Partner_Account_Not_Configured'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, color: Colors.grey[700]),
            ),
          ),
        ),
      ),
    );
  }
}
