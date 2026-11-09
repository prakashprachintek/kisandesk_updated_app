import 'package:flutter/material.dart';
import 'package:mainproject1/src/shared/presentation/widgets/smart_back_button.dart';

/// Landing page for Kisandesk's own internal/ops accounts
/// (`user_category: "internal"`, e.g. `user_type: "Kisandesk"`).
/// Intentionally empty for now — a home for future internal tooling.
class KisanDeskAdminDashboard extends StatelessWidget {
  const KisanDeskAdminDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return SmartPopScope(
      child: Scaffold(
        appBar: AppBar(
          leading: const SmartBackButton(),
          title: const Text(
            'KisanDesk Admin Dashboard',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: const SizedBox.shrink(),
      ),
    );
  }
}
