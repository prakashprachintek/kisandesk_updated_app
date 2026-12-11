import 'dart:convert';

const Map<String, String> _kUnitDisplayNames = {
  'Ltr': 'Ltr',
  'ltr': 'Ltr',
  'Gm': 'Gm',
  'gm': 'Gm',
  'Kg': 'Kg',
  'kg': 'Kg',
  'Ml': 'ml',
  'ml': 'ml',
};

String formatFertilizerUnit(String unit) {
  return _kUnitDisplayNames[unit.trim()] ?? unit.trim();
}

class Fertilizer {
  final String id;
  final String productName;
  final String mrpPrice;
  final String sellPrice;
  final String productQuantity; // e.g., "1", "500"
  final String productUnit; // e.g., "Ltr", "Gm"
  final String productId;
  final String soldQuantity;
  final int availableQuantity;
  final String status;
  final List<FertilizerImage> images;
  final bool isDeleted;
  final String createdAt;
  final String createdBy;
  final List<ActivityLog>? activityLog;
  final String category;
  final String? description;
  final ProductDetails? productDetails;
  final List<Review>? reviews;

  /// Seller store. The same product can be listed by several stores at
  /// different prices, so a cart line is product + store.
  final String storeId;
  final String storeName;

  /// Identifies this listing in the cart.
  String get cartKey => cartKeyOf(productId, storeId);

  // COMPUTED VALUES (SUPER USEFUL)
  String get unit => '$productQuantity ${formatFertilizerUnit(productUnit)}';
  double get mrp => double.tryParse(mrpPrice) ?? 0.0;
  double get sell => double.tryParse(sellPrice) ?? 0.0;
  double get discountPercent => mrp > 0 ? ((mrp - sell) / mrp) * 100 : 0.0;
  String get specialDiscount =>
      discountPercent > 0 ? '${discountPercent.toStringAsFixed(0)}%' : '0%';
  double get discountedPrice => sell;
  int get availableStock => availableQuantity;

  Fertilizer({
    required this.id,
    required this.productName,
    required this.mrpPrice,
    required this.sellPrice,
    required this.productQuantity,
    required this.productUnit,
    required this.productId,
    required this.soldQuantity,
    required this.availableQuantity,
    required this.status,
    required this.images,
    required this.isDeleted,
    required this.createdAt,
    required this.createdBy,
    this.activityLog,
    required this.category,
    this.description,
    this.productDetails,
    this.reviews,
    this.storeId = '',
    this.storeName = '',
  });

  factory Fertilizer.fromJson(Map<String, dynamic> json) {
    // Parse images
    final List<FertilizerImage> images = [];
    final imgData = json['images'];

    if (imgData is List) {
      for (final img in imgData) {
        if (img is Map<String, dynamic>) {
          images.add(FertilizerImage.fromJson(img));
        } else if (img is String) {
          images.add(FertilizerImage(url: img));
        }
      }
    }

    // Parse activity log
    final List<ActivityLog> logs = [];
    final logData = json['activity_log'];
    if (logData is List) {
      logs.addAll(
          logData.map((l) => ActivityLog.fromJson(l as Map<String, dynamic>)));
    }

    // Parse reviews
    final List<Review> reviews = [];
    final reviewData = json['reviews'];
    if (reviewData is List) {
      reviews.addAll(
          reviewData.map((r) => Review.fromJson(r as Map<String, dynamic>)));
    }

    final int totalQty = _parseIntSafe(json['total_quantity']);
    final int soldQty = _parseIntSafe(json['sold_quantity']);

    return Fertilizer(
      id: json['_id']?.toString() ?? '',
      productName: json['product_name']?.toString() ?? 'Unknown Product',
      mrpPrice: json['mrp_price']?.toString() ?? '0',
      sellPrice: json['sell_price']?.toString() ?? '0',
      productQuantity: json['product_quantity']?.toString() ?? '1',
      productUnit: json['product_unit']?.toString() ?? 'Unit',
      productId: json['product_id']?.toString() ?? '',
      storeId: json['store_id']?.toString() ?? '',
      storeName: json['store_name']?.toString().trim() ?? '',
      soldQuantity: soldQty.toString(),

      //stock logic: available = total - sold
      availableQuantity: (totalQty - soldQty).clamp(0, totalQty),

      status: json['product_status']?.toString() ?? 'Unknown',
      images: images,
      isDeleted: (json['is_deleted'] as bool?) ?? false,
      createdAt: (json['created_at'] as String?) ?? '',
      createdBy: (json['created_by'] as String?) ?? '',
      activityLog: logs.isNotEmpty ? logs : null,
      category: json['product_category']?.toString() ?? 'Unknown',
      description: json['product_descriptions']?.toString(),
      productDetails: json['product_details'] != null
          ? ProductDetails.fromJson(
          json['product_details'] as Map<String, dynamic>)
          : null,
      reviews: reviews.isNotEmpty ? reviews : null,
    );
  }

  static int _parseIntSafe(dynamic value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }

  /// Placeholder used when a cart/order references a product that no
  /// longer exists (deleted or missing from the catalog response).
  factory Fertilizer.notFound(String productId) {
    return Fertilizer(
      id: '',
      productName: 'Product Not Found',
      mrpPrice: '0',
      sellPrice: '0',
      productQuantity: '1',
      productUnit: 'Unit',
      productId: productId,
      soldQuantity: '0',
      availableQuantity: 0,
      status: '',
      images: const [],
      isDeleted: true,
      createdAt: '',
      createdBy: '',
      category: '',
    );
  }
}

// Supporting Classes (unchanged)
class FertilizerImage {
  final String fileName;
  final String url;

  FertilizerImage({this.fileName = '', required this.url});

  factory FertilizerImage.fromJson(Map<String, dynamic> json) {
    return FertilizerImage(
      fileName: json['fileName']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
    );
  }
}

class ActivityLog {
  final String action;
  final String actionAt;

  ActivityLog({required this.action, required this.actionAt});

  factory ActivityLog.fromJson(Map<String, dynamic> json) {
    return ActivityLog(
      action: json['action']?.toString() ?? '',
      actionAt: json['action_at']?.toString() ?? '',
    );
  }
}

class ProductDetails {
  final String content;
  final String expiryDate;
  final String usage;

  ProductDetails({
    required this.content,
    required this.expiryDate,
    required this.usage,
  });

  factory ProductDetails.fromJson(Map<String, dynamic> json) {
    return ProductDetails(
      content: json['content']?.toString() ?? '',
      expiryDate: json['expiry_date']?.toString() ?? '',
      usage: json['usage']?.toString() ?? '',
    );
  }
}

class Review {
  final String farmer;
  final String comment;
  final String rating;
  final String actionAt;

  Review({
    required this.farmer,
    required this.comment,
    required this.rating,
    required this.actionAt,
  });

  factory Review.fromJson(Map<String, dynamic> json) {
    return Review(
      farmer: json['farmer']?.toString() ?? 'Anonymous',
      comment: json['comment']?.toString() ?? '',
      rating: json['rating']?.toString() ?? '0',
      actionAt: json['action_at']?.toString() ?? '',
    );
  }
}

// NEW: Fully Updated Rich Order Models for the latest API

class RichFertilizerOrder {
  final String id;
  final String orderId;
  final String amount;
  final String status;
  final String createdAt;
  final String deliveryAddress;
  final String? paymentMode;

  final String farmerName;
  final String farmerPhone;
  final String farmerVillage;

  final List<OrderProductItem> products;

  RichFertilizerOrder({
    required this.id,
    required this.orderId,
    required this.amount,
    required this.status,
    required this.createdAt,
    required this.deliveryAddress,
    this.paymentMode,
    required this.farmerName,
    required this.farmerPhone,
    required this.farmerVillage,
    required this.products,
  });

  factory RichFertilizerOrder.fromJson(Map<String, dynamic> json) {
    final rawProducts = json['products'];
    final orderProducts = (rawProducts is List ? rawProducts : const [])
        .whereType<Map>()
        .map((item) => OrderProductItem.fromJson(item.cast<String, dynamic>()))
        .toList();

    return RichFertilizerOrder(
      id: json['_id']?.toString() ?? '',
      orderId: json['order_id']?.toString() ?? '', // Fixed: Added .toString()
      amount: json['amount']?.toString() ?? '0', // Fixed: Added .toString()
      status: json['status']?.toString() ?? 'Pending', // Fixed: Added .toString()
      createdAt: json['created_at']?.toString() ?? '', // Fixed: Added .toString()
      deliveryAddress: json['delivery_address']?.toString() ?? '', // Fixed: Added .toString()
      paymentMode: json['payment_mode']?.toString(),
      farmerName: json['farmer_name']?.toString() ?? 'Unknown Farmer', // Fixed: Added .toString()
      farmerPhone: json['farmer_phone']?.toString() ?? '', // Fixed: Added .toString()
      farmerVillage: json['farmer_village']?.toString() ?? '', // Fixed: Added .toString()
      products: orderProducts,
    );
  }

  String formatDate() {
    try {
      final date = DateTime.parse(createdAt);
      return '${date.day}/${date.month}/${date.year}';
    } catch (e) {
      return 'N/A';
    }
  }
}

class OrderProductItem {
  final String id;
  final String quantity;
  final NestedProduct product;

  OrderProductItem({
    required this.id,
    required this.quantity,
    required this.product,
  });

  factory OrderProductItem.fromJson(Map<String, dynamic> json) {
    return OrderProductItem(
        id: json['id']?.toString() ?? '', // Fixed: Added .toString()
        quantity: json['quantity']?.toString() ?? '1', // Fixed: Added .toString()
        // `product` is null when the catalogue item was removed (or an
        // offline sale line has no populated product) — and may arrive as a
        // one-element list. Never let one bad line break the whole list.
        product: NestedProduct.fromJson(_productMap(json)));
  }

  /// The populated product, or — when the API sends product fields on the
  /// line itself instead of under `product` — the line.
  static Map<String, dynamic> _productMap(Map<String, dynamic> json) {
    final nested = _asMap(json['product']);
    if (nested.isNotEmpty) return nested;
    if (json['product_name'] != null) return json;
    return const {};
  }

  /// Same line with its product details taken from the catalogue.
  OrderProductItem withProduct(NestedProduct p) =>
      OrderProductItem(id: id, quantity: quantity, product: p);

  static Map<String, dynamic> _asMap(Object? value) {
    if (value is Map) return value.cast<String, dynamic>();
    if (value is List && value.isNotEmpty && value.first is Map) {
      return (value.first as Map).cast<String, dynamic>();
    }
    return const {};
  }
}

class NestedProduct {
  final String productName;
  final String mrpPrice;
  final String sellPrice;
  final String productUnit;
  final String productQuantity;
  final String productCategory;
  final String? productDescriptions;
  final ProductDetail productDetails;
  final List<FertilizerImage> images;

  NestedProduct({
    required this.productName,
    required this.mrpPrice,
    required this.sellPrice,
    required this.productUnit,
    required this.productQuantity,
    required this.productCategory,
    this.productDescriptions,
    required this.productDetails,
    required this.images,
  });

  factory NestedProduct.fromJson(Map<String, dynamic> json) {
    final rawImages = json['images'];
    final parsedImages = (rawImages is List ? rawImages : const [])
        .whereType<Map>()
        .map((img) => FertilizerImage.fromJson(img.cast<String, dynamic>()))
        .toList();
    final rawDetails = json['product_details'];

    return NestedProduct(
      productName: json['product_name']?.toString() ?? 'Unknown Product', // Fixed
      mrpPrice: json['mrp_price']?.toString() ?? '0', // Fixed
      sellPrice: json['sell_price']?.toString() ?? '0', // Fixed
      productUnit: json['product_unit']?.toString() ?? 'Unit', // Fixed
      productQuantity: json['product_quantity']?.toString() ?? '1', // Fixed
      productCategory: json['product_category']?.toString() ?? 'Unknown', // Fixed
      productDescriptions: json['product_descriptions']?.toString(),
      productDetails: ProductDetail.fromJson(
          rawDetails is Map ? rawDetails.cast<String, dynamic>() : const {}),
      images: parsedImages,
    );
  }

  /// The order line came back without product details.
  bool get isMissing => productName == 'Unknown Product';

  /// Product details from the catalogue, for order lines the orders API
  /// returns with only a product id.
  factory NestedProduct.fromFertilizer(Fertilizer f) {
    return NestedProduct(
      productName: f.productName,
      mrpPrice: f.mrpPrice,
      sellPrice: f.sellPrice,
      productUnit: f.productUnit,
      productQuantity: f.productQuantity,
      productCategory: f.category,
      productDescriptions: f.description,
      productDetails: ProductDetail(
        content: f.productDetails?.content ?? '',
        usage: f.productDetails?.usage ?? '',
      ),
      images: f.images,
    );
  }

  // Helpful computed properties
  double get sell => double.tryParse(sellPrice) ?? 0.0;
  double get mrp => double.tryParse(mrpPrice) ?? 0.0;
  String get unit => '$productQuantity ${formatFertilizerUnit(productUnit)}';
}

class ProductDetail {
  final String content;
  final String usage;

  ProductDetail({required this.content, required this.usage});

  factory ProductDetail.fromJson(Map<String, dynamic> json) {
    return ProductDetail(
      content: json['content']?.toString() ?? '', // Fixed
      usage: json['usage']?.toString() ?? '', // Fixed
    );
  }
}

// Response Wrappers

class FertilizerResponse {
  final String status;
  final String message;
  final List<Fertilizer> results;

  FertilizerResponse({
    required this.status,
    required this.message,
    required this.results,
  });

  factory FertilizerResponse.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];

    final List<Fertilizer> fertilizers = [];

    if (rawResults is List) {
      for (final item in rawResults) {
        if (item is Map<String, dynamic>) {
          fertilizers.add(Fertilizer.fromJson(item));
        }
      }
    }

    return FertilizerResponse(
      status: json['status']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      results: fertilizers,
    );
  }

  static FertilizerResponse fromJsonString(String jsonString) {
    final decoded = jsonDecode(jsonString);
    return FertilizerResponse.fromJson(decoded);
  }
}

class RichFertilizerOrderResponse {
  final String status;
  final String message;
  final List<RichFertilizerOrder> results;

  RichFertilizerOrderResponse({
    required this.status,
    required this.message,
    required this.results,
  });

  factory RichFertilizerOrderResponse.fromJson(Map<String, dynamic> json) {
    final rawResults = json['results'];

    return RichFertilizerOrderResponse(
      status: json['status']?.toString() ?? '', // Fixed
      message: json['message']?.toString() ?? '', // Fixed
      results: (rawResults is List ? rawResults : const [])
          .whereType<Map>()
          .map((item) =>
              RichFertilizerOrder.fromJson(item.cast<String, dynamic>()))
          .toList(),
    );
  }
}

/// Cart line key: product + store ("" store for older saved carts).
String cartKeyOf(String productId, String storeId) =>
    storeId.isEmpty ? productId : '$productId@$storeId';

// Cart Models
class CartItem {
  final String productId;
  final int quantity;
  final double totalValue;

  /// Seller store and unit price at the time it was added — both are sent
  /// with the order (book_fertilizer `products[].store_id` / `price`).
  final String storeId;
  final double unitPrice;

  CartItem({
    required this.productId,
    required this.quantity,
    required this.totalValue,
    this.storeId = '',
    double? unitPrice,
  }) : unitPrice = unitPrice ??
            (quantity > 0 ? totalValue / quantity : totalValue);

  String get key => cartKeyOf(productId, storeId);

  CartItem withQuantity(int q) => CartItem(
        productId: productId,
        quantity: q,
        totalValue: unitPrice * q,
        storeId: storeId,
        unitPrice: unitPrice,
      );

  Map<String, dynamic> toJson() => {
    'productId': productId,
    'quantity': quantity,
    'totalValue': totalValue,
    'storeId': storeId,
    'unitPrice': unitPrice,
  };

  factory CartItem.fromJson(Map<String, dynamic> json) {
    return CartItem(
      productId: json['productId'].toString(),
      storeId: json['storeId']?.toString() ?? '',
      unitPrice: double.tryParse('${json['unitPrice']}'),
      quantity: json['quantity'] is int ? json['quantity'] : int.tryParse(json['quantity'].toString()) ?? 0,
      totalValue: json['totalValue'] is double ? json['totalValue'] : double.tryParse(json['totalValue'].toString()) ?? 0.0,
    );
  }
}

class Cart {
  final List<CartItem> items;
  final double totalCartValue;

  Cart({
    required this.items,
    required this.totalCartValue,
  });

  Map<String, dynamic> toJson() => {
    'items': items.map((item) => item.toJson()).toList(),
    'totalCartValue': totalCartValue,
  };

  factory Cart.fromJson(Map<String, dynamic> json) {
    return Cart(
      items: (json['items'] as List<dynamic>)
          .map((item) => CartItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      totalCartValue: json['totalCartValue'] is double ? json['totalCartValue'] : double.tryParse(json['totalCartValue'].toString()) ?? 0.0,
    );
  }
}

/// Parsed `fertilizer/book_fertilizer` response:
/// `{ "status": "success" | "failure", "message": "...", "results": {...} }`.
/// `results` may be an object or a list of one; the order code is read
/// from order_code / order_id / orderId / _id, whichever is present.
class BookFertilizerResult {
  final bool success;
  final String message;
  final String orderCode;
  final double? totalAmount;
  final Map<String, dynamic> raw;

  const BookFertilizerResult({
    required this.success,
    required this.message,
    this.orderCode = '',
    this.totalAmount,
    this.raw = const {},
  });

  factory BookFertilizerResult.fromResponse(int statusCode, String body) {
    Map<String, dynamic> json = const {};
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) json = decoded.cast<String, dynamic>();
    } catch (_) {}

    var results = json['results'] ?? json['data'] ?? json['order'];
    if (results is List && results.isNotEmpty) results = results.first;
    final r = results is Map ? results.cast<String, dynamic>() : const {};

    String pick(List<String> keys) {
      for (final k in keys) {
        final v = r[k] ?? json[k];
        if (v != null && '$v'.trim().isNotEmpty && '$v' != 'null') {
          return '$v'.trim();
        }
      }
      return '';
    }

    final ok = statusCode >= 200 &&
        statusCode < 300 &&
        '${json['status']}'.toLowerCase() == 'success';
    return BookFertilizerResult(
      success: ok,
      message: json['message']?.toString() ??
          (ok ? '' : 'Order failed ($statusCode)'),
      orderCode: pick(['order_code', 'order_id', 'orderId', 'orderCode', '_id']),
      totalAmount: double.tryParse(
          pick(['amount', 'total_amount', 'totalAmount', 'final_amount'])),
      raw: json,
    );
  }
}
