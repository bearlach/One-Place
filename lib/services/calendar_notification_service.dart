import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class CalendarNotificationService {
  CalendarNotificationService._();

  static final CalendarNotificationService instance =
      CalendarNotificationService._();

  static const String _channelId = 'calendar_event_reminder';
  static String get _channelName => 'event_reminder_title'.tr();
  static String get _channelDescription => 'calendar.channel_description'.tr();
  static const int _defaultHour = 9;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  FlutterLocalNotificationsPlugin get plugin => _plugin;

  late tz.Location _location;
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;

    tzdata.initializeTimeZones();
    _location = tz.getLocation('Asia/Jakarta');

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestSoundPermission: true,
      requestBadgePermission: true,
    );

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
      ),
    );

    _initialized = true;
  }

  Future<void> scheduleEvent(
    Map<String, dynamic> event, {
    bool showImmediateIfDue = true,
    Locale? locale,
  }) async {
    await init();
    final languageCode = locale?.languageCode ?? 'id';

    for (final occurrence in _occurrences(event)) {
      final id = _notificationId(event, occurrence);
      final scheduledDate = _scheduledDate(occurrence);
      await _plugin.cancel(id: id);

      if (scheduledDate.isBefore(tz.TZDateTime.now(_location))) {
        if (!showImmediateIfDue) continue;
        await _plugin.show(
          id: id,
          title: 'event_reminder_title'.tr(),
          body: _body(event, occurrence, languageCode),
          notificationDetails: _notificationDetails(),
          payload: 'calendar_event:${event['id']}',
        );
        continue;
      }

      await _plugin.zonedSchedule(
        id: id,
        title: 'event_reminder_title'.tr(),
        body: _body(event, occurrence, languageCode),
        scheduledDate: scheduledDate,
        notificationDetails: _notificationDetails(),
        payload: 'calendar_event:${event['id']}',
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    }
  }

  Future<void> syncEvents(
    Iterable<Map<String, dynamic>> events, {
    Locale? locale,
  }) async {
    for (final event in events) {
      await scheduleEvent(event, showImmediateIfDue: false, locale: locale);
    }
  }

  Future<void> cancelEvent(Map<String, dynamic> event) async {
    await init();

    for (final occurrence in _occurrences(event)) {
      await _plugin.cancel(id: _notificationId(event, occurrence));
    }
  }

  NotificationDetails _notificationDetails() {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(),
    );
  }

  tz.TZDateTime _scheduledDate(DateTime occurrence) {
    final reminder = DateTime(
      occurrence.year,
      occurrence.month,
      occurrence.day - 1,
      occurrence.hour,
      occurrence.minute,
    );
    return tz.TZDateTime.from(reminder, _location);
  }

  String _body(
    Map<String, dynamic> event,
    DateTime occurrence,
    String languageCode,
  ) {
    final title = event['judul']?.toString() ?? '';
    final time = DateFormat.jm(languageCode).format(occurrence);
    final args = {'time': time, 'title': title};
    final days = occurrence
        .difference(
          DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          ),
        )
        .inDays;

    if (days == 0) {
      return 'event_reminder_today'.tr(namedArgs: args);
    }
    if (days == 1) {
      return 'event_reminder_tomorrow'.tr(namedArgs: args);
    }
    return 'event_reminder_body'.tr(namedArgs: args);
  }

  int _notificationId(Map<String, dynamic> event, DateTime occurrence) {
    final eventId = event['id']?.toString() ?? jsonEncode(event);
    final key = '$eventId:${DateFormat('yyyy-MM-dd').format(occurrence)}';
    return (key.hashCode & 0x7fffffff) + 1;
  }

  DateTime? _parseDate(dynamic value) {
    if (value is DateTime) {
      return DateTime(value.year, value.month, value.day);
    }
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  ({int hour, int minute}) _parseTime(dynamic value) {
    if (value == null || value.toString().trim().isEmpty) {
      return (hour: _defaultHour, minute: 0);
    }

    final parts = value.toString().split(':');
    if (parts.length < 2) return (hour: _defaultHour, minute: 0);

    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return (hour: _defaultHour, minute: 0);
    }
    return (hour: hour, minute: minute);
  }

  String _repeatValue(dynamic value) {
    final repeat = value?.toString() ?? 'tidak';
    return ['tidak', 'mingguan', 'bulanan', 'tahunan'].contains(repeat)
        ? repeat
        : 'tidak';
  }

  List<DateTime> _occurrences(Map<String, dynamic> event) {
    final base = _parseDate(event['tanggal']);
    if (base == null) return const <DateTime>[];

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final time = _parseTime(event['jam']);
    final repeat = _repeatValue(event['ulang']);
    final limitDays = repeat == 'tahunan' ? 3650 : 370;
    final limit = today.add(Duration(days: limitDays));
    final result = <DateTime>[];

    void addIfNeeded(DateTime value) {
      final date = DateTime(
        value.year,
        value.month,
        value.day,
        time.hour,
        time.minute,
      );
      if (date.isBefore(today) || date.isAfter(limit)) return;
      result.add(date);
    }

    switch (repeat) {
      case 'mingguan':
        for (
          var date = base;
          !date.isAfter(limit);
          date = date.add(const Duration(days: 7))
        ) {
          addIfNeeded(date);
        }
        break;
      case 'bulanan':
        var year = base.year;
        var month = base.month;
        while (true) {
          final candidate = DateTime(year, month, base.day);
          if (candidate.isAfter(limit)) break;
          if (candidate.day == base.day) {
            addIfNeeded(candidate);
          }
          month += 1;
          if (month > 12) {
            month = 1;
            year += 1;
          }
        }
        break;
      case 'tahunan':
        for (var year = base.year; ; year += 1) {
          final candidate = DateTime(year, base.month, base.day);
          if (candidate.isAfter(limit)) break;
          if (candidate.month == base.month && candidate.day == base.day) {
            addIfNeeded(candidate);
          }
        }
        break;
      default:
        addIfNeeded(base);
        break;
    }

    return result;
  }
}
