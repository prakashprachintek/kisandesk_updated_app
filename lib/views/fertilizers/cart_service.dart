import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'fertilizer_model.dart';

class CartService {
  static const String _cartKey = 'cart';
  static const String _tempBuyNowCartKey = 'temp_buy_now_cart';

  Future<void> addToCart(CartItem item) async {
    final prefs = await SharedPreferences.getInstance();
    final cart = await getCart();
    final existingItemIndex =
        cart.items.indexWhere((i) => i.key == item.key);

    if (existingItemIndex != -1) {
      // Same product from the same store: add to its quantity.
      final existingItem = cart.items[existingItemIndex];
      cart.items[existingItemIndex] =
          existingItem.withQuantity(existingItem.quantity + item.quantity);
    } else {
      // Add new item
      cart.items.add(item);
    }

    // Update total cart value
    final newTotal = cart.items.fold<double>(
        0, (sum, item) => sum + item.totalValue);
    final updatedCart = Cart(items: cart.items, totalCartValue: newTotal);

    // Save to shared_preferences
    await prefs.setString(_cartKey, jsonEncode(updatedCart.toJson()));
  }

  /// [key] is the line's [CartItem.key] (product + store).
  Future<void> updateQuantity(String key, int newQuantity) async {
    final prefs = await SharedPreferences.getInstance();
    final cart = await getCart();
    final itemIndex = cart.items.indexWhere((i) => i.key == key);

    if (itemIndex != -1 && newQuantity > 0) {
      cart.items[itemIndex] = cart.items[itemIndex].withQuantity(newQuantity);

      // Update total cart value
      final newTotal = cart.items.fold<double>(
          0, (sum, item) => sum + item.totalValue);
      final updatedCart = Cart(items: cart.items, totalCartValue: newTotal);

      await prefs.setString(_cartKey, jsonEncode(updatedCart.toJson()));
    }
  }

  /// [key] is the line's [CartItem.key] (product + store).
  Future<void> removeFromCart(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final cart = await getCart();
    cart.items.removeWhere((item) => item.key == key);

    // Update total cart value
    final newTotal = cart.items.fold<double>(
        0, (sum, item) => sum + item.totalValue);
    final updatedCart = Cart(items: cart.items, totalCartValue: newTotal);

    await prefs.setString(_cartKey, jsonEncode(updatedCart.toJson()));
  }

  Future<Cart> getCart() async {
    final prefs = await SharedPreferences.getInstance();
    final cartJson = prefs.getString(_cartKey);
    if (cartJson == null) {
      return Cart(items: [], totalCartValue: 0.0);
    }
    return Cart.fromJson(jsonDecode(cartJson));
  }

  // TEMP CART FOR BUY NOW
  Future<void> setTempBuyNowCart(Cart cart) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tempBuyNowCartKey, jsonEncode(cart.toJson()));
  }

  Future<Cart> getTempBuyNowCart() async {
    final prefs = await SharedPreferences.getInstance();
    final json = prefs.getString(_tempBuyNowCartKey);
    if (json == null) return Cart(items: [], totalCartValue: 0.0);
    return Cart.fromJson(jsonDecode(json));
  }

  Future<void> clearTempBuyNowCart() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tempBuyNowCartKey);
  }

  Future<void> clearCart() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cartKey);
  }
}