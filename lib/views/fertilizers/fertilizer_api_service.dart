// lib/views/fertilizers/fertilizer_api_service.dart
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:mainproject1/views/fertilizers/fertilizer_offer_model.dart';
import 'package:mainproject1/views/services/user_session.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/api_config.dart';
import 'fertilizer_model.dart';

const _kApiTimeout = Duration(seconds: 15);

class FertilizerApiService {
  static const String _fetchFertilizerUrl =
      '${KD.api}/fertilizer/fetch_fertilizer_list';
  static const String _fetchOrdersUrl =
      '${KD.api}/fertilizer/get_fertilizer_requests';
  static const String _bookFertilizerUrl =
      '${KD.api}/fertilizer/book_fertilizer';
  static const String _addRatingUrl = '${KD.api}/fertilizer/add_rating';
  static const String _fertilizersOfferUrl = '${KD.api}/app/get_master_data';
  static const String _cancelOrderUrl =
      '${KD.api}/fertilizer/cancel_fertilizer_order';
  static const String _markOrderDeliveredUrl =
      '${KD.api}/fertilizer/mark_as_delivered';

  Future<FertilizerResponse> fetchFertilizers() async {
    try {
      final response = await http.post(
        Uri.parse(_fetchFertilizerUrl),
        headers: {'content-Type': 'application/json'},
        body: jsonEncode({
          "userId": UserSession.userId,
        }),
      ).timeout(_kApiTimeout);
      if (response.statusCode == 200) {
        final Map<String, dynamic> json = jsonDecode(response.body);

        final prefs = await SharedPreferences.getInstance();
        final discount = json['discount'] ?? 0;
        await prefs.setDouble('fertilizer_discount', discount.toDouble());

        return FertilizerResponse.fromJson(json);
      } else {
        throw Exception('Failed to load fertilizers: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching fertilizers: $e');
    }
  }

  // In FertilizerApiService class
  Future<RichFertilizerOrderResponse> fetchFertilizerOrders(
      String farmerId) async {
    try {
      final response = await http.post(
        Uri.parse(_fetchOrdersUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'farmerId': farmerId}),
      ).timeout(_kApiTimeout);
      if (response.statusCode == 200) {
        final Map<String, dynamic> json = jsonDecode(response.body);
        final result = RichFertilizerOrderResponse.fromJson(json);
        await _fillMissingProducts(result.results);
        return result;
      } else {
        throw Exception('Failed to load orders: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching orders: $e');
    }
  }

  /// The orders API returns some lines with only a product id (no
  /// populated product), which showed as "Unknown Product · ₹0". Look those
  /// up in the fertilizer catalogue by id. Best effort: if the catalogue
  /// can't be loaded, the orders still show.
  Future<void> _fillMissingProducts(List<RichFertilizerOrder> orders) async {
    final needsLookup = orders
        .any((o) => o.products.any((line) => line.product.isMissing));
    if (!needsLookup) return;

    final Map<String, Fertilizer> byId = {};
    try {
      final catalogue = await fetchFertilizers();
      for (final f in catalogue.results) {
        if (f.productId.isNotEmpty) byId[f.productId] = f;
        if (f.id.isNotEmpty) byId[f.id] = f;
      }
    } catch (e) {
      debugPrint('Order product lookup failed: $e');
      return;
    }

    for (final order in orders) {
      for (var i = 0; i < order.products.length; i++) {
        final line = order.products[i];
        final match = byId[line.id];
        if (line.product.isMissing && match != null) {
          order.products[i] =
              line.withProduct(NestedProduct.fromFertilizer(match));
        }
      }
    }
  }

  /// `fertilizer/book_fertilizer`. Each product line carries its own
  /// unit price and seller store; the server totals the order.
  ///
  /// Returns a [BookFertilizerResult]; throws only on network errors.
  Future<BookFertilizerResult> bookFertilizerOrder({
    required String userId,
    required List<CartItem> items,
    required String deliveryAddress,
    required String deliveryPincode,
    required num discount,
    String orderMode = 'Online',
    String paymentMode = 'Cash',
  }) async {
    String num2s(num n) =>
        n == n.roundToDouble() ? n.round().toString() : n.toString();
    final body = {
      'userId': userId,
      'orderMode': orderMode,
      'paymentMode': paymentMode,
      'deliveryAddress': deliveryAddress,
      'discount': num2s(discount),
      'deliveryPincode': deliveryPincode,
      'products': [
        for (final item in items)
          {
            'id': item.productId,
            'quantity': item.quantity,
            'price': item.unitPrice == item.unitPrice.roundToDouble()
                ? item.unitPrice.round()
                : item.unitPrice,
            'store_id': item.storeId,
          },
      ],
    };

    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse(_bookFertilizerUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(_kApiTimeout);
    } catch (e) {
      throw Exception('Error booking fertilizer order: $e');
    }
    return BookFertilizerResult.fromResponse(
        response.statusCode, response.body);
  }

  //Ratings
  Future<Map<String, dynamic>> addRating({
    required String fid,
    required String userId,
    required String rating,
    required String comment,
  }) async {
    final Map<String, dynamic> body = {
      "comment": comment,
      "rating": rating,
      "fid": fid,
      "userId": userId,
    };

    try {
      final response = await http.post(
        Uri.parse(_addRatingUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ).timeout(_kApiTimeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Server returned ${response.statusCode}');
      }
    } catch (e) {
      rethrow;
    }
  }

  //Offers
  Future<List<Offer>> fetchFertilizerOffers() async {
    const url = _fertilizersOfferUrl;

    try {
      final response = await http.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'type': 'fertilizer-offers'}),
      ).timeout(_kApiTimeout);

      if (response.statusCode == 200) {
        final jsonData = jsonDecode(response.body);
        final offerResponse = OfferResponse.fromJson(jsonData);
        return offerResponse.offers;
      } else {
        return [];
      }
    } catch (e) {
      return [];
    }
  }

  //Order Cancellation
  Future<Map<String, dynamic>> cancelFertilizerOrder({
    required String orderId,
  }) async {
    try {
      final response = await http.post(
        Uri.parse(_cancelOrderUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'orderId': orderId,
        }),
      ).timeout(_kApiTimeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body)
            as Map<String, dynamic>; // { "status": "success", "message": "..." }
      } else {
        String? message;
        try {
          message = (jsonDecode(response.body)
              as Map<String, dynamic>)['message'] as String?;
        } catch (_) {}
        throw Exception(message ?? 'Failed to cancel order');
      }
    } catch (e) {
      throw Exception('Error cancelling order: $e');
    }
  }

  //Delivery Partner Orders
  Future<RichFertilizerOrderResponse> fetchDeliveryPartnerOrders(
      String deliveryPartnerId) async {
    try {
      final response = await http.post(
        Uri.parse(_fetchOrdersUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'isDeliveryPartner': 'true', // string, not boolean!
          'assignee': deliveryPartnerId,
        }),
      ).timeout(_kApiTimeout);

      if (response.statusCode == 200) {
        final Map<String, dynamic> json = jsonDecode(response.body);

        // Delivery partner returns { "results": [ ... ] }
        final List<dynamic> resultsList =
            json['results'] as List<dynamic>? ?? [];

        return RichFertilizerOrderResponse(
          status: json['status'] ?? 'success',
          message: json['message'] ?? '',
          results: resultsList
              .map((item) =>
                  RichFertilizerOrder.fromJson(item as Map<String, dynamic>))
              .toList(),
        );
      } else {
        throw Exception(
            'Failed to load delivery orders: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Error fetching delivery orders: $e');
    }
  }

  // Mark Order as Delivered
  Future<Map<String, dynamic>> markAsDelivered(
      {required String orderId}) async {
    try {
      final response = await http.post(
        Uri.parse(_markOrderDeliveredUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'orderId': orderId,
        }),
      ).timeout(_kApiTimeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body)
            as Map<String, dynamic>; // { "status": "success", "message": "..." }
      } else {
        String? message;
        try {
          message = (jsonDecode(response.body)
              as Map<String, dynamic>)['message'] as String?;
        } catch (_) {}
        throw Exception(message ?? 'Failed to mark as delivered');
      }
    } catch (e) {
      throw Exception('Error marking order as delivered: $e');
    }
  }
}
