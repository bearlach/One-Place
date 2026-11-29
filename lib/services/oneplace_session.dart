import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'room_feature_catalog.dart';

class RoomSession {
  final String roomId;
  final String roomName;
  final String? roomCode;
  final String? photoUrl;
  final List<String> features;
  final bool isPremium;
  final DateTime? premiumExpiresAt;
  final String role;
  final Map<String, String> memberNames;
  final Map<String, String?> memberPhotos;

  RoomSession({
    required this.roomId,
    required this.roomName,
    this.roomCode,
    this.photoUrl,
    this.features = const [],
    this.isPremium = false,
    this.premiumExpiresAt,
    this.role = 'child',
    this.memberNames = const {},
    this.memberPhotos = const {},
  });

  bool get isParent => role == 'parents';
}

class OnePlaceSession {
  static SupabaseClient get _client => Supabase.instance.client;

  static String? get currentUserId => _client.auth.currentUser?.id;

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }

  static DateTime? premiumExpiresAtFromRow(Map<String, dynamic> row) =>
      _parseDate(row['premium_expires_at'])?.toUtc();

  static bool premiumAktifFromRow(Map<String, dynamic> row) {
    if (row['is_premium'] != true) return false;
    final expires = premiumExpiresAtFromRow(row);
    return expires != null && expires.isAfter(DateTime.now().toUtc());
  }

  static bool premiumFromRow(Map<String, dynamic> row) =>
      premiumAktifFromRow(row);

  static const int maxFreeMembers = 3;

  static int batasAnggotaFromRow(Map<String, dynamic> row) {
    if (!premiumAktifFromRow(row)) return maxFreeMembers;

    final raw = row['max_members'];
    final parsed = raw is num
        ? raw.round()
        : int.tryParse(raw?.toString() ?? '');
    return parsed != null && parsed > 0 ? parsed : maxFreeMembers;
  }

  static Future<String?> findRoomId(String userId) async {
    for (final table in ['parents', 'child']) {
      final rows = await _client
          .from(table)
          .select('id_room')
          .eq('id_user', userId)
          .limit(1);
      for (final row in List<Map<String, dynamic>>.from(rows)) {
        final roomId = row['id_room'];
        if (roomId != null) return roomId.toString();
      }
    }
    return null;
  }

  static Future<RoomSession?> resolve() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;

    final roomId = await findRoomId(user.id);
    if (roomId == null) return null;

    final room = await _client
        .from('family_room')
        .select()
        .eq('id_room', roomId)
        .maybeSingle();
    if (room == null) return null;

    final parentRows = await _client
        .from('parents')
        .select('id_user, nama, photo_url')
        .eq('id_room', roomId);
    final childRows = await _client
        .from('child')
        .select('id_user, nama, photo_url')
        .eq('id_room', roomId);

    final names = <String, String>{};
    final photos = <String, String?>{};
    String role = 'child';
    for (final row in [
      ...List<Map<String, dynamic>>.from(parentRows),
      ...List<Map<String, dynamic>>.from(childRows),
    ]) {
      final id = row['id_user']?.toString();
      if (id == null) continue;
      names[id] = row['nama'] as String? ?? 'User';
      photos[id] = row['photo_url'] as String?;
      if (id == user.id) {
        role =
            row.containsKey('id_user') &&
                parentRows.any((p) => p['id_user']?.toString() == id)
            ? 'parents'
            : 'child';
      }
    }

    final features = RoomFeatureCatalog.normalizeIds(room['features']);

    return RoomSession(
      roomId: roomId,
      roomName: room['nama_room'] as String? ?? 'Family Room',
      roomCode: room['kode'] as String?,
      photoUrl: room['photo_url'] as String?,
      features: features,
      isPremium: premiumAktifFromRow(room),
      premiumExpiresAt: premiumExpiresAtFromRow(room),
      role: role,
      memberNames: names,
      memberPhotos: photos,
    );
  }

  static Future<bool> isParent(dynamic roomId, [String? userId]) async {
    final id = userId ?? currentUserId;
    if (id == null || roomId == null) return false;
    final rows = await _client
        .from('parents')
        .select('id_user')
        .eq('id_room', roomId)
        .eq('id_user', id)
        .limit(1);
    return rows.isNotEmpty;
  }

  static Future<bool> isRoomPremium(dynamic roomId) async {
    if (roomId == null) return false;
    try {
      final result = await _client.rpc<bool>(
        'oneplace_room_premium',
        params: {'p_room_id': roomId.toString()},
      );
      return result;
    } catch (_) {
      try {
        final row = await _client
            .from('family_room')
            .select('is_premium, premium_expires_at')
            .eq('id_room', roomId)
            .maybeSingle();
        return row != null && premiumAktifFromRow(row);
      } catch (_) {
        return false;
      }
    }
  }

  static Future<String> signedUrl(
    String bucket,
    String path, {
    int expiresInSeconds = 3600,
  }) {
    return _client.storage.from(bucket).createSignedUrl(path, expiresInSeconds);
  }

  static Future<int> memberCount(dynamic roomId) async {
    if (roomId == null) return 0;
    try {
      final result = await _client.rpc<dynamic>(
        'oneplace_room_member_count',
        params: {'p_room_id': roomId.toString()},
      );
      final parsed = result is num
          ? result.round()
          : int.tryParse(result?.toString() ?? '');
      if (parsed != null && parsed >= 0) return parsed;
    } catch (e) {
      debugPrint('Gagal hitung anggota via RPC: $e');
    }
    return _visibleMemberCount(roomId);
  }

  static Future<int> _visibleMemberCount(dynamic roomId) async {
    final ids = <String>{};
    for (final table in ['parents', 'child']) {
      try {
        final rows = await _client
            .from(table)
            .select('id_user')
            .eq('id_room', roomId);
        for (final row in List<Map<String, dynamic>>.from(rows)) {
          final id = row['id_user']?.toString();
          if (id != null) ids.add(id);
        }
      } catch (e) {
        debugPrint('Gagal hitung anggota dari $table: $e');
      }
    }
    return ids.length;
  }

  static Future<Map<String, String>> memberNames(dynamic roomId) async {
    final names = <String, String>{};
    if (roomId == null) return names;
    for (final table in ['parents', 'child']) {
      final rows = await _client
          .from(table)
          .select('id_user, nama')
          .eq('id_room', roomId);
      for (final row in List<Map<String, dynamic>>.from(rows)) {
        final id = row['id_user']?.toString();
        if (id != null) names[id] = row['nama'] as String? ?? 'User';
      }
    }
    return names;
  }
}
