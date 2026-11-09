import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:mainproject1/src/shared/presentation/widgets/smart_back_button.dart';
import 'package:mainproject1/views/services/user_session.dart';

import 'fpo_agro_partner_home_page.dart';

/// Shown to a self-registered (non-admin) Agro/FPO partner instead of the
/// real FpoAgroPartnerHomePage — that page's Inventory/Sales dashboards
/// need a backend-provisioned store (partnerStoreId) that a self-service
/// signup doesn't have yet, so sending them there would just be a broken
/// dashboard. This is a distinct, honest "under review" state, remembered
/// via UserSession.partnerModuleChoice so returning here doesn't re-ask
/// the chooser or the registration form.
class FpoRegistrationPendingPage extends StatelessWidget {
  const FpoRegistrationPendingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final fpoName = UserSession.fpoRegistrationDraft?['fpoName']?.toString();
    return SmartPopScope(
        child: Scaffold(
      backgroundColor: const Color(0xFFEEF3F9),
      appBar: AppBar(
        backgroundColor: kFpoBrandColor,
        leading: const SmartBackButton(),
        title: Text(
          tr('FPO_Agro_Partner'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.hourglass_top_rounded,
                  size: 64, color: kFpoBrandColor),
              const SizedBox(height: 16),
              Text(
                tr('Registration_Received'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                fpoName == null || fpoName.isEmpty
                    ? tr('Fpo_Registration_Pending_Message')
                    : tr('Fpo_Registration_Pending_Message_Named',
                        namedArgs: {'name': fpoName}),
                style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    ));
  }
}
