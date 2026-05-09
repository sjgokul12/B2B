import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shimmer/shimmer.dart';

class OptimizedImage extends StatelessWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool useCache;
  // Optional: display these letters inside the placeholder when imageUrl is empty
  final String? placeholderText;

  const OptimizedImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.useCache = true,
    this.placeholderText,
  });

  @override
  Widget build(BuildContext context) {
    // For asset images
    if (imageUrl.startsWith('assets/')) {
      return Image.asset(
        imageUrl,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (context, error, stackTrace) => _buildErrorWidget(),
      );
    }

    // If it's a valid network image URL
    if (imageUrl.startsWith('http')) {
      return CachedNetworkImage(
        imageUrl: imageUrl,
        width: width,
        height: height,
        fit: fit,
        placeholder: (context, url) => _buildShimmerWidget(),
        errorWidget: (context, url, error) => _buildErrorWidget(),
        memCacheWidth: width != null ? (width!.isFinite ? (width! * 2).toInt() : 400) : null,
        memCacheHeight: height != null ? (height!.isFinite ? (height! * 2).toInt() : 400) : null,
        fadeInDuration: Duration.zero,
      );
    }

    // Fallback for empty or invalid URLs
    return _buildErrorWidget();
  }

  Widget _buildShimmerWidget() {
    return Shimmer.fromColors(
      baseColor: Colors.grey[300]!,
      highlightColor: Colors.grey[100]!,
      child: Container(
        width: width,
        height: height,
        color: Colors.white,
      ),
    );
  }

  Widget _buildErrorWidget() {
    // If a placeholder text (e.g. product name) is given, show initials
    if (placeholderText != null && placeholderText!.isNotEmpty) {
      final initials = placeholderText!
          .trim()
          .split(' ')
          .take(2)
          .map((w) => w.isNotEmpty ? w[0].toUpperCase() : '')
          .join();
      // Generate a consistent color from the text
      final int hash = placeholderText.hashCode.abs();
      final List<Color> palette = [
        const Color(0xFF4CAF50),
        const Color(0xFF2196F3),
        const Color(0xFFFF9800),
        const Color(0xFF9C27B0),
        const Color(0xFFE91E63),
        const Color(0xFF00BCD4),
        const Color(0xFF795548),
        const Color(0xFF607D8B),
      ];
      final Color bgColor = palette[hash % palette.length];

      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: bgColor.withOpacity(0.15),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Center(
          child: Text(
            initials,
            style: TextStyle(
              color: bgColor,
              fontWeight: FontWeight.bold,
              fontSize: (width != null ? width! * 0.3 : 18.0).clamp(12.0, 36.0).toDouble(),
            ),
          ),
        ),
      );
    }

    // Generic broken-image placeholder
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey[100],
        borderRadius: BorderRadius.circular(4),
      ),
      child: Center(
        child: Icon(
          Icons.image_outlined,
          color: Colors.grey[400],
          size: width != null ? (width! * 0.4).clamp(16, 48) : 24,
        ),
      ),
    );
  }
}
