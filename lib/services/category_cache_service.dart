import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smm_power_solutions/services/product_service.dart';
import 'package:smm_power_solutions/models/product_model.dart';

/// Service to pre-fetch and cache category thumbnails using SharedPreferences.
/// Thumbnails are fetched on home screen load (not on card tap) and stored
/// by category type so they are instantly available for the Top Categories grid.
class CategoryCacheService {
  static const String _thumbnailCacheKey = 'category_thumbnails_cache';
  static const String _thumbnailTimestampKey = 'category_thumbnails_timestamp';
  static const Duration _cacheDuration = Duration(hours: 12);

  // In-memory cache for fast access
  static final Map<String, String> _thumbnailCache = {};

  // Singleton
  static final CategoryCacheService _instance = CategoryCacheService._internal();
  factory CategoryCacheService() => _instance;
  CategoryCacheService._internal();

  /// Get the cached thumbnail URL for a given category ID.
  String? getThumbnail(String categoryId) {
    return _thumbnailCache[categoryId];
  }

  /// Get all cached thumbnails as a map of catId -> imageUrl.
  Map<String, String> getAllThumbnails() {
    return Map.unmodifiable(_thumbnailCache);
  }

  /// Load thumbnails from SharedPreferences into memory.
  Future<bool> _loadFromPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedJson = prefs.getString(_thumbnailCacheKey);
      final timestampStr = prefs.getString(_thumbnailTimestampKey);

      if (cachedJson == null || timestampStr == null) {
        debugPrint('[CategoryCacheService] No cached thumbnails found in SharedPreferences.');
        return false;
      }

      // Check if cache is still valid
      final cacheTime = DateTime.tryParse(timestampStr);
      if (cacheTime == null || DateTime.now().difference(cacheTime) > _cacheDuration) {
        debugPrint('[CategoryCacheService] Thumbnail cache expired. Will re-fetch.');
        return false;
      }

      final Map<String, dynamic> decoded = json.decode(cachedJson);
      _thumbnailCache.clear();
      decoded.forEach((key, value) {
        _thumbnailCache[key] = value.toString();
      });

      debugPrint('[CategoryCacheService] Loaded ${_thumbnailCache.length} thumbnails from SharedPreferences cache.');
      _printCacheContents();
      return true;
    } catch (e) {
      debugPrint('[CategoryCacheService] Error loading from SharedPreferences: $e');
      return false;
    }
  }

  /// Save thumbnails from memory to SharedPreferences.
  Future<void> _saveToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_thumbnailCacheKey, json.encode(_thumbnailCache));
      await prefs.setString(_thumbnailTimestampKey, DateTime.now().toIso8601String());
      debugPrint('[CategoryCacheService] Saved ${_thumbnailCache.length} thumbnails to SharedPreferences.');
    } catch (e) {
      debugPrint('[CategoryCacheService] Error saving to SharedPreferences: $e');
    }
  }

  /// Fetch thumbnails for all categories from the API.
  /// This should be called once when the home screen loads.
  /// It fetches the first product for each category and extracts its image URL.
  Future<Map<String, String>> fetchAndCacheAllThumbnails(
    List<Map<String, dynamic>> categories,
  ) async {
    debugPrint('[CategoryCacheService] === Starting thumbnail fetch for ${categories.length} categories ===');

    // First try loading from SharedPreferences
    final hasCache = await _loadFromPrefs();
    if (hasCache && _thumbnailCache.length >= categories.length) {
      debugPrint('[CategoryCacheService] All thumbnails available from cache. Skipping API fetch.');
      return Map.from(_thumbnailCache);
    }

    // Fetch thumbnails from API for each category
    final List<Future<void>> fetchFutures = [];

    for (final category in categories) {
      final String? catId = category['cat_id']?.toString();
      final String? catLabel = category['label']?.toString();

      if (catId == null || catId.isEmpty) continue;

      // Skip if already cached in memory
      if (_thumbnailCache.containsKey(catId)) {
        debugPrint('[CategoryCacheService] Category "$catLabel" (ID: $catId) already cached: ${_thumbnailCache[catId]}');
        continue;
      }

      fetchFutures.add(_fetchThumbnailForCategory(catId, catLabel ?? 'Unknown'));
    }

    // Fetch all in parallel
    if (fetchFutures.isNotEmpty) {
      await Future.wait(fetchFutures);
    }

    // Save to SharedPreferences
    await _saveToPrefs();

    debugPrint('[CategoryCacheService] === Thumbnail fetch complete ===');
    _printCacheContents();

    return Map.from(_thumbnailCache);
  }

  /// Fetch the first product thumbnail for a single category.
  Future<void> _fetchThumbnailForCategory(String catId, String catLabel) async {
    try {
      debugPrint('[CategoryCacheService] Fetching thumbnail for category "$catLabel" (ID: $catId)...');

      final Map<String, dynamic> result =
          await ProductService.fetchProductsByCategory(catId, limit: 1);

      final List<Product> products = List<Product>.from(result['products'] ?? []);

      debugPrint('[CategoryCacheService] Category "$catLabel" (ID: $catId): Got ${products.length} products from API.');

      if (products.isNotEmpty) {
        // Find the first product with a valid image URL
        for (final product in products) {
          final String imageUrl = product.imageUrl;
          final String effectiveUrl = _resolveImageUrl(imageUrl);

          debugPrint('[CategoryCacheService] Category "$catLabel" - Product: "${product.title}", Raw Image: "$imageUrl", Resolved: "$effectiveUrl"');

          if (effectiveUrl.startsWith('http') && ProductService.isValidImageUrl(effectiveUrl)) {
            _thumbnailCache[catId] = effectiveUrl;
            debugPrint('[CategoryCacheService] ✓ Cached thumbnail for "$catLabel" (ID: $catId): $effectiveUrl');
            return;
          }
        }

        // If no valid URL found, try the first product anyway
        final fallbackUrl = _resolveImageUrl(products.first.imageUrl);
        if (fallbackUrl.startsWith('http')) {
          _thumbnailCache[catId] = fallbackUrl;
          debugPrint('[CategoryCacheService] ✓ Cached fallback thumbnail for "$catLabel" (ID: $catId): $fallbackUrl');
        } else {
          debugPrint('[CategoryCacheService] ✗ No valid thumbnail found for "$catLabel" (ID: $catId)');
        }
      } else {
        debugPrint('[CategoryCacheService] ✗ No products returned for "$catLabel" (ID: $catId)');
      }
    } catch (e) {
      debugPrint('[CategoryCacheService] Error fetching thumbnail for category "$catLabel" (ID: $catId): $e');
    }
  }

  /// Resolve a raw image URL into a full absolute URL.
  String _resolveImageUrl(String rawImageUrl) {
    if (rawImageUrl.isEmpty) return '';

    // Already absolute
    if (rawImageUrl.startsWith('http')) {
      // Handle URLs without extensions
      if (!rawImageUrl.contains('.')) {
        return '$rawImageUrl.jpg';
      }
      return rawImageUrl;
    }

    // Relative path from API
    if (rawImageUrl.startsWith('../')) {
      return rawImageUrl.replaceFirst('../', 'https://erpsmart.in/total/');
    }

    // Other relative paths
    if (!rawImageUrl.startsWith('assets/')) {
      String cleanPath = rawImageUrl.startsWith('/') ? rawImageUrl.substring(1) : rawImageUrl;
      return 'https://erpsmart.in/total/$cleanPath';
    }

    return rawImageUrl;
  }

  /// Print all cached content to debug console.
  void _printCacheContents() {
    debugPrint('[CategoryCacheService] ┌─────────────────────────────────────────────');
    debugPrint('[CategoryCacheService] │ CATEGORY THUMBNAIL CACHE CONTENTS');
    debugPrint('[CategoryCacheService] ├─────────────────────────────────────────────');
    if (_thumbnailCache.isEmpty) {
      debugPrint('[CategoryCacheService] │ (empty)');
    } else {
      _thumbnailCache.forEach((catId, url) {
        debugPrint('[CategoryCacheService] │ Cat ID: $catId -> $url');
      });
    }
    debugPrint('[CategoryCacheService] └─────────────────────────────────────────────');
  }

  /// Clear all cached thumbnails.
  Future<void> clearCache() async {
    _thumbnailCache.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_thumbnailCacheKey);
      await prefs.remove(_thumbnailTimestampKey);
      debugPrint('[CategoryCacheService] Cache cleared.');
    } catch (e) {
      debugPrint('[CategoryCacheService] Error clearing cache: $e');
    }
  }
}
