import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../features/home/presentation/pages/home_page.dart';
import '../config/api_config.dart';
import 'api_client.dart';
import 'storage_service.dart';

/// Top-level background handler for FCM messages received when the app is
/// in background or terminated state.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
    debugPrint('[FCM] Background message received: ${message.messageId}');
  } catch (e) {
    debugPrint('[FCM] Background init error: $e');
  }
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  static const String _channelId = 'glucosafe_reminders';
  static const String _channelName = 'Pengingat Skrining';
  static const String _channelDescription =
      'Notifikasi pengingat skrining risiko diabetes mingguan';
  static const String _smallIcon = '@drawable/ic_stat_glucosafe';

  final FirebaseMessaging _fcm = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  GlobalKey<NavigatorState>? _navigatorKey;

  Future<void> initialize({GlobalKey<NavigatorState>? navigatorKey}) async {
    if (navigatorKey != null) {
      _navigatorKey = navigatorKey;
    }
    if (_initialized) return;

    await _requestPermission();
    await _setupLocalNotifications();

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

    final initialMessage = await _fcm.getInitialMessage();
    if (initialMessage != null) {
      _handleNotificationTap(initialMessage);
    }

    _fcm.onTokenRefresh.listen((newToken) {
      unawaited(syncTokenWithBackend(fcmToken: newToken));
    });

    unawaited(syncTokenWithBackend());

    _initialized = true;
  }

  /// Syncs the device FCM token to the backend if the user is logged in.
  Future<void> syncTokenWithBackend({String? fcmToken}) async {
    try {
      final authToken = await StorageService().getToken();
      if (authToken == null || authToken.isEmpty) return;

      final token = fcmToken ?? await getToken();
      if (token == null || token.isEmpty) return;

      await ApiClient().post<dynamic>('${ApiConfig.usersPath}/fcm-token', {
        'fcm_token': token,
      }, token: authToken);
    } catch (e) {
      debugPrint('[FCM] Gagal sinkronisasi token ke backend: $e');
    }
  }

  Future<String?> getToken() async {
    try {
      return await _fcm.getToken();
    } catch (e) {
      debugPrint('[FCM] Gagal mengambil token: $e');
      return null;
    }
  }

  Stream<String> get onTokenRefresh => _fcm.onTokenRefresh;

  Future<void> _requestPermission() async {
    final settings = await _fcm.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    debugPrint('[FCM] Permission status: ${settings.authorizationStatus}');
  }

  Future<void> _setupLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(_smallIcon);
    const initSettings = InitializationSettings(android: androidSettings);

    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        debugPrint('[FCM] Local notification tapped: ${details.payload}');
        unawaited(_navigateToHomeIfLoggedIn());
      },
    );

    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDescription,
      importance: Importance.high,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  void _handleForegroundMessage(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;

    _localNotifications.show(
      notification.hashCode,
      notification.title,
      notification.body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          icon: _smallIcon,
        ),
      ),
    );
  }

  void _handleNotificationTap(RemoteMessage message) {
    debugPrint('[FCM] Notification opened app: ${message.data}');
    unawaited(_navigateToHomeIfLoggedIn());
  }

  Future<void> _navigateToHomeIfLoggedIn() async {
    try {
      final isLoggedIn = await StorageService().isLoggedIn();
      if (!isLoggedIn) return;
      _navigatorKey?.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomePage()),
        (route) => false,
      );
    } catch (e) {
      debugPrint('[FCM] Navigation error: $e');
    }
  }
}
