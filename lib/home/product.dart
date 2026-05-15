import 'package:flutter/material.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:smm_power_solutions/home/theme_mode_provider.dart';
import 'package:smm_power_solutions/payment/payment1.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'package:video_player/video_player.dart';
import 'package:smm_power_solutions/models/product_model.dart';
import 'package:smm_power_solutions/models/cart_model.dart';
import 'package:smm_power_solutions/models/wishlist_model.dart';
import 'package:smm_power_solutions/home/bottom.dart';
import 'package:smm_power_solutions/models/order_model.dart';
import 'package:smm_power_solutions/services/product_service.dart';
import 'package:smm_power_solutions/common/common_app_bar.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';
import 'package:smm_power_solutions/widgets/optimized_image.dart';
import 'package:smm_power_solutions/services/image_cache_service.dart';

class ProductDetailPage extends StatefulWidget {
  final Product? product;
  final OrderedProduct? orderedProduct;

  const ProductDetailPage({
    super.key,
    this.product,
    this.orderedProduct,
  }) : assert(product != null || orderedProduct != null, 'Either product or orderedProduct must be provided'),
        assert(!(product != null && orderedProduct != null), 'Only one of product or orderedProduct should be provided');

  @override
  State<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends State<ProductDetailPage> {
  int activeIndex = 0;
  ProductSize? _currentSelectedUnit;
  late final List<String> _imageAssets;
  VideoPlayerController? _videoController;
  YoutubePlayerController? _youtubeController;
  Future<void>? _initializeVideoPlayerFuture;
  bool _videoLoadError = false;
  int _quantity = 1;

  List<Product> similarProducts = [];
  List<Product> topSellingProducts = [];

  final Color primaryColor = const Color(0xFFF37021);
  final Color themeOrange = const Color(0xff39C048);
  final Color redColor = const Color(0xFFDC2F2F);

  // API response data - Updated to match new response format
  Map<String, dynamic>? _apiProductData;
  bool _isLoading = true;
  String? _errorMessage;

  // New structure for photos
  List<String> _productImages = [];

  @override
  void initState() {
    super.initState();
    
    if (_isOrderedProduct) {
      final int proId = int.tryParse(widget.orderedProduct?.id ?? '0') ?? 0;
      _currentSelectedUnit = ProductSize(
        proId: proId,
        size: widget.orderedProduct?.unit ?? 'Unit',
        price: widget.orderedProduct?.price ?? 0.0,
        sellingPrice: widget.orderedProduct?.price ?? 0.0,
      );
    } else if (widget.product != null) {
      _currentSelectedUnit = widget.product!.selectedUnit;
    }

    // Initialize with empty list, will be populated from API
    _productImages = [];
    _imageAssets = [];

    // Fetch product details from API
    _fetchProductDetails();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSimilarProducts();
      _loadTopSellingProducts();
      
      // Preload images for similar products
      Future.delayed(const Duration(milliseconds: 500), () {
        final List<String> imageUrls = [];
        
        // Add current product images
        imageUrls.add(_getEffectiveImageUrl(
          _isOrderedProduct ? (widget.orderedProduct?.imageUrl ?? '') : (widget.product?.imageUrl ?? '')
        ));
        
        // Add similar products images
        for (final product in similarProducts) {
          imageUrls.add(_getEffectiveImageUrl(product.imageUrl));
        }
        
        // Add top selling products images
        for (final product in topSellingProducts) {
          imageUrls.add(_getEffectiveImageUrl(product.imageUrl));
        }
        
        ImageCacheService().preloadImages(imageUrls);
      });
    });
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _youtubeController?.dispose();
    super.dispose();
  }

  // Helper method to determine if a URL is valid for network image or if it's a local asset
  String _getEffectiveImageUrl(String rawImageUrl) {
    if (rawImageUrl.isEmpty || 
        rawImageUrl == 'https://erpsmart.in/total/' || 
        (Uri.tryParse(rawImageUrl)?.isAbsolute != true && !rawImageUrl.startsWith('assets/'))) {
      return ProductService.getRandomValidImageUrl();
    }
    return rawImageUrl;
  }

  // UPDATED: Simple image widget with caching using OptimizedImage
  Widget _buildNetworkImage(String url, {BoxFit fit = BoxFit.contain}) {
    return OptimizedImage(
      imageUrl: url,
      fit: fit,
    );
  }

  bool get _isOrderedProduct => widget.orderedProduct != null;

  String get _displayTitle => _isOrderedProduct 
      ? (widget.orderedProduct?.title ?? 'Product') 
      : (_apiProductData != null && (_apiProductData!['product_name'] ?? _apiProductData!['title']) != null && (_apiProductData!['product_name'] ?? _apiProductData!['title']).toString().isNotEmpty
          ? (_apiProductData!['product_name'] ?? _apiProductData!['title']) 
          : (widget.product?.title ?? 'Product'));

  String get _displaySubtitle => _isOrderedProduct 
      ? (widget.orderedProduct?.description ?? '') 
      : (_apiProductData != null && (_apiProductData!['description'] ?? _apiProductData!['product_description'] ?? _apiProductData!['subtitle']) != null
          ? _cleanDescription((_apiProductData!['description'] ?? _apiProductData!['product_description'] ?? _apiProductData!['subtitle']).toString())
          : (widget.product?.subtitle ?? ''));

  String _cleanDescription(String desc) {
    if (desc.isEmpty) return desc;
    // Remove "I/flutter (xxxxx): " pattern which seems to be logs leaked into the API response
    return desc.replaceAll(RegExp(r'I/flutter \(\d+\): '), '').trim();
  }

  String get _displayProductCode => _apiProductData != null && _apiProductData!['product_code'] != null
      ? _apiProductData!['product_code'].toString()
      : '';

  String get _displayTechnicalName => _apiProductData != null && _apiProductData!['technical_name'] != null
      ? _apiProductData!['technical_name'].toString()
      : '';

  String get _displayCancellationPolicy => _apiProductData != null && _apiProductData!['cancellation_policy'] != null && _apiProductData!['cancellation_policy'].toString().isNotEmpty
      ? _apiProductData!['cancellation_policy'] 
      : 'Upto 5 days returnable';

  String get _displaySpecifications => _apiProductData != null && _apiProductData!['specifications'] != null && _apiProductData!['specifications'].toString().isNotEmpty
      ? _apiProductData!['specifications'] 
      : '';

  String get _displayApplications => _apiProductData != null && _apiProductData!['applications'] != null && _apiProductData!['applications'].toString().isNotEmpty
      ? _apiProductData!['applications'] 
      : '';

  String get _displayMaintenance => _apiProductData != null && _apiProductData!['maintenance'] != null && _apiProductData!['maintenance'].toString().isNotEmpty
      ? _apiProductData!['maintenance'] 
      : '';

  String get _displayAvailablePack => _apiProductData != null && _apiProductData!['available_pack'] != null && _apiProductData!['available_pack'].toString().isNotEmpty
      ? _apiProductData!['available_pack'] 
      : '';

  String get _displayVideoUrl => _apiProductData != null && _apiProductData!['video'] != null && _apiProductData!['video'].toString().isNotEmpty
      ? _apiProductData!['video'] 
      : '';

  String get _displayProductFeature => _apiProductData != null && _apiProductData!['product_feature'] != null && _apiProductData!['product_feature'].toString().isNotEmpty
      ? _apiProductData!['product_feature'] 
      : 'Premium quality product';

  double? get _displayMrpPerSelectedUnit {
    if (_isOrderedProduct) {
      return widget.orderedProduct!.price;
    } else {
      return _currentSelectedUnit?.price;
    }
  }

  double? get _displaySellingPricePerSelectedUnit {
    if (_isOrderedProduct) {
      return widget.orderedProduct!.price;
    } else {
      return _currentSelectedUnit?.sellingPrice;
    }
  }

  String get _displayUnitSizeDescription {
    if (_isOrderedProduct) {
      return 'Ordered Unit: ${widget.orderedProduct!.unit}';
    } else {
      return 'Unit: ${_currentSelectedUnit?.size ?? 'N/A'}';
    }
  }
  
  String get _displayCategory {
    if (_isOrderedProduct) {
      return widget.orderedProduct?.category ?? '';
    } else {
      return widget.product?.category ?? '';
    }
  }

  Product _currentProductForActions() {
    if (_isOrderedProduct && widget.orderedProduct != null) {
      final int proId = int.tryParse(widget.orderedProduct!.id) ?? 0;
      return Product(
        mainProductId: widget.orderedProduct!.id,
        title: widget.orderedProduct!.title,
        subtitle: widget.orderedProduct!.description,
        imageUrl: widget.orderedProduct!.imageUrl,
        category: widget.orderedProduct!.category,
        availableSizes: [
          ProductSize(
            proId: proId,
            size: widget.orderedProduct!.unit,
            price: widget.orderedProduct!.price,
            sellingPrice: widget.orderedProduct!.price,
          )
        ],
        initialSelectedUnitProId: proId,
      );
    } else if (widget.product != null) {
      return widget.product!.copyWith(selectedUnit: _currentSelectedUnit ?? widget.product!.selectedUnit);
    } else {
      // Fallback dummy product to avoid crash
      return Product(
        mainProductId: '0',
        title: 'Product',
        subtitle: '',
        imageUrl: '',
        category: '',
        availableSizes: [ProductSize(proId: 0, size: 'Unit', price: 0.0)],
      );
    }
  }

  Future<void> _fetchProductDetails() async {
    if (_isOrderedProduct) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    try {
      // Get the mainProductId
      String mainProductId = widget.product?.mainProductId ?? '0';
      String proId = '0';
      
      print('Original mainProductId: $mainProductId');
      
      // First, try to get the selected unit's pro_id directly from the product
      if (widget.product?.selectedUnit != null) {
        proId = widget.product!.selectedUnit.proId.toString();
        print('Using selected unit proId: $proId');
      } else {
        // If no selected unit, try to extract from mainProductId
        if (mainProductId.contains('_')) {
          final parts = mainProductId.split('_');
          print('Split parts: $parts');
          
          for (var part in parts) {
            final parsed = int.tryParse(part);
            if (parsed != null && part.toLowerCase() != 'null') {
              proId = part;
              print('Found numeric proId: $proId from part: $part');
              break;
            }
          }
          
          if (proId == '0' && parts.length > 1 && parts[1].toLowerCase() != 'null') {
            proId = parts[1];
            print('Using second part as proId: $proId');
          }
        }
      }
      
      if (proId == '0') {
        proId = mainProductId;
        print('Using full mainProductId as fallback: $proId');
      }
      
      print('Final proId to send to API: $proId');
      
      final response = await http.post(
        Uri.parse('https://erpsmart.in/total/api/m_api/'),
        body: {
          'cid': '44555666',
          'type': '1018',
          'ln': '145',
          'lt': '145',
          'device_id': '12345',
          'pro_id': proId,
        },
      );

      if (response.statusCode == 200) {
        final jsonResponse = json.decode(response.body);
        print('Product Response for pro_id $proId: $jsonResponse');
        
        if (jsonResponse['status'] == 'success' && jsonResponse['data'] != null) {
          final data = jsonResponse['data'];
          
          // Extract photos from the new response format
          List<String> photos = [];
          if (data['photos'] != null && data['photos'] is List) {
            photos = List<String>.from(data['photos']);
            print('Loaded ${photos.length} photos from API');
          }
          
          setState(() {
            _apiProductData = data;
            _productImages = photos;
            _isLoading = false;
          });
          
          // Preload product images
          final List<String> imageUrls = [];
          if (photos.isNotEmpty) {
            imageUrls.addAll(photos);
          } else {
            imageUrls.add(_getEffectiveImageUrl(widget.product!.imageUrl));
          }
          ImageCacheService().preloadImages(imageUrls);
          
          _initializeVideo();
        } else {
          print('API returned error or no data, using local product data');
          setState(() {
            _apiProductData = {
              'product_id': proId,
              'product_name': widget.product?.title ?? 'Product',
              'description': widget.product?.subtitle ?? '',
              'product_feature': 'Premium quality product',
              'cancellation_policy': 'Upto 5 days returnable',
              'specifications': 'unavailable',
              'applications': 'unavailable',
              'maintenance': 'unavailable',
              'available_pack': _getAvailablePackFromSizes(),
              'video': '',
              'photos': [],
            };
            _productImages = [];
            _isLoading = false;
          });
          
          _initializeVideo();
        }
      } else {
        print('Server error: ${response.statusCode}, using local product data');
        setState(() {
          _apiProductData = {
            'product_id': proId,
            'product_name': widget.product?.title ?? 'Product',
            'description': widget.product?.subtitle ?? '',
            'product_feature': 'Premium quality product',
            'cancellation_policy': 'Upto 5 days returnable',
            'specifications': 'unavailable',
            'applications': 'unavailable',
            'maintenance': 'unavailable',
            'available_pack': _getAvailablePackFromSizes(),
            'video': '',
            'photos': [],
          };
          _productImages = [];
          _isLoading = false;
        });
        
        _initializeVideo();
      }
    } catch (e) {
      print('Error in _fetchProductDetails: $e');
      setState(() {
        _apiProductData = {
          'product_id': widget.product?.selectedUnit.proId.toString() ?? '0',
          'product_name': widget.product?.title ?? 'Product',
          'description': widget.product?.subtitle ?? '',
          'product_feature': 'Premium quality product',
          'cancellation_policy': 'Upto 5 days returnable',
          'specifications': 'unavailable',
          'applications': 'unavailable',
          'maintenance': 'unavailable',
          'available_pack': _getAvailablePackFromSizes(),
          'video': '',
          'photos': [],
        };
        _productImages = [];
        _isLoading = false;
      });
      
      _initializeVideo();
    }
  }

  // Helper method to generate available pack string from product sizes
  String _getAvailablePackFromSizes() {
    if (!_isOrderedProduct && widget.product?.availableSizes != null) {
      final sizes = widget.product!.availableSizes
          .where((size) => size.size.isNotEmpty && size.size != 'Unit')
          .map((size) => size.size)
          .toList();
      
      if (sizes.isNotEmpty) {
        return sizes.join(', ');
      }
    }
    return '50, 100, 250, 500, 1000 ml';
  }

  void _initializeVideo() {
    // Dispose existing controllers
    _videoController?.dispose();
    _youtubeController?.dispose();
    
    String videoUrl = _displayVideoUrl;
    
    if (videoUrl.isNotEmpty) {
      if (videoUrl.contains('youtube.com') || videoUrl.contains('youtu.be') || videoUrl.contains('youtube.com/shorts')) {
        // Handle YouTube video including shorts
        String? videoId;
        if (videoUrl.contains('shorts/')) {
          final uri = Uri.parse(videoUrl);
          final pathSegments = uri.pathSegments;
          if (pathSegments.isNotEmpty && pathSegments.last.isNotEmpty) {
            videoId = pathSegments.last.split('?').first;
          }
        } else {
          videoId = YoutubePlayer.convertUrlToId(videoUrl);
        }
        
        if (videoId != null) {
          _youtubeController = YoutubePlayerController(
            initialVideoId: videoId,
            flags: const YoutubePlayerFlags(
              autoPlay: false,
              mute: false,
            ),
          );
          setState(() {
            _videoLoadError = false;
          });
        } else {
          setState(() {
            _videoLoadError = true;
          });
        }
      } else {
        // Handle direct video file
        _videoController = VideoPlayerController.network(videoUrl);
        _initializeVideoPlayerFuture = _videoController!.initialize().then((_) {
          setState(() {
            _videoLoadError = false;
          });
        }).catchError((error) {
          debugPrint('Network video error, falling back to asset: $error');
          _videoController = VideoPlayerController.asset('assets/Tutorial.mp4');
          _initializeVideoPlayerFuture = _videoController!.initialize().then((_) {
            if (mounted) {
              setState(() => _videoLoadError = false);
              _videoController!.setLooping(true);
              _videoController!.play();
            }
          }).catchError((assetError) {
            debugPrint('Both network and asset video failed: $assetError');
            if (mounted) setState(() => _videoLoadError = true);
          });
        });
      }
    } else {
      // Fallback to local asset video for tutorial as requested
      _videoController = VideoPlayerController.asset('assets/Tutorial.mp4');
      _initializeVideoPlayerFuture = _videoController!.initialize().then((_) {
        if (mounted) {
          setState(() {
            _videoLoadError = false;
          });
          _videoController!.setLooping(true);
          _videoController!.play();
        }
      }).catchError((error) {
        debugPrint('Asset video initialization error: $error');
        if (mounted) {
          setState(() {
            _videoLoadError = true;
          });
        }
      });
    }
  }

  void _loadSimilarProducts() {
    final currentProductCategory = _currentProductForActions().category;
    final productsInSameCategory = ProductService.getProductsByCategoryName(currentProductCategory);

    setState(() {
      similarProducts = productsInSameCategory
          .where((p) => p.mainProductId != _currentProductForActions().mainProductId)
          .take(6)
          .toList();
      if (similarProducts.length < 6) {
        final allProducts = ProductService.getAllProducts();
        final otherProducts = allProducts
            .where((p) => p.mainProductId != _currentProductForActions().mainProductId && !similarProducts.any((sp) => sp.mainProductId == p.mainProductId))
            .take(6 - similarProducts.length)
            .toList();
        similarProducts.addAll(otherProducts);
      }
    });
  }

  void _loadTopSellingProducts() {
    final allProducts = ProductService.getAllProducts();
    setState(() {
      topSellingProducts = allProducts.reversed.take(6).toList();
    });
  }

  Future<void> _addToCart(BuildContext context) async {
    final cart = Provider.of<CartModel>(context, listen: false);

    if (_currentSelectedUnit == null) {
      ScaffoldMessenger.of(context).removeCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Please select a unit for the product.', style: GoogleFonts.poppins()),
          duration: const Duration(milliseconds: 1000),
        ),
      );
      return;
    }

    try {
      await cart.addItem(_currentProductForActions(), quantity: _quantity);
      
      if (mounted) {
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$_displayTitle added to cart!', style: GoogleFonts.poppins(color: Colors.white)),
            backgroundColor: const Color(0xff39C048),
            duration: const Duration(milliseconds: 1000),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).removeCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to add to cart: $e', style: GoogleFonts.poppins()),
            backgroundColor: Colors.red,
            duration: const Duration(milliseconds: 2000),
          ),
        );
      }
    }
  }

  void _incrementQuantity() {
    setState(() {
      _quantity++;
    });
  }

  void _decrementQuantity() {
    if (_quantity > 1) {
      setState(() {
        _quantity--;
      });
    }
  }

  // Helper method to get all display images (API photos + fallback)
  List<String> _getDisplayImages() {
    if (_productImages.isNotEmpty) {
      return _productImages;
    }
    
    // Fallback to single product image
    final String singleImage = _isOrderedProduct 
        ? (widget.orderedProduct?.imageUrl ?? '') 
        : (widget.product?.imageUrl ?? '');
    
    return [singleImage, singleImage, singleImage]; // Duplicate for carousel effect
  }

  // This is the actual product detail content
  Widget _buildProductDetailContent(BuildContext context) {
    final themeMode = Provider.of<ThemeModeProvider>(context).themeMode;
    final isDarkMode = themeMode == ThemeMode.dark;

    final Color backgroundColor = isDarkMode ? const Color(0xff1A1A1A) : const Color(0xFFFFF8F5);
    final Color gradientStartColor = isDarkMode ? const Color(0xff1A1A1A) : const Color(0xffFFFFFF);
    final Color gradientEndColor = isDarkMode ? const Color(0xff1A1A1A) : const Color(0xffFFFFFF);
    final Color textColor = isDarkMode ? Colors.white : const Color(0xff1A1A1A);
    final Color subtitleColor = isDarkMode ? Colors.white70 : const Color(0xDD1A1A1A);
    final Color greyTextColor = isDarkMode ? Colors.grey[400]! : Colors.grey;
    final Color dividerColor = isDarkMode ? Colors.grey[700]! : Colors.white;
    final Color carouselBackgroundColor = isDarkMode ? Colors.grey[800]! : Colors.white70;
    final Color deliveryContainerColor = isDarkMode ? Colors.grey[900]! : Colors.white;
    final Color deliveryBorderColor = isDarkMode ? Colors.grey[700]! : const Color(0xFFDADADA);
    final Color quantityBorderColor = isDarkMode ? Colors.grey[600]! : Colors.grey.shade400;
    final Color orangeColor = const Color(0xff39C048);

    final List<String> displayImages = _getDisplayImages();

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [gradientStartColor, gradientEndColor],
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Image Carousel Section - Updated to use multiple photos with OptimizedImage
         // Image Carousel Section - Fixed to show images at full size
Stack(
  children: [
    Container(
      height: 250,
      width: double.infinity, // Ensure full width
      decoration: BoxDecoration(
        color: carouselBackgroundColor,
        borderRadius: BorderRadius.circular(5),
      ),
      child: CarouselSlider.builder(
        itemCount: displayImages.length,
        itemBuilder: (context, index, realIndex) {
          final imageUrl = displayImages[index];
          return SizedBox(
            width: double.infinity,
            height: 250,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: OptimizedImage(
                imageUrl: _getEffectiveImageUrl(imageUrl),
                fit: BoxFit.cover, // Changed from contain to cover for full container filling
                width: double.infinity,
                height: 250,
              ),
            ),
          );
        },
        options: CarouselOptions(
          height: 250,
          viewportFraction: 1.0, // This ensures each image takes full width
          autoPlay: displayImages.length > 1,
          autoPlayInterval: const Duration(seconds: 3),
          autoPlayAnimationDuration: const Duration(milliseconds: 800),
          autoPlayCurve: Curves.fastOutSlowIn,
          enlargeCenterPage: false, // Disable enlargement to prevent sizing issues
          enableInfiniteScroll: displayImages.length > 1,
          onPageChanged: (index, reason) => setState(() => activeIndex = index),
        ),
      ),
    ),
    // Favorite button
    Positioned(
      top: 8,
      right: 8,
      child: Consumer<WishlistModel>(
        builder: (context, wishlist, child) {
          final Product productForActions = _currentProductForActions();
          final bool isFavorite = wishlist.containsItem(productForActions.selectedUnit.proId);
          return IconButton(
            onPressed: () async {
              final success = await wishlist.toggleItem(productForActions);
            },
            icon: Icon(
              isFavorite ? Icons.favorite : Icons.favorite_border,
              color: isFavorite ? redColor : greyTextColor,
              size: 28,
            ),
            splashRadius: 24,
          );
        },
      ),
    ),
  ],
),          // Dot Indicators
          if (displayImages.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8.0),
              child: Center(
                child: AnimatedSmoothIndicator(
                  activeIndex: activeIndex,
                  count: displayImages.length,
                  effect: ExpandingDotsEffect(
                    activeDotColor: primaryColor,
                    dotHeight: 5,
                    dotWidth: 8,
                  ),
                ),
              ),
            ),
          
          const SizedBox(height: 16),
          
          // Product Details
          Text(_displayTitle, style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.bold, color: textColor)),
          if (_displayProductCode.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Text('Product Code: $_displayProductCode', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w500, color: orangeColor)),
            ),
          if (_displayTechnicalName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2.0),
              child: Text('Technical Name: $_displayTechnicalName', style: GoogleFonts.poppins(fontSize: 13, color: subtitleColor, fontStyle: FontStyle.italic)),
            ),
          Text(_displaySubtitle, style: GoogleFonts.poppins(fontSize: 14, color: subtitleColor)),
          Text(_displayCategory, style: GoogleFonts.poppins(fontSize: 14, color: greyTextColor)),
          const SizedBox(height: 10),
          
          // Size Selection
          if (!_isOrderedProduct && widget.product != null && widget.product!.availableSizes.isNotEmpty && 
              !(widget.product!.availableSizes.length == 1 && (widget.product!.availableSizes.first.size.toLowerCase() == 'unit' || widget.product!.availableSizes.first.size.trim().isEmpty)))
            SizedBox(
              height: 50,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: widget.product!.availableSizes.map((productSize) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: TextButton(
                      onPressed: () {
                        setState(() {
                          _currentSelectedUnit = productSize;
                        });
                      },
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        side: BorderSide(color: _currentSelectedUnit?.proId == productSize.proId ? primaryColor : greyTextColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      ),
                      child: Text(
                        productSize.size,
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: _currentSelectedUnit?.proId == productSize.proId ? primaryColor : greyTextColor,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            )
          else if (_isOrderedProduct)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ordered Unit: ${widget.orderedProduct?.unit ?? 'Unit'}',
                  style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.bold, color: themeOrange),
                ),
                Text(
                  'Quantity: ${widget.orderedProduct?.quantity ?? 1}',
                  style: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.bold, color: themeOrange),
                ),
              ],
            ),

          // Quantity Selector
          if (!_isOrderedProduct)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              child: Row(
                children: [
                  Text("Quantity: ", style: GoogleFonts.poppins(fontSize: 16, color: textColor)),
                  const SizedBox(width: 10),
                  InkWell(
                    onTap: _decrementQuantity,
                    child: Container(
                      decoration: BoxDecoration(
                        color: orangeColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: const Icon(Icons.remove, size: 16, color: Colors.white),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        border: Border.all(color: quantityBorderColor),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text('$_quantity',
                          style: GoogleFonts.poppins(fontSize: 16, color: textColor)),
                    ),
                  ),
                  InkWell(
                    onTap: _incrementQuantity,
                    child: Container(
                      decoration: BoxDecoration(
                        color: orangeColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      padding: const EdgeInsets.all(4),
                      child: const Icon(Icons.add, size: 16, color: Colors.white),
                    ),
                  ),
                ],
              ),
            ),

          // Price Display
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'M.R.P.: ₹ ${_displayMrpPerSelectedUnit?.toStringAsFixed(2) ?? 'N/A'}',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  color: greyTextColor,
                  decoration: (_displaySellingPricePerSelectedUnit != null && _displaySellingPricePerSelectedUnit != _displayMrpPerSelectedUnit)
                      ? TextDecoration.lineThrough
                      : TextDecoration.none,
                ),
              ),
              if (_displaySellingPricePerSelectedUnit != null && _displaySellingPricePerSelectedUnit != _displayMrpPerSelectedUnit)
                Padding(
                  padding: const EdgeInsets.only(left: 8.0),
                  child: Text(
                    'Our Price: ₹ ${_displaySellingPricePerSelectedUnit?.toStringAsFixed(2) ?? 'N/A'}',
                    style: GoogleFonts.poppins(fontSize: 18, color: themeOrange, fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
          Text(_displayUnitSizeDescription, style: GoogleFonts.poppins(fontSize: 14, color: subtitleColor)),
          const SizedBox(height: 8),
          Text(
            _isOrderedProduct
                ? 'Total for ordered quantity: ₹ ${((_displayMrpPerSelectedUnit ?? 0.0) * (widget.orderedProduct?.quantity ?? 1)).toStringAsFixed(2)}'
                : 'Price for ${_currentSelectedUnit?.size ?? 'N/A'}: ₹ ${((_displaySellingPricePerSelectedUnit ?? _displayMrpPerSelectedUnit ?? 0.0) * _quantity).toStringAsFixed(2)}',
            style: GoogleFonts.poppins(color: subtitleColor),
          ),
          const SizedBox(height: 10),
          
          // Action Buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _addToCart(context),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: primaryColor,
                      side: BorderSide(color: const Color(0xff1E3A5F)),
                      textStyle: GoogleFonts.poppins(color: primaryColor)
                  ),
                  child: Text('Put in Cart', style: GoogleFonts.poppins(color: const Color(0xff1E3A5F))),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    if (_currentSelectedUnit == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Please select a unit for the product.', style: GoogleFonts.poppins())),
                      );
                      return;
                    }
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => delivery(product: _currentProductForActions()),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff1E3A5F)),
                  child: Text('Buy Now', style: GoogleFonts.poppins(color: Colors.white)),
                ),
              ),
            ],
          ),
          
          const SizedBox(height: 10),
          Divider(color: dividerColor, thickness: 3),
          const SizedBox(height: 20),
          
          // Product Information Sections
          _buildHeaderSection('Cancellation Policy', isDarkMode),
          const SizedBox(height: 8),
          _buildDottedText(_displayCancellationPolicy, isDarkMode),
          const SizedBox(height: 20),
          Divider(color: dividerColor, thickness: 3),
          const SizedBox(height: 20),
          
          _buildHeaderSection('About Product', isDarkMode),
          const SizedBox(height: 8),
          Text(
            _displaySubtitle,
            style: GoogleFonts.poppins(fontSize: 14, color: subtitleColor),
          ),
          if (_displayProductFeature.isNotEmpty && _displayProductFeature != 'Premium quality product')
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Text(
                _displayProductFeature,
                style: GoogleFonts.poppins(fontSize: 14, color: subtitleColor),
              ),
            ),
          const SizedBox(height: 12),
          
          if (_displaySpecifications.isNotEmpty && _displaySpecifications != 'unavailable') ...[
            _buildHeaderSection('Specifications', isDarkMode),
            const SizedBox(height: 8),
            _buildDottedText(_displaySpecifications, isDarkMode),
            const SizedBox(height: 12),
          ],
          
          if (_displayApplications.isNotEmpty && _displayApplications != 'unavailable') ...[
            _buildHeaderSection('Applications', isDarkMode),
            const SizedBox(height: 8),
            _buildDottedText(_displayApplications, isDarkMode),
            const SizedBox(height: 12),
          ],
          
          if (_displayMaintenance.isNotEmpty && _displayMaintenance != 'unavailable') ...[
            _buildHeaderSection('Maintenance', isDarkMode),
            const SizedBox(height: 8),
            _buildDottedText(_displayMaintenance, isDarkMode),
            const SizedBox(height: 12),
          ],
          
          if (_displayAvailablePack.isNotEmpty && _displayAvailablePack != 'unavailable') ...[
            _buildHeaderSection('Available Pack', isDarkMode),
            const SizedBox(height: 8),
            _buildDottedText(_displayAvailablePack, isDarkMode),
            const SizedBox(height: 15),
          ],
          
          Divider(color: dividerColor, thickness: 3),
          const SizedBox(height: 20),
          
          // Video Section
          _buildHeaderSection('Tutorial Video', isDarkMode),
          const SizedBox(height: 8),
          _buildVideoPlayer(isDarkMode),
          
          const SizedBox(height: 20),
          Divider(color: dividerColor, thickness: 3),
          const SizedBox(height: 20),
          
          // Similar Products Section
          _buildHeaderSection("Browse Similar Products", isDarkMode),
          SizedBox(
            height: 160,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: similarProducts.length,
              padding: const EdgeInsets.only(left: 0, right: 12),
              itemBuilder: (context, index) {
                final product = similarProducts[index];
                return Padding(
                  padding: EdgeInsets.only(
                    left: index == 0 ? 1.0 : 0,
                    right: 1.0,
                  ),
                  child: GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChangeNotifierProvider<Product>.value(
                            value: product,
                            child: ProductDetailPage(product: product),
                          ),
                        ),
                      );
                    },
                    child: ChangeNotifierProvider<Product>.value(
                      value: product,
                      child: _buildProductTile(context, product, isDarkMode, index),
                    ),
                  ),
                );
              },
            ),
          ),
          
          const SizedBox(height: 20),
          Divider(color: dividerColor, thickness: 3),
          const SizedBox(height: 20),
          
          // Top Selling Products Section
          _buildHeaderSection("Top Selling Products", isDarkMode),
          SizedBox(
            height: 160,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: topSellingProducts.length,
              padding: const EdgeInsets.only(left: 0, right: 12),
              itemBuilder: (context, index) {
                final product = topSellingProducts[index];
                return Padding(
                  padding: EdgeInsets.only(
                    left: index == 0 ? 1.0 : 0,
                    right: 1.0,
                  ),
                  child: GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChangeNotifierProvider<Product>.value(
                            value: product,
                            child: ProductDetailPage(product: product),
                          ),
                        ),
                      );
                    },
                    child: ChangeNotifierProvider<Product>.value(
                      value: product,
                      child: _buildProductTile(context, product, isDarkMode, index),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = Provider.of<ThemeModeProvider>(context).themeMode;
    final isDarkMode = themeMode == ThemeMode.dark;

    if (_isLoading) {
      return Bot(
        initialIndex: 0,
        body: Scaffold(
          backgroundColor: isDarkMode ? const Color(0xff1A1A1A) : const Color(0xFFFFF8F5),
          appBar: CustomAppBar(
            title: 'Loading...',
            showBackButton: true,
            showMenuButton: false,
            showWhatsAppIcon: false,
            isMyOrderActive: false,
            isWishlistActive: false,
            isNotiActive: false,
            isDetailPage: true,
          ),
          body: Center(
            child: CircularProgressIndicator(color: themeOrange),
          ),
        ),
      );
    }

    if (_errorMessage != null && !_isOrderedProduct) {
      return Bot(
        initialIndex: 0,
        body: Scaffold(
          backgroundColor: isDarkMode ? const Color(0xff1A1A1A) : const Color(0xFFFFF8F5),
          appBar: CustomAppBar(
            title: 'Error',
            showBackButton: true,
            showMenuButton: false,
            showWhatsAppIcon: false,
            isMyOrderActive: false,
            isWishlistActive: false,
            isNotiActive: false,
            isDetailPage: true,
          ),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, color: redColor, size: 60),
                const SizedBox(height: 16),
                Text(
                  'Failed to load product details',
                  style: GoogleFonts.poppins(fontSize: 18, color: isDarkMode ? Colors.white : const Color(0xff1A1A1A)),
                ),
                const SizedBox(height: 8),
                Text(
                  _errorMessage!,
                  style: GoogleFonts.poppins(fontSize: 14, color: isDarkMode ? Colors.white70 : const Color(0xDD1A1A1A)),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _fetchProductDetails,
                  style: ElevatedButton.styleFrom(backgroundColor: primaryColor),
                  child: Text('Retry', style: GoogleFonts.poppins(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Bot(
      initialIndex: 0,
      body: Scaffold(
        backgroundColor: isDarkMode ? const Color(0xff1A1A1A) : const Color(0xFFFFF8F5),
        appBar: CustomAppBar(
          title: _displayTitle,
          showBackButton: true,
          showMenuButton: false,
          showWhatsAppIcon: false,
          isMyOrderActive: false,
          isWishlistActive: false,
          isNotiActive: false,
          isDetailPage: true,
        ),
        body: _buildProductDetailContent(context),
      ),
    );
  }

  Widget _buildVideoPlayer(bool isDarkMode) {
    if (_youtubeController != null) {
      return YoutubePlayerBuilder(
        player: YoutubePlayer(
          controller: _youtubeController!,
          showVideoProgressIndicator: true,
          progressIndicatorColor: themeOrange,
          onReady: () {
            // Controller is ready
          },
        ),
        builder: (context, player) {
          return Column(
            children: [
              player,
              const SizedBox(height: 8),
            ],
          );
        },
      );
    }

    return FutureBuilder(
      future: _initializeVideoPlayerFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          if (_videoLoadError || _videoController == null) {
            return Container(
              height: 200,
              color: isDarkMode ? Colors.red.shade900 : Colors.red.shade100,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.error, color: isDarkMode ? Colors.red.shade300 : Colors.red, size: 40),
                    const SizedBox(height: 10),
                    Text(
                      'Could not load video. Check URL or file format.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(color: isDarkMode ? Colors.red.shade300 : Colors.red, fontSize: 14),
                    ),
                  ],
                ),
              ),
            );
          } else {
            return AspectRatio(
              aspectRatio: _videoController!.value.aspectRatio,
              child: VideoPlayer(_videoController!),
            );
          }
        } else {
          return Container(
            height: 200,
            color: isDarkMode ? Colors.grey[800] : Colors.grey.shade300,
            child: Center(child: CircularProgressIndicator(color: themeOrange)),
          );
        }
      },
    );
  }

  Widget _buildHeaderSection(String title, bool isDarkMode) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Text(
      title,
      style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 16, color: isDarkMode ? Colors.white : const Color(0xff1A1A1A)),
    ),
  );

  Widget _buildDottedText(String text, bool isDarkMode) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4.0, left: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6.0),
            child: Icon(Icons.circle, size: 6, color: isDarkMode ? Colors.white : const Color(0xff1A1A1A)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: GoogleFonts.poppins(fontSize: 14, color: isDarkMode ? Colors.white70 : const Color(0xDD1A1A1A))),
          ),
        ],
      ),
    );
  }

  Widget _buildProductTile(BuildContext context, Product product, bool isDarkMode, int index) {
    final themeOrange = const Color(0xff39C048);
    final redColor = const Color(0xFFDC2F2F);
    final Color cardBackgroundColor = isDarkMode ? Colors.grey[900]! : Colors.white;
    final Color borderColor = isDarkMode ? Colors.grey[700]! : Colors.grey.shade300;
    final Color textColor = isDarkMode ? Colors.white : const Color(0xff1A1A1A);
    final Color greyTextColor = isDarkMode ? Colors.grey[400]! : Colors.grey;

    return Consumer<Product>(
      builder: (context, product, child) {
        final List<ProductSize> effectiveAvailableSizes = product.availableSizes.isNotEmpty
            ? product.availableSizes
            : [ProductSize(proId: 0, size: 'Unit', price: 0.0, sellingPrice: 0.0)];

        ProductSize currentSelectedUnit = effectiveAvailableSizes.firstWhere(
              (sizeOption) => sizeOption.proId == product.selectedUnit.proId,
          orElse: () => effectiveAvailableSizes.first,
        );

        final double currentMrp = currentSelectedUnit.price;
        final double? currentSellingPrice = currentSelectedUnit.sellingPrice;

        return Container(
          width: 140,
          margin: EdgeInsets.only(
            left: index == 0 ? 0 : 8,
            right: 8,
          ),
          decoration: BoxDecoration(
            color: cardBackgroundColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Image Section - UPDATED with OptimizedImage
              SizedBox(
                height: 90,
                width: double.infinity,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(6.0),
                    child: OptimizedImage(
                      imageUrl: _getEffectiveImageUrl(product.imageUrl),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(6.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      product.title,
                      style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 12, color: textColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      product.subtitle,
                      style: GoogleFonts.poppins(fontSize: 10, color: textColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '₹ ${currentMrp.toStringAsFixed(2) ?? 'N/A'}',
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            color: greyTextColor,
                            decoration: (currentSellingPrice != null && currentSellingPrice != currentMrp)
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                          ),
                        ),
                        if (currentSellingPrice != null && currentSellingPrice != currentMrp)
                          Padding(
                            padding: const EdgeInsets.only(left: 4.0),
                            child: Text(
                              '₹ ${currentSellingPrice.toStringAsFixed(2)}',
                              style: GoogleFonts.poppins(fontSize: 12, color: Colors.green, fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showSizeSelectionBottomSheet(BuildContext context, Product product, bool isDarkMode) {
    final Color backgroundColor = isDarkMode ? Colors.grey[900]! : Colors.white;
    final Color textColor = isDarkMode ? Colors.white : const Color(0xff1A1A1A);
    final Color selectedColor = isDarkMode ? themeOrange.withOpacity(0.3) : themeOrange.withOpacity(0.2);

    showModalBottomSheet(
      context: context,
      backgroundColor: backgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (BuildContext context) {
        return Container(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDarkMode ? Colors.grey[600]! : Colors.grey[400]!,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Select Size',
                style: GoogleFonts.poppins(fontSize: 18, fontWeight: FontWeight.bold, color: textColor),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: product.availableSizes.map((sizeOption) {
                  final bool isSelected = product.selectedUnit.proId == sizeOption.proId;
                  return GestureDetector(
                    onTap: () {
                      product.selectedUnit = sizeOption;
                      Navigator.pop(context);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: isSelected ? selectedColor : Colors.transparent,
                        border: Border.all(
                          color: isSelected ? themeOrange : (isDarkMode ? Colors.grey[600]! : Colors.grey[400]!),
                          width: isSelected ? 2 : 1,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        sizeOption.size,
                        style: GoogleFonts.poppins(
                          color: isSelected ? themeOrange : textColor,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}


