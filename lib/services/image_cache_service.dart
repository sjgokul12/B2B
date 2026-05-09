import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:cached_network_image/cached_network_image.dart';

class ImageCacheService {
  static final ImageCacheService _instance = ImageCacheService._internal();
  factory ImageCacheService() => _instance;
  ImageCacheService._internal();

  /// Preload images for a list of URLs
  Future<void> preloadImages(List<String> urls) async {
    for (final url in urls) {
      if (url.startsWith('http')) {
        try {
          // Pre-fetch the image and store it in the default cache manager
          // This is what CachedNetworkImage uses by default
          await DefaultCacheManager().getSingleFile(url);
        } catch (e) {
          debugPrint('Error preloading $url: $e');
        }
      }
    }
  }

  /// Get a CachedNetworkImageProvider for a given URL
  ImageProvider getCachedProvider(String url) {
    return CachedNetworkImageProvider(url);
  }

  /// Clear caches
  void clearCache() {
    DefaultCacheManager().emptyCache();
  }
}

