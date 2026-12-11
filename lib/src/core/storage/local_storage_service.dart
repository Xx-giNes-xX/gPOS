import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/pos/domain/models/product.dart';
import '../../features/pos/domain/models/sale.dart';

class LocalStorageService {
  static const String _productsKey = 'gpos_saved_products_v1';
  static const String _salesKey = 'gpos_saved_sales_v1';
  static const String _darkModeKey = 'gpos_dark_mode_v1';

  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static Future<SharedPreferences> _ensurePrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  static List<T> _loadJsonList<T>(
    String key,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    try {
      final jsonString = _prefs?.getString(key);
      if (jsonString == null || jsonString.isEmpty) {
        return [];
      }
      final List<dynamic> decoded = jsonDecode(jsonString) as List<dynamic>;
      final results = <T>[];
      for (final item in decoded) {
        try {
          if (item is Map<String, dynamic>) {
            results.add(fromJson(item));
          }
        } catch (e) {
          debugPrint('Error parsing item in $key: $e');
        }
      }
      return results;
    } catch (e) {
      debugPrint('Error loading $key: $e');
      return [];
    }
  }

  // --- PRODUCTS ---
  static List<Product> loadProducts() {
    return _loadJsonList(_productsKey, Product.fromJson);
  }

  static Future<bool> saveProducts(List<Product> products) async {
    try {
      final prefs = await _ensurePrefs();
      final jsonString = jsonEncode(products.map((p) => p.toJson()).toList());
      return await prefs.setString(_productsKey, jsonString);
    } catch (e) {
      debugPrint('Error saving products: $e');
      return false;
    }
  }

  // --- SALES ---
  static List<Sale> loadSales() {
    final sales = _loadJsonList(_salesKey, Sale.fromJson);
    final hasLegacyImages = sales.any(
      (s) => s.items.any((i) => i.product.imageUrl != null),
    );
    if (hasLegacyImages) {
      // Re-save without duplicated product images to reclaim localStorage quota.
      saveSales(sales);
    }
    return sales;
  }

  static Future<bool> saveSales(List<Sale> sales) async {
    try {
      final prefs = await _ensurePrefs();
      final jsonString = jsonEncode(sales.map((s) => s.toJson()).toList());
      return await prefs.setString(_salesKey, jsonString);
    } catch (e) {
      debugPrint('Error saving sales: $e');
      return false;
    }
  }

  // --- CATEGORIES ---
  static const String _categoriesKey = 'gpos_saved_categories_v2';
  static const List<String> defaultCategories = [];

  static List<String> loadCategories() {
    try {
      final list = _prefs?.getStringList(_categoriesKey);
      if (list == null) {
        return [];
      }
      return list.where((c) {
        final lower = c.trim().toLowerCase();
        return lower.isNotEmpty && lower != 'general' && lower != 'todos';
      }).toList();
    } catch (e) {
      debugPrint('Error loading categories: $e');
      return [];
    }
  }

  static Future<bool> saveCategories(List<String> categories) async {
    try {
      final prefs = await _ensurePrefs();
      return await prefs.setStringList(_categoriesKey, categories);
    } catch (e) {
      debugPrint('Error saving categories: $e');
      return false;
    }
  }

  // --- SETTINGS ---
  static bool loadDarkMode() {
    return _prefs?.getBool(_darkModeKey) ?? false;
  }

  static Future<void> saveDarkMode(bool isDark) async {
    final prefs = await _ensurePrefs();
    await prefs.setBool(_darkModeKey, isDark);
  }
}
