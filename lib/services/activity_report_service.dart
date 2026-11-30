import 'package:supabase_flutter/supabase_flutter.dart';

import 'oneplace_session.dart';

class ActivityChildOption {
  final String idUser;
  final String name;
  final String? photoUrl;

  const ActivityChildOption({
    required this.idUser,
    required this.name,
    this.photoUrl,
  });
}

class ActivityRoomContext {
  final String? roomId;
  final String roomName;
  final bool isParent;
  final bool isPremium;
  final List<ActivityChildOption> children;

  const ActivityRoomContext({
    required this.roomId,
    required this.roomName,
    required this.isParent,
    required this.isPremium,
    required this.children,
  });
}

class ActivityReportSummary {
  final int totalTasks;
  final int completedTasks;
  final int waitingVerificationTasks;
  final int notDoneTasks;
  final int sameDayCount;
  final int overOneDayCount;
  final double? avgDurationMinutes;
  final double? sameDayRatePct;
  final double completionRatePct;
  final int emergencyCount;
  final int chatCount;
  final int galleryCount;

  const ActivityReportSummary({
    required this.totalTasks,
    required this.completedTasks,
    required this.waitingVerificationTasks,
    required this.notDoneTasks,
    required this.sameDayCount,
    required this.overOneDayCount,
    required this.avgDurationMinutes,
    required this.sameDayRatePct,
    required this.completionRatePct,
    required this.emergencyCount,
    required this.chatCount,
    required this.galleryCount,
  });

  factory ActivityReportSummary.fromMap(Map<String, dynamic> map) {
    return ActivityReportSummary(
      totalTasks: _asInt(map['total_tasks']),
      completedTasks: _asInt(map['completed_tasks']),
      waitingVerificationTasks: _asInt(map['waiting_verification_tasks']),
      notDoneTasks: _asInt(map['not_done_tasks']),
      sameDayCount: _asInt(map['same_day_count']),
      overOneDayCount: _asInt(map['over_one_day_count']),
      avgDurationMinutes: _asDoubleOrNull(map['avg_duration_minutes']),
      sameDayRatePct: _asDoubleOrNull(map['same_day_rate_pct']),
      completionRatePct: _asDoubleOrNull(map['completion_rate_pct']) ?? 0,
      emergencyCount: _asInt(map['emergency_count']),
      chatCount: _asInt(map['chat_count']),
      galleryCount: _asInt(map['gallery_count']),
    );
  }
}

class ActivityCategoryStats {
  final String kategori;
  final int total;
  final int completed;
  final int waitingVerification;
  final int notDone;
  final int sameDayCount;
  final int overOneDayCount;
  final double? avgDurationMinutes;
  final double? sameDayRatePct;
  final double completionRatePct;

  const ActivityCategoryStats({
    required this.kategori,
    required this.total,
    required this.completed,
    required this.waitingVerification,
    required this.notDone,
    required this.sameDayCount,
    required this.overOneDayCount,
    required this.avgDurationMinutes,
    required this.sameDayRatePct,
    required this.completionRatePct,
  });

  factory ActivityCategoryStats.fromMap(Map<String, dynamic> map) {
    return ActivityCategoryStats(
      kategori: map['kategori']?.toString() ?? 'rumah',
      total: _asInt(map['total']),
      completed: _asInt(map['completed']),
      waitingVerification: _asInt(map['waiting_verification']),
      notDone: _asInt(map['not_done']),
      sameDayCount: _asInt(map['same_day_count']),
      overOneDayCount: _asInt(map['over_one_day_count']),
      avgDurationMinutes: _asDoubleOrNull(map['avg_duration_minutes']),
      sameDayRatePct: _asDoubleOrNull(map['same_day_rate_pct']),
      completionRatePct: _asDoubleOrNull(map['completion_rate_pct']) ?? 0,
    );
  }
}

class ActivityDailyCompleted {
  final DateTime date;
  final int completed;
  final int sekolah;
  final int rumah;

  const ActivityDailyCompleted({
    required this.date,
    required this.completed,
    required this.sekolah,
    required this.rumah,
  });

  factory ActivityDailyCompleted.fromMap(Map<String, dynamic> map) {
    final rawDate = map['date']?.toString() ?? '';
    final parsed = DateTime.tryParse(rawDate);
    final now = DateTime.now();
    final localDate = parsed == null
        ? DateTime(now.year, now.month, now.day)
        : DateTime(parsed.year, parsed.month, parsed.day);
    return ActivityDailyCompleted(
      date: localDate,
      completed: _asInt(map['completed']),
      sekolah: _asInt(map['sekolah']),
      rumah: _asInt(map['rumah']),
    );
  }
}

class ActivityTaskItem {
  final String idTugas;
  final String judul;
  final String deskripsiTugas;
  final String kategori;
  final String status;
  final DateTime createdAt;
  final DateTime? completedAt;
  final String? buktiFoto;
  final double? durationMinutes;
  final String durationBucket;

  const ActivityTaskItem({
    required this.idTugas,
    required this.judul,
    required this.deskripsiTugas,
    required this.kategori,
    required this.status,
    required this.createdAt,
    required this.completedAt,
    required this.buktiFoto,
    required this.durationMinutes,
    required this.durationBucket,
  });

  factory ActivityTaskItem.fromMap(Map<String, dynamic> map) {
    final created =
        DateTime.tryParse(map['created_at']?.toString() ?? '')?.toLocal() ??
        DateTime.now();
    final completed = DateTime.tryParse(
      map['completed_at']?.toString() ?? '',
    )?.toLocal();
    return ActivityTaskItem(
      idTugas: map['id_tugas']?.toString() ?? '',
      judul: map['judul']?.toString() ?? '',
      deskripsiTugas: map['deskripsi_tugas']?.toString() ?? '',
      kategori: map['kategori']?.toString() ?? 'rumah',
      status: map['status']?.toString() ?? 'pending',
      createdAt: created,
      completedAt: completed,
      buktiFoto: map['bukti_foto']?.toString(),
      durationMinutes: _asDoubleOrNull(map['duration_minutes']),
      durationBucket: map['duration_bucket']?.toString() ?? 'not_done',
    );
  }
}

class ActivityEmergencyItem {
  final DateTime createdAt;
  final String? location;

  const ActivityEmergencyItem({required this.createdAt, this.location});

  factory ActivityEmergencyItem.fromMap(Map<String, dynamic> map) {
    return ActivityEmergencyItem(
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      location: map['location']?.toString(),
    );
  }
}

class ActivityReportData {
  final String roomId;
  final String childId;
  final DateTime from;
  final DateTime to;
  final bool isPremium;
  final ActivityReportSummary summary;
  final List<ActivityCategoryStats> categories;
  final List<ActivityDailyCompleted> dailyCompleted;
  final List<ActivityTaskItem> tasks;
  final List<ActivityEmergencyItem> emergencies;

  const ActivityReportData({
    required this.roomId,
    required this.childId,
    required this.from,
    required this.to,
    required this.isPremium,
    required this.summary,
    required this.categories,
    required this.dailyCompleted,
    required this.tasks,
    required this.emergencies,
  });

  factory ActivityReportData.fromMap(Map<String, dynamic> map) {
    final rawSummary = map['summary'] is Map
        ? Map<String, dynamic>.from(map['summary'] as Map)
        : <String, dynamic>{};
    final rawCategories = map['categories'] is List
        ? List<dynamic>.from(map['categories'] as List)
        : const <dynamic>[];
    final rawDaily = map['daily_completed'] is List
        ? List<dynamic>.from(map['daily_completed'] as List)
        : const <dynamic>[];
    final rawTasks = map['tasks'] is List
        ? List<dynamic>.from(map['tasks'] as List)
        : const <dynamic>[];
    final rawEmergencies = map['emergencies'] is List
        ? List<dynamic>.from(map['emergencies'] as List)
        : const <dynamic>[];

    return ActivityReportData(
      roomId: map['room_id']?.toString() ?? '',
      childId: map['child_id']?.toString() ?? '',
      from:
          DateTime.tryParse(map['from']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      to:
          DateTime.tryParse(map['to']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
      isPremium: map['is_premium'] == true,
      summary: ActivityReportSummary.fromMap(rawSummary),
      categories: rawCategories
          .whereType<Map>()
          .map((e) => ActivityCategoryStats.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      dailyCompleted: rawDaily
          .whereType<Map>()
          .map(
            (e) => ActivityDailyCompleted.fromMap(Map<String, dynamic>.from(e)),
          )
          .toList(),
      tasks: rawTasks
          .whereType<Map>()
          .map((e) => ActivityTaskItem.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      emergencies: rawEmergencies
          .whereType<Map>()
          .map(
            (e) => ActivityEmergencyItem.fromMap(Map<String, dynamic>.from(e)),
          )
          .toList(),
    );
  }
}

class ActivityReportService {
  ActivityReportService._();

  static SupabaseClient get _client => Supabase.instance.client;

  static Future<ActivityRoomContext> loadRoomContext({
    dynamic roomId,
    String? roomName,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return const ActivityRoomContext(
        roomId: null,
        roomName: '',
        isParent: false,
        isPremium: false,
        children: [],
      );
    }

    final resolvedRoomId =
        roomId?.toString() ?? await OnePlaceSession.findRoomId(userId);
    if (resolvedRoomId == null || resolvedRoomId.trim().isEmpty) {
      return const ActivityRoomContext(
        roomId: null,
        roomName: '',
        isParent: false,
        isPremium: false,
        children: [],
      );
    }

    final isParent = await OnePlaceSession.isParent(resolvedRoomId, userId);
    if (!isParent) {
      return ActivityRoomContext(
        roomId: resolvedRoomId,
        roomName: roomName ?? 'Family Room',
        isParent: false,
        isPremium: false,
        children: const [],
      );
    }

    String resolvedRoomName = roomName?.trim() ?? '';
    if (resolvedRoomName.isEmpty) {
      try {
        final roomRow = await _client
            .from('family_room')
            .select('nama_room')
            .eq('id_room', resolvedRoomId)
            .maybeSingle();
        resolvedRoomName = roomRow?['nama_room']?.toString() ?? 'Family Room';
      } catch (_) {
        resolvedRoomName = 'Family Room';
      }
    }

    final isPremium = await OnePlaceSession.isRoomPremium(resolvedRoomId);

    final childRows = await _client
        .from('child')
        .select('id_user, nama, photo_url')
        .eq('id_room', resolvedRoomId)
        .order('nama', ascending: true);

    final children = List<Map<String, dynamic>>.from(childRows)
        .map((row) {
          final id = row['id_user']?.toString() ?? '';
          if (id.isEmpty) return null;
          return ActivityChildOption(
            idUser: id,
            name: row['nama']?.toString().trim().isNotEmpty == true
                ? row['nama'].toString().trim()
                : 'Anak',
            photoUrl: row['photo_url']?.toString(),
          );
        })
        .whereType<ActivityChildOption>()
        .toList();

    return ActivityRoomContext(
      roomId: resolvedRoomId,
      roomName: resolvedRoomName,
      isParent: true,
      isPremium: isPremium,
      children: children,
    );
  }

  static Future<ActivityReportData> fetchReport({
    required String childId,
    required DateTime from,
    required DateTime to,
  }) async {
    final result = await _client.rpc<dynamic>(
      'oneplace_activity_report',
      params: <String, dynamic>{
        'p_child_id': childId,
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
        'p_tz_offset_minutes': DateTime.now().timeZoneOffset.inMinutes,
      },
    );

    if (result is! Map) {
      throw StateError('Format respons oneplace_activity_report tidak valid');
    }

    return ActivityReportData.fromMap(Map<String, dynamic>.from(result));
  }

  static bool isAccessDenied(Object error) {
    if (error is PostgrestException && error.code == '42501') return true;
    final text = error.toString().toLowerCase();
    return text.contains('42501') ||
        text.contains('permission denied') ||
        text.contains('hanya orang tua');
  }

  static String formatDurationMinutes(
    double? minutes, {
    required String minuteUnit,
    required String hourUnit,
    required String dayUnit,
    String emptyLabel = '—',
  }) {
    if (minutes == null) return emptyLabel;
    final totalMinutes = minutes.round();
    if (totalMinutes < 60) {
      return '$totalMinutes $minuteUnit';
    }
    final totalHours = totalMinutes ~/ 60;
    final remMinutes = totalMinutes % 60;
    if (totalHours < 24) {
      if (remMinutes == 0) return '$totalHours $hourUnit';
      return '$totalHours $hourUnit $remMinutes $minuteUnit';
    }
    final days = totalHours ~/ 24;
    final remHours = totalHours % 24;
    if (remHours == 0) return '$days $dayUnit';
    return '$days $dayUnit $remHours $hourUnit';
  }
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}

double? _asDoubleOrNull(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}
