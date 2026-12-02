import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RoomFeatureService {
  RoomFeatureService._();

  static SupabaseClient get _client => Supabase.instance.client;
  static final Map<String, Set<String>> _cache = <String, Set<String>>{};
  static final Map<String, Set<String>> _fallback = <String, Set<String>>{};
  static final Map<String, Future<Set<String>>> _pending =
      <String, Future<Set<String>>>{};

  static String _roomKey(dynamic roomId) => roomId?.toString().trim() ?? '';

  /// Menyimpan fitur berdasarkan paket room (plus/family). Dipakai kalau
  /// RPC `oneplace_room_features` gagal atau terlalu lambat, sehingga user
  /// yang sudah membayar tetap bisa membuka fitur premiumnya.
  /// Fitur ini juga akan disimpan ke tabel family_room features column
  /// agar tetap tersedia setelah refresh room.
  static Future<void> setFallback(dynamic roomId, Iterable<String> keys) async {
    final key = _roomKey(roomId);
    if (key.isEmpty) return;
    final set = keys.where((item) => item.trim().isNotEmpty).toSet();
    _fallback[key] = set;
    // Update cache agar fitur langsung terlihat di UI
    _cache[key] = set;
    // Simpan fitur ke tabel family_room agar persist setelah refresh
    try {
      final result = await _client
          .from('family_room')
          .update({'features': set.toList().cast<String>})
          .eq('id_room', roomId.toString());
      if (result.length == 1) {
        // Refresh cache dari database setelah update sukses
        await refresh(roomId);
      }
    } catch (e) {
      debugPrint('Gagal menyimpan fitur ke family_room: $e');
    }
  }

  static Set<String> cached(dynamic roomId) =>
      Set<String>.unmodifiable(_cache[_roomKey(roomId)] ?? const <String>{});

  static Future<Set<String>> refresh(dynamic roomId) {
    final key = _roomKey(roomId);
    if (key.isEmpty) return Future<Set<String>>.value(<String>{});

    final pending = _pending[key];
    if (pending != null) return pending;

    final future = _load(roomId).whenComplete(() => _pending.remove(key));
    _pending[key] = future;
    return future;
  }

  static Future<Set<String>> refreshAfterPayment(dynamic roomId) =>
      refresh(roomId);

  static Future<bool> isOpen(dynamic roomId, String featureKey) async {
    final key = _roomKey(roomId);
    if (key.isEmpty || featureKey.trim().isEmpty) return false;
    if (!_cache.containsKey(key)) await refresh(roomId);
    return _cache[key]?.contains(featureKey) ?? false;
  }

  static bool isOpenCached(dynamic roomId, String featureKey) =>
      cached(roomId).contains(featureKey);

  static Future<Set<String>> _load(dynamic roomId) async {
    final key = _roomKey(roomId);
    try {
      final result = await _client.rpc<dynamic>(
        'oneplace_room_features',
        params: {'p_room_id': roomId.toString()},
      );
      final keys = _parseKeys(result);
      _cache[key] = keys;
      return keys;
    } catch (e) {
      debugPrint('Gagal memuat fitur ruang via RPC: $e');
      final fallback = _fallback[key];
      if (fallback != null) {
        _cache[key] = fallback;
        return fallback;
      }
      return cached(roomId);
    }
  }

  static Set<String> _parseKeys(dynamic value) {
    final source = <dynamic>[];
    if (value is List) {
      source.addAll(value);
    } else if (value is String && value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is List) {
          source.addAll(decoded);
        }
      } catch (_) {
        source.addAll(value.split(','));
      }
    }

    return source
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .toSet();
  }

  static bool isAccessDenied(Object error) {
    if (error is PostgrestException && error.code == '42501') return true;
    if (error is StorageException &&
        (error.statusCode == '403' || error.statusCode == '401')) {
      return true;
    }
    final text = error.toString().toLowerCase();
    return text.contains('42501') ||
        text.contains('permission denied') ||
        text.contains('unauthorized') ||
        text.contains('forbidden') ||
        text.contains('row level security') ||
        text.contains('row-level security') ||
        (text.contains('akses') && text.contains('ditolak'));
  }

  static String accessDeniedMessage(String featureLabel) =>
      'feature_locked.access_denied'.tr(namedArgs: {'feature': featureLabel});
}
