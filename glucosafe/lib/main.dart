import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'core/services/auth_service.dart';
import 'core/services/notification_service.dart';
import 'features/auth/presentation/pages/reset_password_page.dart';
import 'features/auth/presentation/pages/welcome_page.dart';
import 'features/home/presentation/pages/home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final appLinks = AppLinks();
  Uri? initialUri;
  try {
    initialUri = await appLinks.getInitialLink();
  } catch (e) {
    debugPrint('Deep link init error: $e');
  }

  var isLoggedIn = false;
  try {
    isLoggedIn = await AuthService().isLoggedIn();
  } catch (e) {
    debugPrint('Session check error: $e');
  }

  runApp(
    GlucoSafeApp(
      appLinks: appLinks,
      initialUri: initialUri,
      isLoggedIn: isLoggedIn,
    ),
  );
}

class GlucoSafeApp extends StatefulWidget {
  const GlucoSafeApp({
    super.key,
    this.appLinks,
    this.initialUri,
    this.isLoggedIn = false,
  });

  final AppLinks? appLinks;
  final Uri? initialUri;
  final bool isLoggedIn;

  @override
  State<GlucoSafeApp> createState() => _GlucoSafeAppState();
}

class _GlucoSafeAppState extends State<GlucoSafeApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<Uri>? _linkSubscription;
  FirebaseAnalyticsObserver? _analyticsObserver;

  @override
  void initState() {
    super.initState();
    final appLinks = widget.appLinks;
    if (appLinks != null) {
      _linkSubscription = appLinks.uriLinkStream.listen(
        _openResetLink,
        onError: (Object error) => debugPrint('Deep link error: $error'),
      );
      unawaited(_initFirebaseAndNotifications());
    }

    final initialUri = widget.initialUri;
    if (initialUri != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openResetLink(initialUri);
      });
    }
  }

  Future<void> _initFirebaseAndNotifications() async {
    try {
      await Firebase.initializeApp();
    } catch (e) {
      debugPrint('Firebase init error: $e');
      return;
    }

    try {
      final analytics = FirebaseAnalytics.instance;
      await analytics.setAnalyticsCollectionEnabled(true);
      await analytics.logAppOpen();
      if (mounted) {
        setState(() {
          _analyticsObserver = FirebaseAnalyticsObserver(analytics: analytics);
        });
      }
    } catch (e) {
      debugPrint('Firebase Analytics init error: $e');
    }

    try {
      await NotificationService().initialize(navigatorKey: _navigatorKey);
    } catch (e) {
      debugPrint('Notification init error: $e');
    }
  }

  @override
  void dispose() {
    _linkSubscription?.cancel();
    super.dispose();
  }

  void _openResetLink(Uri uri) {
    if (uri.scheme != 'glucosafe' || uri.host != 'reset-password') return;

    _navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => ResetPasswordPage(
          userId: int.tryParse(uri.queryParameters['id'] ?? ''),
          token: uri.queryParameters['token'],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [?_analyticsObserver],
      title: 'GlucoSafe',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: widget.isLoggedIn ? const HomePage() : const WelcomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}
