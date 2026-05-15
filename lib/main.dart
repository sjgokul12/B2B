import 'package:flutter/material.dart';
import 'package:smm_power_solutions/login/splashscreen.dart';
import 'package:smm_power_solutions/menu/transaction.dart';
import 'package:smm_power_solutions/models/address_model.dart';
import 'package:provider/provider.dart';
import 'package:smm_power_solutions/models/cart_model.dart';
import 'package:smm_power_solutions/models/wishlist_model.dart';
import 'package:smm_power_solutions/models/order_model.dart';
import 'package:smm_power_solutions/models/kyc_image_provider.dart';
import 'package:smm_power_solutions/services/product_service.dart';
import 'package:smm_power_solutions/models/kyc_business_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smm_power_solutions/home/bottom.dart';
import 'package:smm_power_solutions/login/login.dart';
import 'package:smm_power_solutions/login/kyc.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:geolocator/geolocator.dart';

import 'package:smm_power_solutions/home/notification_manager.dart';
import 'package:smm_power_solutions/home/noti.dart'; // Import noti.dart directly (no prefix needed)
import 'package:firebase_core/firebase_core.dart';
// Import common_app_bar.dart directly (no prefix needed)
import 'home/theme_mode_provider.dart';
import 'package:responsive_sizer/responsive_sizer.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print("📱 Background message received: ${message.notification?.title}");
}

// ADD THIS - Initialize local notifications
final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin = 
    FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  // Get login status and KYC completion
  final prefs = await SharedPreferences.getInstance();
  
  // Fast-load data from cache before showing UI
  await ProductService.initializeStatic();
  
  final bool isLoggedIn = prefs.getBool('isLoggedIn') ?? false;
  final bool kycCompleted = prefs.getBool('kyc_completed') ?? false;

  // Background data preloading
  if (isLoggedIn) {
    ProductService.preloadAll().catchError((e) {
      debugPrint('Main Startup: Preloading error: $e');
    });
  }

  // ADD THIS - Setup local notifications for foreground
  await setupForegroundNotifications();

  FirebaseMessaging.onBackgroundMessage(
      firebaseMessagingBackgroundHandler);

  // ADD THIS - Listen to foreground messages
  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    print("📱 Foreground message received: ${message.notification?.title}");
    showForegroundNotification(message);
  });

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (context) => ProductService()),
        ChangeNotifierProvider(create: (context) => CartModel()),
        ChangeNotifierProvider(create: (context) => WishlistModel()),
        ChangeNotifierProvider(create: (context) => OrderModel()),
        ChangeNotifierProvider(create: (context) => KycImageProvider()),
        ChangeNotifierProvider(create: (context) => AddressModel()),

        ChangeNotifierProvider(create: (context) => KycBusinessDataProvider()),
        ChangeNotifierProvider(create: (context) => ThemeModeProvider()),
        ChangeNotifierProvider(create: (context) => NotificationManager()),
        ChangeNotifierProvider(create: (_) => TransactionProvider()),
        // Use the provider directly (no prefix needed)
        ChangeNotifierProvider(
          create: (context) =>
              NotificationProvider()..loadNotificationState(),
        ),
      ],
      child: MyApp(isLoggedIn: isLoggedIn, kycCompleted: kycCompleted),
    ),
  );
}

// ADD THIS FUNCTION - Setup notification channel
Future<void> setupForegroundNotifications() async {
  // Android settings
  const AndroidInitializationSettings androidSettings = 
      AndroidInitializationSettings('@mipmap/ic_launcher');
  
  const DarwinInitializationSettings iosSettings = 
      DarwinInitializationSettings();
  
  // ✅ CORRECT - Using named parameters
  const InitializationSettings initSettings = InitializationSettings(
    android: androidSettings,
    iOS: iosSettings,
  );

  // ✅ CORRECT - initialize uses named parameter 'settings'
  await flutterLocalNotificationsPlugin.initialize(
    settings: initSettings,
  );

  // Create notification channel for Android
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'foreground_channel', // id
    'Foreground Notifications', // name
    description: 'Shows notifications when app is open',
    importance: Importance.high,
    playSound: true,
  );

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);
}

// FIX THIS FUNCTION - Show notification when app is in foreground
Future<void> showForegroundNotification(RemoteMessage message) async {
  // Get notification details
  String title = message.notification?.title ?? 'New Notification';
  String body = message.notification?.body ?? '';
  
  // If no notification object, try to get from data payload
  if (title == 'New Notification' && message.data.containsKey('title')) {
    title = message.data['title'] ?? 'New Notification';
    body = message.data['body'] ?? '';
  }

  // Create a unique ID
  int id = DateTime.now().millisecond;

  // ✅ CORRECT SYNTAX - Using named parameters
  await flutterLocalNotificationsPlugin.show(
    id: id,  // Named parameter
    title: title,
    body: body,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        'foreground_channel',
        'Foreground Notifications',
        importance: Importance.high,
        priority: Priority.high,
        ticker: 'ticker',
        playSound: true,
        enableVibration: true,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    ),
    payload: message.data.toString(),
  );
  
  print("✅ Foreground notification shown: $title");
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;
  final bool kycCompleted;

  const MyApp({
    super.key,
    required this.isLoggedIn,
    required this.kycCompleted,
  });

  @override
  Widget build(BuildContext context) {
    final themeMode =
        Provider.of<ThemeModeProvider>(context).themeMode;

    // Determine initial screen
    Widget initialHome;
    if (isLoggedIn) {
      if (kycCompleted) {
        initialHome = const Bot();
      } else {
        initialHome = kyc();
      }
    } else {
      initialHome = const SplashScreen(); // Show splash once if not logged in, or can go to LoginApp
    }

    return ResponsiveSizer(
      builder: (context, orientation, screenType) {
        return ScreenUtilInit(
          designSize: const Size(360, 690),
          minTextAdapt: true,
          splitScreenMode: true,
          builder: (_, child) {
            return MaterialApp(
              title: 'SMM Power Solutions App',
              debugShowCheckedModeBanner: false,

              // ✅ LIGHT THEME (SAFE)
              theme: ThemeData(
                brightness: Brightness.light,
                primaryColor: const Color(0xff39C048),
                colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff39C048)),
                visualDensity: VisualDensity.adaptivePlatformDensity,
                scaffoldBackgroundColor: const Color(0xffF4FBF5),
                appBarTheme: const AppBarTheme(
                  backgroundColor: Color(0xff1E3A5F),
                  foregroundColor: Colors.white,
                ),
                cardColor: Colors.white,
                dividerColor: Colors.grey,
              ),

              // ✅ DARK THEME (SAFE)
              darkTheme: ThemeData(
                brightness: Brightness.dark,
                primaryColor: const Color(0xff39C048),
                colorScheme: ColorScheme.fromSeed(
                    seedColor: const Color(0xff39C048), brightness: Brightness.dark),
                visualDensity: VisualDensity.adaptivePlatformDensity,
                scaffoldBackgroundColor: Colors.black,
                canvasColor: Colors.black,
                cardColor: Colors.grey,
                appBarTheme: const AppBarTheme(
                  backgroundColor: Color(0xff1E3A5F),
                  foregroundColor: Colors.white,
                ),
                dividerColor: Colors.grey,
              ),

              themeMode: themeMode,
              home: initialHome,
            );
          },
        );
      },
    );
  }
}

