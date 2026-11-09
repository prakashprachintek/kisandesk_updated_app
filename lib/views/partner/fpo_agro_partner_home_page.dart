import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../src/shared/presentation/widgets/smart_back_button.dart';
import 'fpo_credit_dashboard.dart';
import 'fpo_inventory_dashboard.dart';
import 'fpo_sales_dashboard.dart';

const kFpoBrandColor = Color(0xFF1B5E20);

/// Landing page for the FPO/Agro Partner role — entry points for the
/// Inventory dashboard (browse available stock) and the Sales dashboard
/// (daily sales log + add-entry form). Reached directly as the Partner
/// tile's destination for Dealer/Retailer accounts (see
/// `resolvePartnerDestination`), so it needs its own way back to the
/// farmer HomePage — hence [SmartPopScope]/[SmartBackButton].
class FpoAgroPartnerHomePage extends StatelessWidget {
  const FpoAgroPartnerHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return SmartPopScope(
      child: Scaffold(
        appBar: AppBar(
          leading: const SmartBackButton(),
          title: Text(
            tr('FPO_Agro_Partner'),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                tr('FPO_Agro_Partner_Subtitle'),
                style: TextStyle(fontSize: 14, color: Colors.grey[700]),
              ),
              const SizedBox(height: 24),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                childAspectRatio: 0.95,
                children: [
                  _FpoGridTile(
                    imagePath: 'assets/dashboard/inventory_dashboard.svg',
                    title: tr('Inventory_Dashboard'),
                    subtitle: tr('Inventory_Dashboard_Subtitle'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FpoInventoryDashboard()),
                    ),
                  ),
                  _FpoGridTile(
                    imagePath: 'assets/dashboard/sales_dashboard.svg',
                    title: tr('Sales_Dashboard'),
                    subtitle: tr('Sales_Dashboard_Subtitle'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FpoSalesDashboard()),
                    ),
                  ),
                  _FpoGridTile(
                    imagePath: 'assets/dashboard/credit_dashboard.svg',
                    title: tr('Credit_Dashboard'),
                    subtitle: tr('Credit_Dashboard_Subtitle'),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const FpoCreditDashboard()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FpoGridTile extends StatelessWidget {
  /// SVG illustration shown across the top of the tile.
  final String imagePath;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _FpoGridTile({
    required this.imagePath,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Colors.white, Color.fromARGB(215, 223, 241, 223)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.1),
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SvgPicture.asset(imagePath, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: Colors.grey[700]),
              ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}
