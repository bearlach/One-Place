import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile_dua/screens/welcome_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mobile_dua/screens/main_navigation_screen.dart';
import 'package:mobile_dua/screens/complete_profile_screen.dart';
import 'package:mobile_dua/services/calendar_notification_service.dart';
import 'package:mobile_dua/services/push_notification_service.dart';
import 'package:mobile_dua/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  try {
    debugPrint('1. init localization');
    await EasyLocalization.ensureInitialized();
    await initializeDateFormatting('id', null);
    await initializeDateFormatting('en', null);

    debugPrint('2. init notifikasi lokal');
    await CalendarNotificationService.instance.init();

    debugPrint('3. init supabase');
    await Supabase.initialize(
      url: 'https://uytlmgavevrrmfklmfdv.supabase.co',
      publishableKey: 'sb_publishable_Gpi_2ELD0RwUFjVJm-GNzw_iK2qc3v7',
    );

    debugPrint('4. init theme');
    await ThemeController.instance.init();

    debugPrint('5. cek remember me');
    final prefs = await SharedPreferences.getInstance();
    final rememberMe = prefs.getBool('remember_me') ?? true;
    if (!rememberMe) {
      try {
        await PushNotificationService.instance.unregisterBeforeSignOut();
        await Supabase.instance.client.auth.signOut().timeout(
          const Duration(seconds: 5),
        );
      } catch (e) {
        debugPrint('signOut gagal: $e');
      }
    }
    debugPrint('6. semua init beres');
    unawaited(_startPushServices());
  } catch (e, st) {
    debugPrint('INIT ERROR: $e\n$st');
  }

  Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
    if (data.event == AuthChangeEvent.userUpdated) {
      final user = data.session?.user;
      if (user == null) return;

      final role = user.userMetadata?['role'] as String? ?? 'child';
      final table = role == 'parents' ? 'parents' : 'child';

      try {
        await Supabase.instance.client
            .from(table)
            .update({'email': user.email})
            .eq('id_user', user.id);
      } catch (e) {
        debugPrint('Gagal sinkron email ke tabel: $e');
      }
    }
  });

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('id')],
      path: 'assets/translations', // folder json terjemahan
      fallbackLocale: const Locale('id'), // default Bahasa Indonesia
      saveLocale: true,
      child: const MyApp(),
    ),
  );
}

Future<void> _startPushServices() async {
  try {
    await Firebase.initializeApp();
    await PushNotificationService.instance.init();
  } catch (e, st) {
    debugPrint('Gagal mulai Firebase: $e\n$st');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: ThemeController.instance,
      builder: (context, _) {
        final palette = ThemeController.instance.palette;
        return MaterialApp(
          navigatorKey: PushNotificationService.navigatorKey,
          debugShowCheckedModeBanner: false,
          title: 'OnePlace',
          localizationsDelegates: context.localizationDelegates,
          supportedLocales: context.supportedLocales,
          locale: context.locale,
          theme: buildAppTheme(palette),
          themeAnimationDuration: const Duration(milliseconds: 320),
          themeAnimationCurve: Curves.easeInOut,
          home: const AuthGate(),
        );
      },
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  int _refresh = 0;
  String? _pushKey;

  void _schedulePushConfiguration(String userId, String locale) {
    final key = '$userId:$locale';
    if (_pushKey == key) return;
    _pushKey = key;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      unawaited(
        PushNotificationService.instance.configureAfterLogin(
          locale: locale,
          messenger: messenger,
        ),
      );
    });
  }

  Future<bool> _hasProfile(String userId) async {
    final client = Supabase.instance.client;

    final parent = await client
        .from('parents')
        .select('id_user')
        .eq('id_user', userId)
        .maybeSingle();
    if (parent != null) return true;

    final child = await client
        .from('child')
        .select('id_user')
        .eq('id_user', userId)
        .maybeSingle();
    return child != null;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session =
            snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;

        if (session == null) {
          _pushKey = null;
          return const WelcomeScreen();
        }

        _schedulePushConfiguration(
          session.user.id,
          context.locale.languageCode,
        );

        return FutureBuilder<bool>(
          key: ValueKey('${session.user.id}-$_refresh'),
          future: _hasProfile(session.user.id),
          builder: (context, profileSnap) {
            if (profileSnap.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            if (profileSnap.data == true || session != null) return const MainNavigationScreen();

            return CompleteProfileScreen(
              onDone: () => setState(() => _refresh++),
            );
          },
        );
      },
    );
  }
}
