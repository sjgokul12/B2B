import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:smm_power_solutions/login/kyc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smm_power_solutions/services/product_service.dart';
import 'dart:async';
import 'package:smm_power_solutions/login/login.dart';
import 'package:provider/provider.dart';
import '../home/theme_mode_provider.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:responsive_sizer/responsive_sizer.dart';

import 'package:geolocator/geolocator.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'dart:io';
import 'package:permission_handler/permission_handler.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:smm_power_solutions/home/bottom.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.6, curve: Curves.easeIn)),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.6, curve: Curves.easeOut)),
    );

    _controller.forward();
    _initializeApp();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _initializeApp() async {
    // First, request location permission in background (regardless of login status)
    _handleLocationPermission();
    
    // Then proceed with login check and navigation
    await _checkLoginStatusAndNavigate();
  }

  Future<void> _handleLocationPermission() async {
    bool permissionGranted = await _forceAskLocationPermission();
    
    if (permissionGranted) {
      await _storeLocationAndDeviceId();
    } else {
      debugPrint("⚠️ Location permission denied by user");
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble('latitude', 3.0);
      await prefs.setDouble('longitude', 3.0);
    }
  }

  Future<bool> _forceAskLocationPermission() async {
    var status = await Permission.locationWhenInUse.status;

    if (status.isGranted) {
      debugPrint("✅ Location already granted");
      return true;
    }

    debugPrint("📢 Requesting location permission from user...");
    status = await Permission.locationWhenInUse.request();

    if (status.isGranted) {
      debugPrint("✅ Location granted via popup");
      return true;
    }

    if (status.isPermanentlyDenied) {
      debugPrint("🚫 Permanently denied — opening settings");
      await openAppSettings();
    }

    return false;
  }

  Future<void> _generateAndStoreFCMToken() async {
    try {
      FirebaseMessaging messaging = FirebaseMessaging.instance;

      // Request permission (Android 13+ safety)
      await messaging.requestPermission();

      String? token = await messaging.getToken();

      if (token != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fcm_token', token);

        debugPrint("🔥 FCM Token saved: $token");
        
        // Send token to server after saving
        await _sendNotificationTokenToServer();
      }
    } catch (e) {
      debugPrint("FCM Token error: $e");
    }
  }

  // ================= NEW: Send Notification Token to Server =================
  Future<void> _sendNotificationTokenToServer() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Get all required data from SharedPreferences
      String? fcmToken = prefs.getString('fcm_token');
      double? latitude = prefs.getDouble('latitude');
      double? longitude = prefs.getDouble('longitude');
      String? deviceId = prefs.getString('device_id');
      int? customerId = prefs.getInt('cus_id'); // Make sure this is stored during login
      
      // If customerId is not stored as int, try getting as string and parse
      if (customerId == null) {
        String? cusIdString = prefs.getString('cus_id');
        if (cusIdString != null) {
          customerId = int.tryParse(cusIdString);
        }
      }

      // Validate required data
      if (fcmToken == null || fcmToken.isEmpty) {
        debugPrint('FCM Token not available yet');
        return;
      }

      if (customerId == null) {
        debugPrint('Customer ID not available - user might not be logged in');
        return;
      }

      // Prepare the API URL
      final String apiUrl = 'https://erpsmart.in/total/api/m_api/';
      
      // Prepare parameters
      final Map<String, String> params = {
        'cid': '44555666',
        'type': '1030',
        'ln': latitude?.toString() ?? '3', // Default to '0' if not available
        'lt': longitude?.toString() ?? '3', // Default to '0' if not available
        'device_id': deviceId ?? '12345', // Fallback to provided example
        'cus_id': customerId.toString(),
        'fcm_token': fcmToken,
      };

      debugPrint('Sending notification token to server with params: $params');

      // Make the API call
      final response = await http.post(
        Uri.parse(apiUrl),
        body: params,
      ).timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          debugPrint('Notification API timeout');
          return http.Response('Timeout', 408);
        },
      );

      if (response.statusCode == 200) {
        try {
          final responseData = json.decode(response.body);
          debugPrint('Notification API response: $responseData');
          
          // Check if response indicates success (adjust based on your API response structure)
          if (responseData['status'] == 'success' || responseData['success'] == true) {
            debugPrint('✅ FCM token successfully registered on server');
            
            // Optionally store that token was synced
            await prefs.setBool('fcm_token_synced', true);
          } else {
            debugPrint('⚠️ Server returned non-success status: $responseData');
          }
        } catch (e) {
          debugPrint('Error parsing notification API response: $e');
          debugPrint('Raw response: ${response.body}');
        }
      } else {
        debugPrint('❌ Failed to send FCM token. Status: ${response.statusCode}');
        debugPrint('Response body: ${response.body}');
      }
    } catch (e) {
      debugPrint('Error sending notification token to server: $e');
    }
  }

  Future<void> _checkLoginStatusAndNavigate() async {
    await Future.delayed(const Duration(seconds: 3)); // Slightly longer to show animation

    if (!mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final isLoggedIn = prefs.getBool('isLoggedIn') ?? false;
    final kycCompleted = prefs.getBool('kyc_completed') ?? false;

    // Generate FCM token (only if logged in) - Run in background
    if (isLoggedIn) {
      _generateAndStoreFCMToken(); 
    }

    // Preload all data (Categories, Products, Ads, Deals) - Run in background
    debugPrint('SplashScreen: Starting background data preloading...');
    ProductService.preloadAll().catchError((e) {
      debugPrint('Background preloading error: $e');
    });

    if (!mounted) return;

    // Navigate based on login status AND KYC completion
    if (isLoggedIn) {
      if (kycCompleted) {
        // User is logged in and KYC is already done, go directly to Home
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const Bot()),
        );
      } else {
        // Logged in but KYC not completed, go to KYC screen
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => kyc()),
        );
      }
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginApp()),
      );
    }
  }

// Add this helper method
// Future<void> _clearKycCompletionFlag() async {
//   final prefs = await SharedPreferences.getInstance();
//   await prefs.remove('kyc_completed');
// }

  // ================= LOCATION + DEVICE ID =================
  Future<void> _storeLocationAndDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    
    // -------- LOCATION --------
    try {
      // First, try to get last known position (very fast)
      Position? lastPosition = await Geolocator.getLastKnownPosition();
      if (lastPosition != null) {
        await prefs.setDouble('latitude', lastPosition.latitude);
        await prefs.setDouble('longitude', lastPosition.longitude);
        debugPrint("📍 Last known location used: ${lastPosition.latitude}, ${lastPosition.longitude}");
      }

      // Then attempt to get fresh current position with a timeout
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.medium, // Changed to medium for faster results
        timeLimit: const Duration(seconds: 15),    // Increased to 15s
      );

      await prefs.setDouble('latitude', position.latitude);
      await prefs.setDouble('longitude', position.longitude);

      debugPrint("📍 Fresh location fetched successfully: ${position.latitude}, ${position.longitude}");
    } catch (e) {
      debugPrint("Location error: $e");
      // If we don't even have a last known position and current fetch failed, set defaults
      if (prefs.getDouble('latitude') == null) {
        await prefs.setDouble('latitude', 3.0);
        await prefs.setDouble('longitude', 3.0);
        debugPrint("📍 Using default location coordinates (3.0, 3.0)");
      }
    }

    // -------- DEVICE ID --------
    try {
      final deviceInfo = DeviceInfoPlugin();
      String deviceId = '';

      if (Platform.isAndroid) {
        final androidInfo = await deviceInfo.androidInfo;
        deviceId = androidInfo.id ?? androidInfo.device;
      } else if (Platform.isIOS) {
        final iosInfo = await deviceInfo.iosInfo;
        deviceId = iosInfo.identifierForVendor ?? '';
      }

      await prefs.setString('device_id', deviceId);
      debugPrint("📱 Device ID fetched: $deviceId");
    } catch (e) {
      debugPrint('Device ID error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final isTablet = screenSize.shortestSide >= 600;
    final themeMode = Provider.of<ThemeModeProvider>(context).themeMode;
    final isDarkMode = themeMode == ThemeMode.dark;

    final Color gradientStartColor =
        isDarkMode ? const Color(0xff0F0F0F) : const Color(0xffF8F9FA);
    final Color gradientEndColor =
        isDarkMode ? const Color(0xff1A1A1A) : const Color(0xffFFFFFF);

    return Scaffold(
      backgroundColor: gradientStartColor,
      body: Stack(
        children: [
          // Background Gradient
          Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [gradientStartColor, gradientEndColor],
              ),
            ),
          ),
          
          // Logo with Animation
          Center(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: ScaleTransition(
                scale: _scaleAnimation,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 65.w,
                      height: 30.h,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 20,
                            spreadRadius: 5,
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Image.asset(
                          "assets/splash.jpeg",
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                    // Optional: Add a subtle loading indicator or text
                    SizedBox(
                      width: 40.w,
                      child: LinearProgressIndicator(
                        backgroundColor: Colors.grey.withOpacity(0.1),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          const Color(0xff39C048).withOpacity(0.5),
                        ),
                        minHeight: 2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          
          // Version info at bottom
          Positioned(
            bottom: 40,
            left: 0,
            right: 0,
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: Column(
                children: [
                  Text(
                    "Powered by SMM Power Solutions",
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey.withOpacity(0.8),
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
