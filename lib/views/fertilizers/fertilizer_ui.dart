import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../services/image_caching.dart';
import 'fertilizer_model.dart';

/// Shared brand color for this module — matches the app-wide AppBar/button
/// theme in main.dart, so screens should prefer inheriting the theme and
/// only reach for this constant when a widget can't (e.g. a Card border).
const Color kFertilizerBrandColor = Color.fromARGB(255, 29, 108, 92);

const double kFertilizerCardRadius = 14.0;
const double kFertilizerChipRadius = 20.0;

/// Soft green gradient card background reused across product and order
/// cards (previously hand-copied identically in list_screen and
/// my_fertilizer_orders_screen).
BoxDecoration fertilizerCardGradientDecoration(
    {double radius = kFertilizerCardRadius}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: const LinearGradient(
      colors: [Colors.white, Color.fromARGB(215, 223, 241, 223)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
  );
}

/// Consistent type scale for the fertilizers module, replacing the mix of
/// inline, fractional, and MediaQuery-relative font sizes previously used
/// across list/details/cart/address/order screens.
class FertilizerTextStyles {
  FertilizerTextStyles._();

  static const TextStyle screenTitle =
      TextStyle(fontSize: 20, fontWeight: FontWeight.bold);
  static const TextStyle sectionTitle =
      TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
  static const TextStyle cardTitle =
      TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
  static const TextStyle productName =
      TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
  static const TextStyle body =
      TextStyle(fontSize: 14, color: Colors.black87);
  static const TextStyle caption =
      TextStyle(fontSize: 12.5, color: Colors.black54);
  static const TextStyle price = TextStyle(
      fontSize: 18, fontWeight: FontWeight.w800, color: kFertilizerBrandColor);
  static const TextStyle mrpStrikethrough = TextStyle(
      fontSize: 13,
      color: Colors.black45,
      decoration: TextDecoration.lineThrough);
}

/// Single source of truth for order-status colors, replacing three separate
/// per-screen `_getStatusColor` implementations.
Color fertilizerStatusColor(String status) {
  switch (status) {
    case 'Pending':
      return Colors.orange.shade700;
    case 'Delivered':
      return Colors.green.shade700;
    case 'Shipped':
    case 'Out for Delivery':
      return Colors.blue.shade700;
    default:
      return Colors.purple.shade700;
  }
}

/// Outlined status pill used across order/delivery screens.
class FertilizerStatusPill extends StatelessWidget {
  final String status;

  const FertilizerStatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = fertilizerStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(kFertilizerChipRadius),
        border: Border.all(color: color.withOpacity(0.3), width: 1.2),
      ),
      child: Text(
        status,
        style: TextStyle(
            fontSize: 13, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }
}

/// Price + strikethrough MRP + discount badge, previously reimplemented
/// separately in the list, details, and cart screens.
class FertilizerPriceRow extends StatelessWidget {
  final double sellPrice;
  final double mrpPrice;
  final String discountLabel;

  const FertilizerPriceRow({
    super.key,
    required this.sellPrice,
    required this.mrpPrice,
    required this.discountLabel,
  });

  @override
  Widget build(BuildContext context) {
    final hasDiscount = mrpPrice > sellPrice;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text('₹${sellPrice.toStringAsFixed(0)}',
            style: FertilizerTextStyles.price),
        if (hasDiscount) ...[
          const SizedBox(width: 6),
          Text('₹${mrpPrice.toStringAsFixed(0)}',
              style: FertilizerTextStyles.mrpStrikethrough),
        ],
        if (hasDiscount && discountLabel != '0%') ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '$discountLabel OFF',
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade700),
            ),
          ),
        ],
      ],
    );
  }
}

/// Product thumbnail with graceful fallback, sized to avoid decoding
/// full-resolution network images for a small on-screen box.
class FertilizerProductImage extends StatelessWidget {
  final List<FertilizerImage> images;
  final double size;
  final double borderRadius;

  const FertilizerProductImage({
    super.key,
    required this.images,
    this.size = 100,
    this.borderRadius = 12,
  });

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: Icon(Icons.medication, size: size * 0.45, color: Colors.grey),
      );
    }

    final cacheDim = (size * 2).round();

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: images.length == 1
          ? CachedImageWidget(
              imageUrl: images.first.url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              memCacheWidth: cacheDim,
              memCacheHeight: cacheDim,
            )
          : SizedBox(
              width: size,
              height: size,
              child: PageView.builder(
                itemCount: images.length,
                itemBuilder: (context, i) => CachedImageWidget(
                  imageUrl: images[i].url,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  memCacheWidth: cacheDim,
                  memCacheHeight: cacheDim,
                ),
              ),
            ),
    );
  }
}

/// Product line-item card used on order-detail / delivery-detail screens —
/// previously duplicated near-verbatim (~150 lines) in both places.
class FertilizerOrderProductCard extends StatelessWidget {
  final NestedProduct product;
  final String quantity;

  const FertilizerOrderProductCard({
    super.key,
    required this.product,
    required this.quantity,
  });

  Widget _detailBlock(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontWeight: FontWeight.w600, fontSize: 15)),
          const SizedBox(height: 6),
          Text(value,
              style: const TextStyle(color: Colors.blueGrey, fontSize: 14)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final qty = int.tryParse(quantity) ?? 1;
    final subtotal = qty * product.sell;
    final hasDetails = product.productDetails.content.isNotEmpty ||
        product.productDetails.usage.isNotEmpty;
    final hasFullDescription = (product.productDescriptions ?? '').isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 3,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(kFertilizerCardRadius)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FertilizerProductImage(images: product.images, size: 100),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        product.productName,
                        style: FertilizerTextStyles.cardTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        product.productCategory,
                        style: FertilizerTextStyles.caption
                            .copyWith(fontStyle: FontStyle.italic),
                      ),
                      const SizedBox(height: 4),
                      Text(product.unit, style: FertilizerTextStyles.body),
                      const SizedBox(height: 8),
                      Text(
                        '$qty × ₹${product.sellPrice} = ₹${subtotal.toStringAsFixed(0)}',
                        style: FertilizerTextStyles.price,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (hasDetails) ...[
              const Divider(height: 28),
              if (product.productDetails.usage.isNotEmpty)
                _detailBlock(
                    'Usage_Instructions:'.tr(), product.productDetails.usage),
              if (product.productDetails.content.isNotEmpty)
                _detailBlock('description'.tr(), product.productDetails.content),
            ],
            if (hasFullDescription) ...[
              SizedBox(height: hasDetails ? 0 : 12),
              _detailBlock(
                  'Full_Description'.tr(), product.productDescriptions!),
            ],
          ],
        ),
      ),
    );
  }
}
