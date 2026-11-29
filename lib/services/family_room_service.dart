import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'oneplace_session.dart';

enum LeaveRoomStatus { left, notMember }

class LeaveRoomException implements Exception {
  final String message;

  const LeaveRoomException(this.message);

  @override
  String toString() => message;
}

class FamilyRoomService {
  static SupabaseClient get _client => Supabase.instance.client;

  static const String ownerTransferMessage =
      'Kepemilikan ruang keluarga harus dialihkan terlebih dahulu kepada orang tua lain.';

  static Future<int> memberCount(dynamic roomId) =>
      OnePlaceSession.memberCount(roomId);

  static Future<bool> isRoomOwner(dynamic roomId) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || roomId == null) return false;

    final row = await _client
        .from('family_room')
        .select('id_admin')
        .eq('id_room', roomId)
        .maybeSingle();

    return row?['id_admin']?.toString() == userId;
  }

  static Future<List<Map<String, dynamic>>> calonPemilikBaru(
    dynamic roomId,
  ) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return <Map<String, dynamic>>[];

    final rows = await _client
        .from('parents')
        .select('id_user, nama, photo_url')
        .eq('id_room', roomId);

    return List<Map<String, dynamic>>.from(
      rows,
    ).where((row) => row['id_user']?.toString() != userId).toList();
  }

  static Future<void> alihkanKepemilikan({
    required dynamic roomId,
    required String newOwnerId,
  }) async {
    try {
      await _client.rpc<String>(
        'oneplace_transfer_room_owner',
        params: {'p_room_id': roomId.toString(), 'p_new_owner_id': newOwnerId},
      );
    } on PostgrestException catch (e) {
      debugPrint('Gagal mengalihkan kepemilikan room: ${e.message}');
      throw LeaveRoomException(_pesanTransfer(e.message));
    } on LeaveRoomException {
      rethrow;
    } catch (e) {
      debugPrint('Error alihkanKepemilikan: $e');
      throw LeaveRoomException('family.owner.transfer_retry'.tr());
    }
  }

  static Future<LeaveRoomStatus> keluarDariRuang({
    required dynamic roomId,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw LeaveRoomException('family.session_expired'.tr());
    }

    try {
      final result = await _client.rpc<String>(
        'oneplace_leave_room',
        params: {'p_room_id': roomId.toString()},
      );

      if (result == 'not_member') return LeaveRoomStatus.notMember;
      if (result == 'left') return LeaveRoomStatus.left;

      throw LeaveRoomException('Respons keluar room tidak dikenal: $result');
    } on PostgrestException catch (e) {
      debugPrint('Gagal keluar room: ${e.message}');
      throw LeaveRoomException(_pesanKeluar(e.message));
    } on LeaveRoomException {
      rethrow;
    } catch (e) {
      debugPrint('Error keluarDariRuang: $e');
      throw LeaveRoomException('family.leave.retry'.tr());
    }
  }

  static String _pesanKeluar(String message) {
    final lower = message.toLowerCase();
    if (message.contains(ownerTransferMessage)) return ownerTransferMessage;
    if (lower.contains('could not find the function') ||
        lower.contains('oneplace_leave_room')) {
      return 'family.leave.feature_unavailable'.tr();
    }
    if (lower.contains('sesi berakhir') ||
        lower.contains('jwt') ||
        lower.contains('42501')) {
      return 'family.session_expired'.tr();
    }
    return 'family.leave.retry'.tr();
  }

  static String _pesanTransfer(String message) {
    final lower = message.toLowerCase();
    if (message.contains('Hanya pemilik ruang keluarga') ||
        message.contains('Penerima kepemilikan') ||
        message.contains('tidak bisa dialihkan')) {
      return message;
    }
    if (lower.contains('could not find the function') ||
        lower.contains('oneplace_transfer_room_owner')) {
      return 'family.owner.transfer_unavailable'.tr();
    }
    if (lower.contains('sesi berakhir') ||
        lower.contains('jwt') ||
        lower.contains('42501')) {
      return 'family.session_expired'.tr();
    }
    return 'family.owner.transfer_retry'.tr();
  }
}
