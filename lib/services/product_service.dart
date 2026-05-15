import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'dart:math'; // Import for Random
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:smm_power_solutions/models/product_model.dart';
import 'package:smm_power_solutions/models/ad_model.dart'; // NEW: Import ad_model.dart
import 'package:smm_power_solutions/models/deal_model.dart'; // NEW: Import deal_model.dart
import 'package:collection/collection.dart'; // Import for firstWhereOrNull

class ProductService extends ChangeNotifier {
  static List<Product> _allProducts =
      []; // Stores all unique products (by their generated ID)
  // FIX: Changed from Map<String, String> to Map<String, dynamic>
  static List<Map<String, dynamic>> _allCategories = [];
  static final List<String> _validImageUrls =
      []; // List to store valid API image URLs
  static final Random _random =
      Random(); // Random instance for selecting image URLs
  
  // NEW: Cached Ads and Deals
  static List<Ad> _cachedAds = [];
  static List<Deal> _cachedDeals = [];

  // NEW: Wishlist variables
  static List<String> _wishlistProductIds = [];
  static const String _wishlistKey = 'wishlist_products';

  static const String _productApiUrl = 'https://erpsmart.in/total/api/m_api/';
  // UPDATED API PARAMETERS
  static const String _cid = '44555666'; // Consistent CID
  static const String _ln = '123';
  static const String _lt = '123';
  static const String _deviceId = '123';
  static const String _productsCacheKey = 'cached_products';
  static const String _categoriesCacheKey = 'cached_categories';
  static const String _cacheTimestampKey = 'cache_timestamp';
  static const Duration _cacheDuration = Duration(hours: 24);

  // NEW: Wishlist initialization
  static Future<void> _initWishlist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final wishlistJson = prefs.getString(_wishlistKey);
      if (wishlistJson != null) {
        _wishlistProductIds = List<String>.from(json.decode(wishlistJson));
        debugPrint(
          'ProductService: Loaded ${_wishlistProductIds.length} items from wishlist',
        );
      }
    } catch (e) {
      debugPrint('ProductService: Error loading wishlist: $e');
    }
  }

  // NEW: Save wishlist to SharedPreferences
  static Future<void> _saveWishlist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_wishlistKey, json.encode(_wishlistProductIds));
    } catch (e) {
      debugPrint('ProductService: Error saving wishlist: $e');
    }
  }

  // NEW: Add product to wishlist
  static Future<void> addToWishlist(String productId) async {
    if (!_wishlistProductIds.contains(productId)) {
      _wishlistProductIds.add(productId);
      await _saveWishlist();
      debugPrint('ProductService: Added product $productId to wishlist');
    }
  }

  // NEW: Remove product from wishlist
  static Future<void> removeFromWishlist(String productId) async {
    if (_wishlistProductIds.contains(productId)) {
      _wishlistProductIds.remove(productId);
      await _saveWishlist();
      debugPrint('ProductService: Removed product $productId from wishlist');
    }
  }

  // NEW: Check if product is in wishlist
  static bool isInWishlist(String productId) {
    return _wishlistProductIds.contains(productId);
  }

  // NEW: Get all wishlist products
  static List<Product> getWishlistProducts() {
    return _allProducts
        .where(
          (product) =>
              _wishlistProductIds.contains(product.mainProductId) ||
              product.availableSizes.any(
                (size) => _wishlistProductIds.contains(size.proId.toString()),
              ),
        )
        .toList();
  }

  // NEW: Toggle product in wishlist
  static Future<void> toggleWishlist(String productId) async {
    if (isInWishlist(productId)) {
      await removeFromWishlist(productId);
    } else {
      await addToWishlist(productId);
    }
  }

  // Check network connectivity
  static Future<bool> _hasNetwork() async {
    try {
      final connectivityResult = await Connectivity().checkConnectivity();
      return connectivityResult != ConnectivityResult.none;
    } catch (e) {
      debugPrint('ProductService: Error checking network: $e');
      return false;
    }
  }

  // Check if cache is valid
  static Future<bool> _isCacheValid(SharedPreferences prefs) async {
    final timestamp = prefs.getString(_cacheTimestampKey);
    if (timestamp == null) return false;
    final cacheTime = DateTime.parse(timestamp);
    return DateTime.now().difference(cacheTime) < _cacheDuration;
  }

  // Helper to get a random valid API image URL for products missing an image
  static String getRandomValidImageUrl() {
    if (_validImageUrls.isEmpty) return '';
    return _validImageUrls[_random.nextInt(_validImageUrls.length)];
  }

  // Save to cache
  static Future<void> _saveToCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final productsJson = _allProducts.map((p) => p.toJson()).toList();
      await prefs.setString(_productsCacheKey, json.encode(productsJson));
      await prefs.setString(_categoriesCacheKey, json.encode(_allCategories));
      
      // Cache Ads and Deals
      final adsJson = _cachedAds.map((a) => a.toJson()).toList();
      await prefs.setString('cached_ads', json.encode(adsJson));
      final dealsJson = _cachedDeals.map((d) => d.toJson()).toList();
      await prefs.setString('cached_deals', json.encode(dealsJson));

      await prefs.setString(
        _cacheTimestampKey,
        DateTime.now().toIso8601String(),
      );
      debugPrint(
        'ProductService: Cached ${_allProducts.length} products and ${_allCategories.length} categories.',
      );
    } catch (e) {
      debugPrint('ProductService: Error saving to cache: $e');
    }
  }

  // Load from cache
  static Future<bool> _loadFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final productsJson = prefs.getString(_productsCacheKey);
      final categoriesJson = prefs.getString(_categoriesCacheKey);

      if (productsJson == null || categoriesJson == null) {
        debugPrint('ProductService: No cache found.');
        return false;
      }

      if (!await _isCacheValid(prefs)) {
        debugPrint('ProductService: Cache expired.');
        return false;
      }

      final List<dynamic> productsData = json.decode(productsJson);
      final List<dynamic> categoriesData = json.decode(categoriesJson);

      _allProducts =
          productsData
              .map((data) => Product.fromJson(data as Map<String, dynamic>))
              .toList();
      
      // FIX: Convert cached categories to Map<String, dynamic>
      _allCategories = categoriesData
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();

      // Load Ads from cache
      final adsJson = prefs.getString('cached_ads');
      if (adsJson != null) {
        final List<dynamic> decodedAds = json.decode(adsJson);
        _cachedAds = decodedAds.map((item) => Ad.fromJson(item)).toList();
      }

      // Load Deals from cache
      final dealsJson = prefs.getString('cached_deals');
      if (dealsJson != null) {
        final List<dynamic> decodedDeals = json.decode(dealsJson);
        _cachedDeals = decodedDeals.map((item) => Deal.fromJson(item)).toList();
      }

      // FIX: Populate _validImageUrls with unique image URLs only
      _validImageUrls.clear();
      final Set<String> uniqueImageUrls = {};
      for (var product in _allProducts) {
        if (isValidImageUrl(product.imageUrl) && !uniqueImageUrls.contains(product.imageUrl)) {
          uniqueImageUrls.add(product.imageUrl);
          _validImageUrls.add(product.imageUrl);
        }
      }

      debugPrint(
        'ProductService: Loaded ${_allProducts.length} products and ${_allCategories.length} categories from cache. Found ${_validImageUrls.length} unique valid image URLs.',
      );
      return true;
    } catch (e) {
      debugPrint('ProductService: Error loading from cache: $e');
      return false;
    }
  }

  // NEW: Preload all necessary data (categories, products, ads, deals)
  static Future<void> preloadAll() async {
    debugPrint('ProductService: Preloading all data (fire and forget)...');
    try {
      // Load categories first as they are needed for products
      await loadCategoriesFromApi();
      
      // Load other data in parallel
      await Future.wait([
        _fetchProductsForAllCategories(),
        fetchAds(),
        fetchDealsOfTheDay(),
      ]);
      
      debugPrint('ProductService: All data preloaded successfully.');
    } catch (e) {
      debugPrint('ProductService: Error during preloading: $e');
    }
  }

  // Static initialization to be called before runApp
  static Future<void> initializeStatic() async {
    debugPrint('ProductService: Static Initialization...');
    await _initWishlist();
    await _loadFromCache();
  }

  // Initialize method to handle API disconnection and initial data loading
  Future<void> initialize() async {
    debugPrint('ProductService: Initializing...');
    await _initWishlist(); // NEW: Initialize wishlist
    if (await _loadFromCache()) {
      debugPrint('ProductService: Using cached data.');
      // If cache is valid, still attempt to update in background if network is present
      if (await _hasNetwork()) {
        _fetchAndUpdateCache(); // Non-blocking background update
      }
      return;
    }

    // If no valid cache, proceed with network fetch or dummy fallback
    if (!await _hasNetwork()) {
      debugPrint('ProductService: No network. Loading dummy data.');
      _loadDummyCategoriesFallback();
      _loadDummyProductsFallback();
      await _saveToCache(); // Save dummy data to cache
      notifyListeners();
      return;
    }

    try {
      debugPrint('ProductService: Network available. Fetching from APIs...');
      await preloadAll(); // Use preloadAll for initial fetch
      await _saveToCache(); // Cache the fetched data
      notifyListeners();
      debugPrint('ProductService: Initial API fetch and caching complete.');
    } catch (e) {
      debugPrint(
        'ProductService: API failed during initialization: $e. Loading dummy data.',
      );
      _loadDummyCategoriesFallback();
      _loadDummyProductsFallback();
      await _saveToCache(); // Save dummy data to cache
      notifyListeners();
    }
  }

  // Background fetch to update cache (called after initial load if network is present)
  Future<void> _fetchAndUpdateCache() async {
    if (!await _hasNetwork()) {
      debugPrint(
        'ProductService: No network for background fetch. Skipping cache update.',
      );
      return;
    }
    try {
      debugPrint('ProductService: Performing background cache update...');
      await loadCategoriesFromApi(); // Refresh categories
      await _fetchProductsForAllCategories(); // Refresh products for all categories
      await _saveToCache(); // Save refreshed data
      notifyListeners(); // Notify UI of refreshed data
      debugPrint('ProductService: Background cache update completed.');
    } catch (e) {
      debugPrint('ProductService: Background fetch failed: $e');
    }
  }

  // FIXED: Method to fetch products for ALL categories and populate _allProducts
  static Future<void> _fetchProductsForAllCategories() async {
    debugPrint('ProductService: Starting _fetchProductsForAllCategories...');
    
    // Create temporary storage to avoid clearing the main list and causing UI flicker
    final List<Product> tempProducts = [];
    final Set<String> tempValidImageUrls = {};
    
    final Set<String> seenProductMainIds = {}; // For main product IDs
    final Set<int> seenProIds = {}; // For individual product size IDs
    final Set<String> seenImageUrls = {}; // NEW: Track unique image URLs

    if (_allCategories.isEmpty) {
      debugPrint(
        'ProductService: Categories not loaded yet. Calling loadCategoriesFromApi...',
      );
      await loadCategoriesFromApi();
      if (_allCategories.isEmpty) {
        debugPrint(
          'ProductService: Categories still empty after attempting to load.',
        );
        return;
      }
    }

    // Use Future.wait to fetch products for all categories in parallel
    await Future.wait(_allCategories.map((category) async {
      final String categoryId = category['cat_id']!.toString();
      debugPrint(
        'ProductService: Fetching products for category: ${category['label']} (ID: $categoryId)',
      );
      try {
        final Map<String, dynamic> result = await fetchProductsByCategory(
          categoryId,
          offset: 0,
          limit: 999999999,
        );
        final List<Product> fetchedCategoryProducts = result['products'];
        debugPrint(
          'ProductService: Received ${fetchedCategoryProducts.length} products for category ID $categoryId.',
        );

        for (var product in fetchedCategoryProducts) {
          // Check for duplicate mainProductId AND individual proIds
          if (!seenProductMainIds.contains(product.mainProductId)) {
            seenProductMainIds.add(product.mainProductId);

            // Also check each size's proId for uniqueness
            final List<ProductSize> uniqueSizes = [];
            for (var size in product.availableSizes) {
              if (!seenProIds.contains(size.proId)) {
                seenProIds.add(size.proId);
                uniqueSizes.add(size);
              }
            }

            if (uniqueSizes.isNotEmpty) {
              // Create product with only unique sizes
              final uniqueProduct = product.copyWith(
                availableSizes: uniqueSizes,
              );
              tempProducts.add(uniqueProduct);

              // FIX: Only add unique image URLs
              if (isValidImageUrl(product.imageUrl) && !seenImageUrls.contains(product.imageUrl)) {
                seenImageUrls.add(product.imageUrl);
                tempValidImageUrls.add(product.imageUrl);
              }
            }
          }
        }
      } catch (e) {
        debugPrint(
          'ProductService: Error fetching products for category $categoryId: $e',
        );
      }
    }));

    // Update the main lists only after ALL fetches are complete
    _allProducts = tempProducts;
    _validImageUrls.clear();
    _validImageUrls.addAll(tempValidImageUrls);

    debugPrint(
      'ProductService: Finished _fetchProductsForAllCategories. Total products: ${_allProducts.length}',
    );
    debugPrint('ProductService: Unique valid image URLs: ${_validImageUrls.length}');
  }

  // FIXED: This method fetches products for a single category and returns them.
  // It now accepts offset and limit for pagination.
  static Future<Map<String, dynamic>> fetchProductsByCategory(
    String categoryId, {
    int offset = 0,
    int limit = 10,
  }) async {
    debugPrint(
      'ProductService: Fetching products for category ID: $categoryId',
    );
    List<Product> products = [];
    bool hasMore = false;
    final Set<String> seenProductMainIds = {};
    final Set<int> seenProIds = {};

    try {
      final requestBody = {
        'cid': _cid,
        'type': '2057',
        'ln': _ln,
        'lt': _lt,
        'device_id': _deviceId,
        'cat_id': categoryId,
        'offset': offset.toString(),
        'limit': limit.toString(),
      };

      final response = await http
          .post(
            Uri.parse(_productApiUrl),
            headers: {'Content-Type': 'application/x-www-form-urlencoded'},
            body: requestBody,
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = json.decode(response.body);
        print(
          'ProductService: Response for category $categoryId: $responseData',
        );

        if (responseData['status'] == 'success' &&
            responseData['data'] is List) {
          final List<dynamic> rawApiProductsData = responseData['data'];

          for (var item in rawApiProductsData) {
            String productName =
                item['pro_name'] as String? ?? 'Unknown Product';
            String technicalName =
                item['technical_name'] as String? ?? 'No Description';
            
            // FILTER: Remove 'CALIBUR PRO' as requested by the user
            if (productName.toUpperCase().contains('CALIBUR PRO') || 
                technicalName.toUpperCase().contains('CALIBUR PRO')) {
              debugPrint('ProductService: Filtering out CALIBUR PRO product.');
              continue;
            }

            String categoryName =
                item['category_name'] as String? ?? 'Uncategorized';
          
          // FIX: Better image URL handling
          String imageUrl = item['image'] as String? ?? '';
          
          // Ensure image URL is properly formatted
          if (imageUrl.isNotEmpty && !imageUrl.startsWith('http')) {
            // If it's a relative path, construct absolute URL
            if (imageUrl.startsWith('../')) {
              imageUrl = imageUrl.replaceFirst('../', 'https://erpsmart.in/total/');
            } else if (!imageUrl.startsWith('assets/')) {
              imageUrl = 'https://erpsmart.in/total/$imageUrl';
            }
          }

            // Generate a more unique mainProductId
            String productMainId =
                '${productName}_${categoryId}_${item['pro_id']}';

            final Set<ProductSize> uniqueSizes = {};
            int? initialSelectedUnitProId;

            if (item.containsKey('sizes') && item['sizes'] is List) {
              for (var sizeJson in (item['sizes'] as List)) {
                try {
                  final parsedSize = ProductSize.fromJson(
                    sizeJson as Map<String, dynamic>,
                  );
                  if (!seenProIds.contains(parsedSize.proId)) {
                    seenProIds.add(parsedSize.proId);
                    uniqueSizes.add(parsedSize);
                    initialSelectedUnitProId ??= parsedSize.proId;
                  }
                } catch (e) {
                  debugPrint('Error parsing size: $e');
                }
              }
            }

            // Fallback for products without sizes
            if (uniqueSizes.isEmpty) {
              final int fallbackProId = (item['pro_id'] as num?)?.toInt() ?? 0;
              if (!seenProIds.contains(fallbackProId)) {
                seenProIds.add(fallbackProId);
                uniqueSizes.add(
                  ProductSize(
                    proId: fallbackProId,
                    size: 'Unit',
                    price: (item['mrp'] as num?)?.toDouble() ?? 0.0,
                    sellingPrice: (item['selling_price'] as num?)?.toDouble(),
                  ),
                );
                initialSelectedUnitProId = fallbackProId;
              }
            }

            if (uniqueSizes.isNotEmpty &&
                !seenProductMainIds.contains(productMainId)) {
              seenProductMainIds.add(productMainId);
              final product = Product(
                mainProductId: productMainId,
                title: productName,
                subtitle: technicalName,
                imageUrl: imageUrl,
                category: categoryName,
                categoryId: categoryId,
                availableSizes: uniqueSizes.toList(),
                initialSelectedUnitProId: initialSelectedUnitProId,
              );
              products.add(product);

              // Add to global list if not already there so categories screen can find it
              if (!_allProducts.any((p) => p.mainProductId == productMainId)) {
                _allProducts.add(product);
              }
            }
          }
          hasMore = rawApiProductsData.length == limit;
        }
      }
    } catch (e) {
      debugPrint('Error fetching products: $e');
    }

    return {'products': products, 'hasMore': hasMore};
  }

  /// NEW: Static method to fetch advertisement data from API (type 1020)
static Future<List<Ad>> fetchAds() async {
  debugPrint(
    'ProductService: Attempting to load Ads data from API via POST (type=1020): $_productApiUrl',
  );
  List<Ad> ads = [];
  try {
    final prefs = await SharedPreferences.getInstance();

    double? latitude = prefs.getDouble('latitude');
    double? longitude = prefs.getDouble('longitude');
    String? deviceId = prefs.getString('device_id');

    final requestBody = {
      'cid': _cid,
      'type': '1020',
      'ln': latitude?.toString() ?? '1',
      'lt': longitude?.toString() ?? '1',
      'device_id': deviceId ?? '1',
    };

    final response = await http
        .post(
          Uri.parse(_productApiUrl),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: requestBody,
        )
        .timeout(const Duration(seconds: 30));

    debugPrint(
      'ProductService: Response Status Code (type=1020): ${response.statusCode}',
    );
    debugPrint(
      'ProductService: Raw Response Body (type=1020): ${response.body}',
    );

    if (response.statusCode == 200) {
      final Map<String, dynamic> responseData = json.decode(response.body);
      if (responseData['error'] == false && responseData['deals'] is List) {
        final List<dynamic> rawAdsData = responseData['deals'];
        ads = []; // Clear current list to populate fresh
        for (var item in rawAdsData) {
          // Create Ad object matching your actual Ad model
          ads.add(Ad(
            adId: (item['ad_id'] as num).toInt(),
            adName: item['ad_name'] as String,
            banner: item['ad'] as String,
          ));
        }
        _cachedAds = ads; // Update static cache
        _saveToCache(); // Persist to local storage
        debugPrint(
          'ProductService: Successfully parsed ${ads.length} ads from API (type=1020).',
        );
      } else {
        debugPrint(
          'ProductService: API response for Ads (type=1020) invalid or error: ${responseData['message']}. Response: $responseData. Returning empty list.',
        );
      }
    } else {
      debugPrint(
        'ProductService: Failed to load Ads (type=1020). Status code: ${response.statusCode}. Response: ${response.body}. Returning empty list.',
      );
    }
  } on TimeoutException catch (_) {
    debugPrint(
      'ProductService: Request for Ads (type=1020) timed out. Returning empty list.',
    );
  } on http.ClientException catch (e) {
    debugPrint(
      'ProductService: Network error for Ads (type=1020): $e. Returning empty list.',
    );
  } catch (e) {
    debugPrint(
      'ProductService: Unexpected error fetching Ads (type=1020): $e. Returning empty list.',
    );
  }
  
  // If API failed but we have cached ads, return them
  if (ads.isEmpty && _cachedAds.isNotEmpty) {
    return _cachedAds;
  }
  
  return ads;
}

static List<Ad> getCachedAds() => _cachedAds;
static List<Deal> getCachedDeals() => _cachedDeals;
  
  
  
  /// NEW: Static method to fetch Deals of the Day data from API (type 1021)
static Future<List<Deal>> fetchDealsOfTheDay() async {
  debugPrint(
    'ProductService: Attempting to load Deals of the Day data from API via POST (type=1021): $_productApiUrl',
  );
  List<Deal> deals = [];
  try {
    final prefs = await SharedPreferences.getInstance();

    double? latitude = prefs.getDouble('latitude');
    double? longitude = prefs.getDouble('longitude');
    String? deviceId = prefs.getString('device_id');

    final requestBody = {
      'cid': _cid,
      'type': '1021',
      'lt': latitude?.toString() ?? '1',
      'ln': longitude?.toString() ?? '1',
      'device_id': deviceId ?? '1',
    };

    final response = await http
        .post(
          Uri.parse(_productApiUrl),
          headers: {
            'Content-Type': 'application/x-www-form-urlencoded',
            'Accept': 'application/json',
          },
          body: requestBody,
        )
        .timeout(const Duration(seconds: 30));

    debugPrint(
      'ProductService: Response Status Code (type=1021): ${response.statusCode}',
    );
    debugPrint(
      'ProductService: Raw Response Body (type=1021): ${response.body}',
    );

    if (response.statusCode == 200) {
      final Map<String, dynamic> responseData = json.decode(response.body);
      if (responseData['error'] == false && responseData['deals'] is List) {
        final List<dynamic> rawDealsData = responseData['deals'];
        
        for (var dealItem in rawDealsData) {
          // Extract the deal-level information
          final int dealId = dealItem['deal_id'] as int? ?? 0;
          final String dealName = dealItem['deal_name'] as String? ?? '';
          
          // Fix banner URL - add .jpg extension if missing
          String bannerUrl = dealItem['banner'] as String? ?? '';
          if (bannerUrl.isNotEmpty && !bannerUrl.contains('.')) {
            bannerUrl = '$bannerUrl.jpg'; // Add default extension
          }
          
          final String startDate = dealItem['start_date'] as String? ?? '';
          final String endDate = dealItem['end_date'] as String? ?? '';
          final String startTime = dealItem['start_time'] as String? ?? '';
          final String endTime = dealItem['end_time'] as String? ?? '';
          
          // Check if there are products in this deal
          if (dealItem.containsKey('products') && dealItem['products'] is List) {
            final List<dynamic> productsList = dealItem['products'];
            
            // Create a separate Deal object for each product in the products array
            for (var productItem in productsList) {
              // Extract product information
              final int productId = (productItem['product_id'] as num?)?.toInt() ?? 0;
              final String productName = productItem['product_name'] as String? ?? '';
              
              // Fix product image URL
              String productImgUrl = productItem['product_img'] as String? ?? '';
              if (productImgUrl.isEmpty) {
                // If product image is empty, return empty string so OptimizedImage handles it
                productImgUrl = '';
              } else if (!productImgUrl.startsWith('http')) {
                // If relative URL, construct absolute URL
                if (productImgUrl.startsWith('../')) {
                  productImgUrl = productImgUrl.replaceFirst('../', 'https://erpsmart.in/total/');
                } else {
                  productImgUrl = 'https://erpsmart.in/total/$productImgUrl';
                }
              }
              
              final String dealPrice = productItem['deal_price'] as String? ?? '0';
              final String originalPrice = productItem['original_price'] as String? ?? '0';
              final String discountPercent = productItem['discount_percent'] as String? ?? '0%';
              
              // Parse prices, removing any '%' symbols if present
              double parsePrice(String priceStr) {
                if (priceStr.isEmpty) return 0.0;
                // Remove any '%' symbols and trim
                String cleaned = priceStr.replaceAll('%', '').trim();
                return double.tryParse(cleaned) ?? 0.0;
              }
              
              // Create a Deal object for this product
              // Using the product's data for product-specific fields
              // and deal-level data for deal-specific fields
              final Map<String, dynamic> flatDealJson = {
                'deal_id': dealId,
                'deal_name': dealName,
                'start_date': startDate,
                'end_date': endDate,
                'banner': bannerUrl, // Now with proper extension
                'pro_id': productId, // Use product_id as pro_id
                'product_name': productName,
                'size': 'Unit', // Default size since not in response
                'mrp': parsePrice(originalPrice),
                'selling_price': parsePrice(dealPrice),
                'product_img': productImgUrl,
              };
              
              try {
                final deal = Deal.fromJson(flatDealJson);
                deals.add(deal);
              } catch (e) {
                debugPrint('ProductService: Error creating Deal object: $e');
              }
            }
          }
        }
        _cachedDeals = deals; // Update static cache
        _saveToCache(); // Persist to local storage
        debugPrint(
          'ProductService: Successfully parsed ${deals.length} deals from API (type=1021).',
        );
      } else {
        debugPrint(
          'ProductService: API response for Deals (type=1021) invalid or error: ${responseData['message']}. Response: $responseData. Returning empty list.',
        );
      }
    } else {
      debugPrint(
        'ProductService: Failed to load Deals (type=1021). Status code: ${response.statusCode}. Response: ${response.body}. Returning empty list.',
      );
    }
  } on TimeoutException catch (_) {
    debugPrint(
      'ProductService: Request for Deals (type=1021) timed out. Returning empty list.',
    );
  } on http.ClientException catch (e) {
    debugPrint(
      'ProductService: Network error for Deals (type=1021): $e. Returning empty list.',
    );
  } catch (e) {
    debugPrint(
      'ProductService: Unexpected error fetching Deals (type=1021): $e. Returning empty list.',
    );
  }

  // If API failed but we have cached deals, return them
  if (deals.isEmpty && _cachedDeals.isNotEmpty) {
    return _cachedDeals;
  }

  return deals;
}



  // FIXED: Updated to store as Map<String, dynamic>
  static Future<void> loadCategoriesFromApi() async {
    debugPrint(
      'ProductService: Attempting to load CATEGORIES data from API via POST (type=1014): $_productApiUrl',
    );

    try {
      final prefs = await SharedPreferences.getInstance();

      double? latitude = prefs.getDouble('latitude');
      double? longitude = prefs.getDouble('longitude');
      String? deviceId = prefs.getString('device_id');

      final requestBody = {
        'cid': _cid, // Use the consistent CID
        'type': '1014',
        'lt': latitude?.toString() ?? '1',
        'ln': longitude?.toString() ?? '1',
        'device_id': deviceId ?? '1',
      };

      final response = await http
          .post(
            Uri.parse(_productApiUrl),
            headers: {
              'Content-Type': 'application/x-www-form-urlencoded',
              'Accept': 'application/json',
            },
            body: requestBody,
          )
          .timeout(const Duration(seconds: 30));

      debugPrint(
        'ProductService: Response from server for loadCategoriesFromApi: ${response.body}',
      );
      debugPrint(
        'ProductService: Response Status Code (type=1014): ${response.statusCode}',
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> apiResponse = json.decode(response.body);

        if (apiResponse['status'] == 'success' && apiResponse['data'] is List) {
          final List<dynamic> categoriesData = apiResponse['data'];
          final List<Map<String, dynamic>> tempCategories = [];

          // Map actual API category names to available local icon assets
          final Map<String, String> categoryIconMapping = {
            'ELECTRICAL': 'assets/elect.png',
            'SOLAR': 'assets/solar_panel.png',
            'BATTERY': 'assets/bat.png',
            'SOLAR FAN': 'assets/solar_fan.png',
            'SOLAR LIGHT': 'assets/solar_light.png',
          };

          for (var item in categoriesData) {
            // Check multiple possible keys for category name
            String catName = (item['cat_name'] ?? item['category'] ?? item['label'] ?? '').toString().trim();
            String catId = item['cat_id']?.toString() ?? '';
            
            // If name is still empty, use a generic name or ID
            if (catName.isEmpty) {
              catName = 'Category $catId';
            }

            // Map the icon asset path based on category name
            String iconPath = 'assets/placeholder_category.png';
            categoryIconMapping.forEach((key, value) {
              if (catName.toUpperCase().contains(key)) {
                iconPath = value;
              }
            });

            tempCategories.add({
              'cat_id': catId,
              'label': catName.toUpperCase(),
              'icon': iconPath,
              'thumbnail': item['thumbnail']?.toString() ?? '',
            });
          }
          
          _allCategories = tempCategories;
          debugPrint(
            'ProductService: Successfully loaded ${_allCategories.length} categories.',
          );
        }
      }
    } on TimeoutException catch (_) {
      debugPrint('ProductService: Request (type=1014) timed out.');
    } on http.ClientException catch (e) {
      debugPrint('ProductService: Network error for type 1014: $e');
    } catch (e) {
      debugPrint('ProductService: Unexpected error fetching categories for type 1014: $e');
    }
  }

  // This method is no longer used for determining product categories from API response
  // as category_name is directly available in the 1041 API response.
  // It is kept for backward compatibility with dummy data or if category_name is ever null.
  static String _determineCategory(String proNameLower) {
    if (proNameLower.contains('insecticide') ||
        proNameLower.contains('buggone') ||
        proNameLower.contains('pestguard')) {
      return 'INSECTICIDE';
    } else if (proNameLower.contains('fungicide') ||
        proNameLower.contains('aurastar') ||
        proNameLower.contains('azeem') ||
        proNameLower.contains('valax') ||
        proNameLower.contains('stabinil') ||
        proNameLower.contains('orbiter') ||
        proNameLower.contains('aurastin') ||
        proNameLower.contains('benura') ||
        proNameLower.contains('hello') ||
        proNameLower.contains('capzola') ||
        proNameLower.contains('runner') ||
        proNameLower.contains('panonil') ||
        proNameLower.contains('kurazet') ||
        proNameLower.contains('aurobat') ||
        proNameLower.contains('scara') ||
        proNameLower.contains('hexaura') ||
        proNameLower.contains('auralaxil') ||
        proNameLower.contains('rio gold') ||
        proNameLower.contains('aura m 45') ||
        proNameLower.contains('intac') ||
        proNameLower.contains('whita') ||
        proNameLower.contains('proconzo') ||
        proNameLower.contains('aura sulfa') ||
        proNameLower.contains('cembra') ||
        proNameLower.contains('tridot') ||
        proNameLower.contains('alastor') ||
        proNameLower.contains('tebuconz') ||
        proNameLower.contains('valimin')) {
      return 'FUNGICIDE';
    } else if (proNameLower.contains('herbicide') ||
        proNameLower.contains('weed killer')) {
      return 'HERBICIDE';
    } else if (proNameLower.contains('plant growth regulator') ||
        proNameLower.contains('new super growth') ||
        proNameLower.contains('growth') ||
        proNameLower.contains('promoter') ||
        proNameLower.contains('flourish')) {
      return 'PLANT GROWTH REGULATOR';
    } else if (proNameLower.contains('organic biostimulant') ||
        proNameLower.contains('bio-growth')) {
      return 'ORGANIC BIOSTIMULANT';
    } else if (proNameLower.contains('liquid fertilizer') ||
        proNameLower.contains('ferra')) {
      return 'LIQUID FERTILIZER';
    } else if (proNameLower.contains('micronutrient') ||
        proNameLower.contains('zinc') ||
        proNameLower.contains('bora')) {
      return 'MICRONUTRIENTS';
    } else if (proNameLower.contains('bio fertiliser') ||
        proNameLower.contains('aura vam') ||
        proNameLower.contains('soil rich')) {
      return 'BIO FERTILISER';
    } else {
      return 'Uncategorized';
    }
  }

  static void _loadDummyProductsFallback() {
    debugPrint(
      'ProductService: Loading static dummy product data for fallback.',
    );
    _allProducts.clear();
    final List<Map<String, dynamic>> dummyProductsData = [
      {
        "image": "assets/Valaxa.png",
        "pro_name": "AURA VAM (Dummy)",
        "technical_name": "Vermiculate Based Granular (Dummy)",
        "category_name": "BIO FERTILISER", // Added category_name for dummy
        "pro_id": 1001, // Dummy main pro_id
        "sizes": [
          {
            "pro_id": 100101,
            "size": "500 GRM",
            "mrp": 500.0, 
            "selling_price": 450.0,
          },
          {
            "pro_id": 100102,
            "size": "1 KG",
            "mrp": 900.0,
            "selling_price": 800.0,
          },
          {
            "pro_id": 100103,
            "size": "5 KG",
            "mrp": 4000.0,
            "selling_price": 3500.0,
          },
        ],
      },
      {
        "image": "assets/hyfen.png",
        "pro_name": "RAPI FERRA (Dummy)",
        "technical_name": "EDTA Chelated Ferrous 12 % (Dummy)",
        "category_name": "MICRONUTRIENTS", // Added category_name for dummy
        "pro_id": 1002, // Dummy main pro_id
        "sizes": [
          {
            "pro_id": 100201,
            "size": "500 GRM",
            "mrp": 600.0,
            "selling_price": 550.0,
          },
          {
            "pro_id": 100202,
            "size": "1 KG",
            "mrp": 1100.0,
            "selling_price": 1000.0,
          },
          {
            "pro_id": 100203,
            "size": "5 KG",
            "mrp": 5000.0,
            "selling_price": 4500.0,
          },
        ],
      },
      {
        "image": "assets/Oxyfen.png",
        "pro_name": "BUGGONE (Dummy)",
        "technical_name": "Powerful Insecticide (Dummy)",
        "category_name": "INSECTICIDE", // Added category_name for dummy
        "pro_id": 1003, // Dummy main pro_id
        "sizes": [
          {
            "pro_id": 100301,
            "size": "100 ML",
            "mrp": 900.0,
            "selling_price": 850.0,
          },
          {
            "pro_id": 100302,
            "size": "250 ML",
            "mrp": 1500.0,
            "selling_price": 1400.0,
          },
        ],
      },
      {
        "image": "assets/Valaxa.png",
        "pro_name": "AURASTAR Fungicide (Dummy)",
        "technical_name": "Systemic fungicide (Dummy)",
        "category_name": "FUNGICIDE", // Added category_name for dummy
        "pro_id": 1004, // Dummy main pro_id
        "sizes": [
          {
            "pro_id": 100401,
            "size": "250 ML",
            "mrp": 950.0,
            "selling_price": 900.0,
          },
          {
            "pro_id": 100402,
            "size": "500 ML",
            "mrp": 1550.0,
            "selling_price": 1450.0,
          },
        ],
      },
      {
        "image": "assets/hyfen.png",
        "pro_name": "FLOURISH Promoter (Dummy)",
        "technical_name": "Promotes flowering (Dummy)",
        "category_name":
            "PLANT GROWTH REGULATOR", // Added category_name for dummy
        "pro_id": 1005, // Dummy main pro_id
        "sizes": [
          {
            "pro_id": 100501,
            "size": "500 ML",
            "mrp": 1100.0,
            "selling_price": 1000.0,
          },
          {
            "pro_id": 100502,
            "size": "1 L",
            "mrp": 2000.0,
            "selling_price": 1800.0,
          },
        ],
      },
    ];

    final seenProductMainIds = <String>{};
    final List<Product> productsToProcess = [];

    for (var item in dummyProductsData) {
      String productName = item['pro_name'] as String? ?? 'Unknown Product';
      String technicalName =
          item['technical_name'] as String? ?? 'No Description';
      String categoryName = item['category_name'] as String? ?? 'Uncategorized';
      String imageUrl = item['image'] as String? ?? '';

      String productMainId =
          '${productName.replaceAll(' ', '_').toLowerCase()}_${categoryName.replaceAll(' ', '_').toLowerCase()}';

      final Set<ProductSize> uniqueSizes = {};
      int? initialSelectedUnitProId;

      if (item.containsKey('sizes') &&
          item['sizes'] is List &&
          (item['sizes'] as List).isNotEmpty) {
        for (var sizeJson in (item['sizes'] as List)) {
          try {
            final parsedSize = ProductSize.fromJson(
              sizeJson as Map<String, dynamic>,
            );
            uniqueSizes.add(parsedSize);
            initialSelectedUnitProId ??= parsedSize.proId;
          } catch (e) {
            debugPrint(
              'ProductService: Error parsing ProductSize from JSON for dummy product ${item['pro_name']}: $e. JSON: $sizeJson',
            );
          }
        }
      } else {
        final double fallbackMrp = (item['mrp'] as num?)?.toDouble() ?? 0.0;
        final double? fallbackSellingPrice =
            (item['selling_price'] as num?)?.toDouble();
        final int fallbackProId = (item['pro_id'] as num?)?.toInt() ?? 0;
        final fallbackSize = ProductSize(
          proId: fallbackProId,
          size: 'Unit',
          price: fallbackMrp,
          sellingPrice: fallbackSellingPrice,
        );
        uniqueSizes.add(fallbackSize);
        initialSelectedUnitProId = fallbackProId;
      }
      List<ProductSize> availableSizes = uniqueSizes.toList();

      final product = Product(
        mainProductId: productMainId,
        title: productName,
        subtitle: technicalName,
        imageUrl: imageUrl,
        category: categoryName,
        availableSizes: availableSizes,
        initialSelectedUnitProId: initialSelectedUnitProId,
      );

      if (!seenProductMainIds.contains(product.mainProductId)) {
        seenProductMainIds.add(product.mainProductId);
        productsToProcess.add(product);
      }
    }
    _allProducts = productsToProcess;
    _validImageUrls.clear();
    for (var product in _allProducts) {
      if (isValidImageUrl(product.imageUrl)) {
        _validImageUrls.add(product.imageUrl);
      }
    }
    debugPrint(
      'ProductService: Successfully loaded ${_allProducts.length} unique dummy products. Found ${_validImageUrls.length} valid image URLs from dummy data.',
    );
  }

  // FIX: Updated to store as Map<String, dynamic>
  static void _loadDummyCategoriesFallback() {
    debugPrint(
      'ProductService: Loading static dummy category data for fallback.',
    );
    _allCategories.clear();
    _allCategories = [
      {'cat_id': '14', 'label': 'INSECTICIDE'},
      {'cat_id': '15', 'label': 'FUNGICIDE'},
      {'cat_id': '16', 'label': 'HERBICIDE'},
      {
        'cat_id': '18',
        'label': 'PLANT GROWTH REGULATOR',
      },
      {
        'cat_id': '19',
        'label': 'ORGANIC BIOSTIMULANT',
      },
      {
        'cat_id': '98',
        'label': 'LIQUID FERTILIZER',
      },
      {
        'cat_id': '20',
        'label': 'MICRONUTRIENTS ',
      }, // Note the space
      {'cat_id': '22', 'label': 'BIO FERTILISER'},
      {
        'cat_id': '99',
        'label': 'SPECIALTY PRODUCT',
      },
    ];
    debugPrint(
      'ProductService: Successfully loaded ${_allCategories.length} dummy categories.',
    );
  }

  static List<Product> getAllProducts() {
    return List.from(_allProducts);
  }

  static List<Product> getProductsByCategoryName(String category) {
    return _allProducts
        .where((product) => product.category == category)
        .toList();
  }

  // MODIFIED: getProductById to find a product by any of its ProductSize proIds
  static Product? getProductById(String id) {
    try {
      final int targetProId = int.parse(id);

      // First try to find exact match by size proId
      for (var product in _allProducts) {
        final matchingSize = product.availableSizes.firstWhereOrNull(
          (size) => size.proId == targetProId,
        );

        if (matchingSize != null) {
          return product.copyWith(selectedUnit: matchingSize);
        }
      }

      // If not found by size, try main product ID
      if (targetProId < 10000) {
        // Assuming main product IDs are < 10000
        final product = _allProducts.firstWhereOrNull(
          (p) => p.mainProductId.contains('_$targetProId'),
        );

        if (product != null) {
          return product.copyWith(selectedUnit: product.availableSizes.first);
        }
      }

      return null;
    } catch (e) {
      debugPrint('Error finding product by ID: $e');
      return null;
    }
  }

  // FIX: Return List<Map<String, dynamic>> instead of List<Map<String, String>>
  static List<Map<String, dynamic>> getAllCategories() {
    // Return a copy to prevent external modification
    return List.from(_allCategories);
  }

  // FIX: Updated to work with Map<String, dynamic>
  static String? getCategoryIdByName(String categoryName) {
    try {
      final category = _allCategories.firstWhere(
        (cat) => cat['label'] == categoryName,
      );
      return category['cat_id']?.toString();
    } catch (e) {
      debugPrint(
        'ProductService: Category ID not found for name: $categoryName. Error: $e',
      );
      return null;
    }
  }

  static List<Product> searchProductsLocally(String query) {
    if (query.isEmpty) {
      return [];
    }
    final lowerCaseQuery = query.toLowerCase();
    return _allProducts.where((product) {
      return product.title.toLowerCase().contains(lowerCaseQuery) ||
          product.subtitle.toLowerCase().contains(lowerCaseQuery) ||
          product.category.toLowerCase().contains(lowerCaseQuery);
    }).toList();
  }

  // FIXED: Helper method to check if a URL is valid and absolute for image loading
  static bool isValidImageUrl(String? url) {
    if (url == null || url.isEmpty) {
      return false;
    }
    
    // Check if it's a valid absolute URL
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.isAbsolute) {
      return false;
    }
    
    // Check if it's not just the base API path
    if (url.contains('erpsmart.in/total/api/') && 
        (url.endsWith('/') || !url.contains('.'))) {
      return false;
    }
    
    // Check if it has a valid image extension or is a complete path
    final lowerUrl = url.toLowerCase();
    return lowerUrl.contains('.jpg') || 
           lowerUrl.contains('.jpeg') || 
           lowerUrl.contains('.png') || 
           lowerUrl.contains('.gif') ||
           lowerUrl.contains('.webp') ||
           (lowerUrl.contains('erpsmart.in/total/') && 
            !lowerUrl.contains('api/') &&
            lowerUrl.contains('/uploads/'));
  }
}
