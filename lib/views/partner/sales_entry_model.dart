/// One product line within a sales order, as returned by
/// `fertilizer/fetch_fertilizer_orders`.
class SalesProductLine {
  final String product;
  final double quantity;
  final double sellPrice;
  final double mrpPrice;

  /// Pack size and its unit — e.g. "100" + "gm" for a 100gm pack. Not the
  /// number of packs sold, which is [quantity].
  final String packSize;
  final String unit;

  const SalesProductLine({
    required this.product,
    required this.quantity,
    required this.sellPrice,
    required this.mrpPrice,
    this.packSize = '',
    this.unit = '',
  });

  double get lineAmount => quantity * sellPrice;

  /// Product name followed by its pack size, e.g. "emate (100 gm)". The
  /// size and unit are joined by a non-breaking space so a wrapped receipt
  /// line never splits them apart.
  String get displayName {
    final pack = [packSize, unit].where((s) => s.isNotEmpty).join(' ');
    return pack.isEmpty ? product : '$product ($pack)';
  }

  factory SalesProductLine.fromJson(Map<String, dynamic> json) {
    final product = json['product'] as Map<String, dynamic>? ?? {};
    return SalesProductLine(
      packSize: (product['product_quantity'] ?? '').toString().trim(),
      unit: (product['product_unit'] ?? '').toString().trim(),
      product: (product['product_name'] ?? '').toString(),
      quantity: double.tryParse('${json['quantity'] ?? 0}') ?? 0,
      sellPrice: double.tryParse('${product['sell_price'] ?? 0}') ?? 0,
      mrpPrice: double.tryParse('${product['mrp_price'] ?? 0}') ?? 0,
    );
  }
}

/// A single sales order — one farmer, one or more products — as returned
/// by `fertilizer/fetch_fertilizer_orders` (queried with
/// `bookMode: "Offline"` for the FPO/Agro Partner's own point-of-sale
/// entries).
class SalesEntry {
  final String id;
  final String orderId;
  final String billNumber;
  final String farmerName;
  final String farmerPhone;
  final String farmerVillage;
  final double amount;
  final double discount;
  final String paymentMode;
  final List<SalesProductLine> products;
  final String date;

  const SalesEntry({
    required this.id,
    required this.orderId,
    required this.billNumber,
    required this.farmerName,
    required this.farmerPhone,
    required this.farmerVillage,
    required this.amount,
    required this.discount,
    required this.paymentMode,
    required this.products,
    required this.date,
  });

  factory SalesEntry.fromJson(Map<String, dynamic> json) {
    final rawProducts = json['products'] as List<dynamic>?;
    return SalesEntry(
      id: (json['_id'] ?? '').toString(),
      orderId: (json['order_id'] ?? '').toString(),
      billNumber: (json['bill_number'] ?? '').toString(),
      farmerName: (json['farmer_name'] ?? '').toString(),
      farmerPhone: (json['farmer_phone'] ?? '').toString(),
      farmerVillage: (json['farmer_village'] ?? '').toString(),
      amount: double.tryParse('${json['amount'] ?? 0}') ?? 0,
      discount: double.tryParse('${json['discount'] ?? 0}') ?? 0,
      paymentMode: (json['payment_mode'] ?? '').toString(),
      products: rawProducts == null
          ? const []
          : rawProducts
              .map((p) => SalesProductLine.fromJson(p as Map<String, dynamic>))
              .toList(),
      date: (json['created_at'] ?? '').toString(),
    );
  }
}

/// A farmer as returned by `user/search_farmers` — used to populate the
/// combined name/phone searchable field on the Add Sales Entry form.
class FarmerLookupResult {
  final String id;
  final String name;
  final String phone;
  final String village;

  const FarmerLookupResult({
    required this.id,
    required this.name,
    required this.phone,
    required this.village,
  });

  factory FarmerLookupResult.fromJson(Map<String, dynamic> json) {
    return FarmerLookupResult(
      id: (json['farmer_id'] ?? '').toString(),
      name: (json['full_name'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
      village: (json['village'] ?? '').toString(),
    );
  }
}

/// A fertilizer/product as returned by `fertilizer/fetch_fertilizer_list_new`
/// — used both for the Inventory dashboard listing and the searchable
/// product dropdown on each sales line item.
///
/// Quantity fields, verified against real data: `product_quantity` is the
/// pack size (e.g. a "100 ML" bottle), NOT a stock count — `total_quantity`
/// is the total units ever stocked and `sold_quantity` is how many have
/// sold, so the actual available stock is `total_quantity - sold_quantity`.
class ProductLookupResult {
  final String id;
  final String name;
  final double? price;
  final double packSize;
  final String unit;
  final double totalQuantity;
  final double soldQuantity;
  final String category;

  const ProductLookupResult({
    required this.id,
    required this.name,
    this.price,
    this.packSize = 0,
    this.unit = '',
    this.totalQuantity = 0,
    this.soldQuantity = 0,
    this.category = '',
  });

  double get availableQuantity => totalQuantity - soldQuantity;

  factory ProductLookupResult.fromJson(Map<String, dynamic> json) {
    return ProductLookupResult(
      id: (json['product_id'] ?? '').toString(),
      name: (json['product_name'] ?? '').toString(),
      price: json['sell_price'] == null
          ? null
          : double.tryParse('${json['sell_price']}'),
      packSize: double.tryParse('${json['product_quantity'] ?? 0}') ?? 0,
      unit: (json['product_unit'] ?? '').toString(),
      totalQuantity: double.tryParse('${json['total_quantity'] ?? 0}') ?? 0,
      soldQuantity: double.tryParse('${json['sold_quantity'] ?? 0}') ?? 0,
      category: (json['product_category'] ?? '').toString(),
    );
  }
}
