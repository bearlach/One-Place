import 'dart:async';
import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../screens/notification_screen.dart';
import 'calendar_notification_service.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) await Firebase.initializeApp();
}

class PushNotificationService {
  PushNotificationService._();

  static final PushNotificationService instance = PushNotificationService._();

  static const String emergencyChannelId = 'emergency';
  static const String generalChannelId = 'general';
  static const String _tokenPrefKey = 'fcm_device_token';
  static const String _channelLocalePrefKey = 'fcm_channel_locale';

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  static final ValueNotifier<int> notificationsChanged = ValueNotifier<int>(0);

  final FlutterLocalNotificationsPlugin _localNotifications =
      CalendarNotificationService.instance.plugin;
  final Completer<void> _initCompleter = Completer<void>();

  bool _initStarted = false;
  bool _permissionRequested = false;
  bool _explanationShown = false;
  String _locale = 'id';
  String? _registeredToken;
  String? _registeredUserId;
  String? _registeredLocale;
  RemoteMessage? _pendingOpenedMessage;
  FirebaseMessaging? _messaging;

  Future<void> init() async {
    if (_initStarted) return _initCompleter.future;
    _initStarted = true;

    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      _messaging = FirebaseMessaging.instance;

      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpenedMessage);
      _messaging!.onTokenRefresh.listen(_handleTokenRefreshed);

      _pendingOpenedMessage = await _messaging!.getInitialMessage();
      _initCompleter.complete();
    } catch (e, st) {
      debugPrint('Gagal init push notification: $e\n$st');
      if (!_initCompleter.isCompleted) _initCompleter.complete();
    }

    return _initCompleter.future;
  }

  Future<void> configureAfterLogin({
    required String locale,
    ScaffoldMessengerState? messenger,
  }) async {
    await init();
    _locale = _normalizeLocale(locale);
    await _createChannels();
    await _requestPermissionOnce(messenger);
    await registerCurrentToken(locale: _locale);
    await _openPendingMessage();
  }

  Future<void> onLocaleChanged(String locale) async {
    final normalized = _normalizeLocale(locale);
    _locale = normalized;
    await init();
    await _createChannels();
    await registerCurrentToken(locale: normalized);
  }

  Future<void> registerCurrentToken({required String locale}) async {
    await init();
    final normalized = _normalizeLocale(locale);
    _locale = normalized;

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final token = await _fetchToken();
    if (token == null || token.isEmpty) return;

    if (_registeredToken == token &&
        _registeredUserId == user.id &&
        _registeredLocale == normalized) {
      return;
    }

    try {
      final registered = await _registerRpc(token, normalized);
      if (registered) {
        _registeredToken = token;
        _registeredLocale = normalized;
      }
    } catch (e) {
      debugPrint('Gagal daftar token FCM: $e');
    }
  }

  Future<void> unregisterBeforeSignOut() async {
    final token = await _readStoredToken();
    if (token != null && token.isNotEmpty) {
      try {
        await Supabase.instance.client.rpc<dynamic>(
          'oneplace_unregister_device_token',
          params: {'p_token': token},
        );
      } catch (e) {
        debugPrint('Gagal hapus token FCM: $e');
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenPrefKey);
    } catch (e) {
      debugPrint('Gagal hapus token lokal: $e');
    }

    _registeredToken = null;
    _registeredUserId = null;
    _registeredLocale = null;
    _pendingOpenedMessage = null;
  }

  Future<void> _requestPermissionOnce(ScaffoldMessengerState? messenger) async {
    if (_permissionRequested) return;
    _permissionRequested = true;

    bool? granted;
    try {
      granted = await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Gagal minta izin notifikasi: $e');
    }

    if (granted == false && messenger != null && !_explanationShown) {
      _explanationShown = true;
      messenger.showSnackBar(
        SnackBar(content: Text('push.permission_denied'.tr())),
      );
    }
  }

  Future<void> _createChannels() async {
    final android = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final previousLocale = prefs.getString(_channelLocalePrefKey);
      if (previousLocale != null && previousLocale != _locale) {
        await android.deleteNotificationChannel(channelId: emergencyChannelId);
        await android.deleteNotificationChannel(channelId: generalChannelId);
      }

      await android.createNotificationChannel(
        AndroidNotificationChannel(
          emergencyChannelId,
          'push.channel.emergency.name'.tr(),
          description: 'push.channel.emergency.description'.tr(),
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          vibrationPattern: Int64List.fromList(const [0, 500, 200, 500]),
        ),
      );

      await android.createNotificationChannel(
        AndroidNotificationChannel(
          generalChannelId,
          'push.channel.general.name'.tr(),
          description: 'push.channel.general.description'.tr(),
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );

      if (previousLocale != _locale) {
        await prefs.setString(_channelLocalePrefKey, _locale);
      }
    } catch (e) {
      debugPrint('Gagal siap channel notifikasi: $e');
    }
  }

  Future<void> _handleTokenRefreshed(String token) async {
    await _storeToken(token);

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    if (_registeredToken == token &&
        _registeredUserId == user.id &&
        _registeredLocale == _locale) {
      return;
    }

    try {
      final registered = await _registerRpc(token, _locale);
      if (registered) {
        _registeredToken = token;
        _registeredLocale = _locale;
      }
    } catch (e) {
      debugPrint('Gagal daftar token FCM baru: $e');
    }
  }

  Future<bool> _registerRpc(String token, String locale) async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return false;

    await Supabase.instance.client.rpc<dynamic>(
      'oneplace_register_device_token',
      params: {'p_token': token, 'p_platform': 'android', 'p_locale': locale},
    );
    _registeredUserId = userId;
    return true;
  }

  Future<String?> _readStoredToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_tokenPrefKey);
    } catch (e) {
      debugPrint('Gagal baca token FCM lokal: $e');
      return null;
    }
  }

  Future<void> _storeToken(String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenPrefKey, token);
    } catch (e) {
      debugPrint('Gagal simpan token FCM lokal: $e');
    }
  }

  Future<String?> _fetchToken() async {
    final stored = await _readStoredToken();
    if (stored != null && stored.isNotEmpty) return stored;

    final messaging = _messaging;
    if (messaging == null) return null;

    try {
      final token = await messaging.getToken();
      if (token == null || token.isEmpty) return null;
      await _storeToken(token);
      return token;
    } catch (e) {
      debugPrint('Gagal ambil token FCM: $e');
      return null;
    }
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    notificationsChanged.value++;
    if (message.data['type'] != 'emergency') return;

    try {
      await _localNotifications.show(
        id: DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title:
            message.notification?.title ?? 'notification.emergency_title'.tr(),
        body: message.notification?.body ?? '',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            emergencyChannelId,
            'push.channel.emergency.name'.tr(),
            channelDescription: 'push.channel.emergency.description'.tr(),
            importance: Importance.max,
            priority: Priority.max,
            playSound: true,
            enableVibration: true,
            vibrationPattern: Int64List.fromList(const [0, 500, 200, 500]),
          ),
          iOS: const DarwinNotificationDetails(),
        ),
        payload: message.data['id_notification'],
      );
    } catch (e) {
      debugPrint('Gagal tampilkan notifikasi darurat: $e');
    }
  }

  void _handleOpenedMessage(RemoteMessage message) {
    _pendingOpenedMessage = message;
    unawaited(_openPendingMessage());
  }

  Future<void> _openPendingMessage() async {
    final state = navigatorKey.currentState;
    if (state == null || _pendingOpenedMessage == null) return;

    final message = _pendingOpenedMessage;
    _pendingOpenedMessage = null;
    state.push(MaterialPageRoute(builder: (_) => const NotificationScreen()));
    debugPrint(
      'Notifikasi dibuka: ${message?.data['type'] ?? ''} / '
      '${message?.data['id_notification'] ?? ''}',
    );
  }

  String _normalizeLocale(String? value) => value == 'en' ? 'en' : 'id';
}
