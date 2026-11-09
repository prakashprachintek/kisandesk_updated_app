import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'fertilizer_api_service.dart';
import 'fertilizer_model.dart';
import 'fertilizer_ui.dart';
import '../../src/shared/presentation/widgets/app_message_dialog.dart';

class DeliveryRequestDetailsScreen extends StatelessWidget {
  final RichFertilizerOrder order;

  const DeliveryRequestDetailsScreen({Key? key, required this.order})
      : super(key: key);

  // Extract customer name + phone from the second line of delivery_address
  String _extractCustomerLine() {
    final lines = order.deliveryAddress.split('\n');
    if (lines.length >= 2) {
      return lines[1].trim(); // e.g., "shivashankar | 7411317178"
    }
    return 'Customer';
  }

  // Extract phone number after the "|" symbol
  String _extractPhoneNumber() {
    final customerLine = _extractCustomerLine();
    final parts = customerLine.split('|');
    if (parts.length >= 2) {
      return parts[1].trim();
    }
    return '';
  }

  // Extract customer name (before "|")
  String _extractCustomerName() {
    final customerLine = _extractCustomerLine();
    final parts = customerLine.split('|');
    return parts.isNotEmpty ? parts[0].trim() : 'Customer';
  }

  // Extract location (first line)
  String _extractLocation() {
    final lines = order.deliveryAddress.split('\n');
    return lines.isNotEmpty
        ? lines.first.trim()
        : 'Location_not_available'.tr();
  }

  // Launch phone dialer
  Future<void> _launchPhone(String phone) async {
    if (phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  // Placeholder for future action
  void _onMarkAsDelivered(BuildContext context) async {
    // Show confirmation dialog
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Confirm_Delivery'.tr()),
        content: Text(
            'Are_you_sure_this_order_has_been_delivered_to_the_customer?'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel'.tr()),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Yes,_Delivered'.tr(),
                style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    // Show loading
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Marking_as_delivered...'.tr())),
    );

    try {
      final response =
          await FertilizerApiService().markAsDelivered(orderId: order.id);

      // Success!
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(response['message'] ?? 'Order_marked_as_delivered!'.tr()),
          backgroundColor: Colors.green,
        ),
      );

      // Pop back to list and signal refresh
      Navigator.pop(context, true); // true = refresh list
    } catch (e) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      showAppMessageDialog(context,
          message: "${tr('Error')}: $e", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = _extractPhoneNumber();
    final customerName = _extractCustomerName();

    return Scaffold(
      appBar: AppBar(
        title: Text('Delivery #${order.orderId}'),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // === Order Summary Card ===
            Card(
              elevation: 6,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              order.orderId,
                              style: const TextStyle(
                                  fontSize: 21, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              order.formatDate(),
                              style: TextStyle(
                                  fontSize: 14, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                        FertilizerStatusPill(status: order.status),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Divider(thickness: 1),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Total_Amount'.tr(),
                              style: TextStyle(
                                  fontSize: 15,
                                  color: Colors.grey.shade700,
                                  fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '₹${order.amount}',
                              style: const TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green),
                            ),
                          ],
                        ),

                        // Mark as Delivered Button
                        // Inside the Row with Total Amount
                        if (order.status !=
                            'Delivered') // Only show if not already delivered
                          GestureDetector(
                            onTap: () => _onMarkAsDelivered(context),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                    color: Colors.green.shade400, width: 1.5),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.local_shipping,
                                      color: Colors.green.shade700, size: 20),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Mark_as_Delivered'.tr(),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Colors.green.shade800,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle,
                                    color: Colors.grey.shade600, size: 20),
                                const SizedBox(width: 8),
                                Text(
                                  'Delivered'.tr(),
                                  style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 20),

            // === Customer & Delivery Info Card ===
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              child: ListTile(
                contentPadding: const EdgeInsets.all(16),
                leading: CircleAvatar(
                  radius: 28,
                  backgroundColor: Colors.green.shade100,
                  child:
                      const Icon(Icons.person, color: Colors.green, size: 30),
                ),
                title: Text(
                  customerName,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 18),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    if (phone.isNotEmpty)
                      Row(
                        children: [
                          const Icon(Icons.phone,
                              size: 16, color: Colors.green),
                          const SizedBox(width: 8),
                          Text(phone),
                        ],
                      ),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_on,
                            size: 16, color: Colors.grey),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _extractLocation(),
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                trailing: phone.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.call,
                            color: Colors.green, size: 28),
                        onPressed: () => _launchPhone(phone),
                      )
                    : null,
              ),
            ),

            const SizedBox(height: 24),

            // === Products Header ===
            Text('Products_to_Deliver'.tr(),
                style: FertilizerTextStyles.sectionTitle),
            const SizedBox(height: 12),

            // === Products List ===
            ...order.products.map((orderItem) => FertilizerOrderProductCard(
                  product: orderItem.product,
                  quantity: orderItem.quantity,
                )),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
