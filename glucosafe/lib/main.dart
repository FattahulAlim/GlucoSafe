import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'core/services/notification_service.dart';
import 'features/auth/presentation/pages/reset_password_page.dart';
import 'features/auth/presentation/pages/welcome_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appLinks = AppLinks();
  final initialUri = await appLinks.getInitialLink();
  await Firebase.initializeApp();
  await NotificationService().initialize();
  runApp(GlucoSafeApp(appLinks: appLinks, initialUri: initialUri));
}

class GlucoSafeApp extends StatefulWidget {
  const GlucoSafeApp({super.key, this.appLinks, this.initialUri});

  final AppLinks? appLinks;
  final Uri? initialUri;

  @override
  State<GlucoSafeApp> createState() => _GlucoSafeAppState();
}

class _GlucoSafeAppState extends State<GlucoSafeApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<Uri>? _linkSubscription;

  @override
  void initState() {
    super.initState();
    final appLinks = widget.appLinks;
    if (appLinks != null) {
      _linkSubscription = appLinks.uriLinkStream.listen(
        _openResetLink,
        onError: (Object error) => debugPrint('Deep link error: $error'),
      );
    }

    final initialUri = widget.initialUri;
    if (initialUri != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openResetLink(initialUri);
      });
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
      title: 'GlucoSafe',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blueGrey),
        useMaterial3: true,
        fontFamily: 'Roboto', // Default font mirip wireframe
      ),
      home: const WelcomePage(),
      debugShowCheckedModeBanner: false, // Menghilangkan banner debug
    );
  }
}
