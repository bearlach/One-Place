import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'oneplace_session.dart';
import 'room_feature_catalog.dart';

SupabaseClient get _supabase => Supabase.instance.client;

class PremiumPlan {
  final String code;
  final String nama;
  final int maxMembers;
  final int price;
  final int durationMonths;
  final List<String> fitur;
  final List<String> featureKeys;

  const PremiumPlan({
    required this.code,
    required this.nama,
    required this.maxMembers,
    required this.price,
    required this.durationMonths,
    this.fitur = const [],
    this.featureKeys = const [],
  });

  factory PremiumPlan.fromRow(Map<String, dynamic> row) {
    return PremiumPlan(
      code: row['code']?.toString() ?? '',
      nama:
          row['nama']?.toString() ?? row['code']?.toString() ?? 'Paket Premium',
      maxMembers: _parseInt(row['max_members']),
      price: _parseInt(row['price']),
      durationMonths: _parseInt(row['duration_months']),
      fitur: _parseFitur(row['fitur']),
      featureKeys: _parseFitur(row['feature_keys']),
    );
  }

  static int _parseInt(dynamic value) {
    if (value is num) return value.round();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static List<String> _parseFitur(dynamic value) {
    if (value == null) return const [];
    if (value is List) {
      return value.map((item) => item.toString()).toList();
    }
    if (value is String && value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is List) {
          return decoded.map((item) => item.toString()).toList();
        }
      } catch (_) {}
    }
    return const [];
  }

  bool _matchesFeature(String value, List<String> aliases) {
    final normalized = value.trim().toLowerCase();
    return aliases.any(
      (alias) => normalized == alias || normalized.contains(alias),
    );
  }

  bool _hasFeature(String key, List<String> aliases) {
    if (featureKeys.any((item) => item.trim().toLowerCase() == key)) {
      return true;
    }
    return fitur.any((feature) => _matchesFeature(feature, aliases));
  }

  bool get hasMealPlanner => _hasFeature(
    RoomFeatureCatalog.mealPlannerId,
    const [RoomFeatureCatalog.mealPlannerId, 'meal planner'],
  );

  bool get hasGallery => _hasFeature(
    RoomFeatureCatalog.galleryId,
    const [RoomFeatureCatalog.galleryId, 'galeri'],
  );

  bool get highlightsFamily =>
      (hasMealPlanner && hasGallery) ||
      code.trim().toLowerCase().contains('family');

  bool isFamilyDiffFeature(String feature) =>
      highlightsFamily &&
      _matchesFeature(feature, const [
        RoomFeatureCatalog.mealPlannerId,
        'meal planner',
        RoomFeatureCatalog.galleryId,
        'galeri',
      ]);

  String displayFeature(String feature) {
    switch (feature.trim().toLowerCase()) {
      case RoomFeatureCatalog.locationId:
        return 'feature.family_location'.tr();
      case RoomFeatureCatalog.characterId:
        return 'home.feature_character'.tr();
      case RoomFeatureCatalog.chatMediaFeatureKey:
        return 'chat.premium_feature'.tr();
      case RoomFeatureCatalog.mealPlannerId:
        return 'home.feature_meal_planner'.tr();
      case RoomFeatureCatalog.galleryId:
        return 'gallery_family'.tr();
      default:
        return feature;
    }
  }
}

Future<List<PremiumPlan>> ambilPaketPremiumAktif() async {
  try {
    final rows = await _supabase
        .from('premium_plans')
        .select()
        .eq('aktif', true)
        .order('price', ascending: true);

    return List<Map<String, dynamic>>.from(
      rows,
    ).map(PremiumPlan.fromRow).where((plan) => plan.code.isNotEmpty).toList();
  } catch (e) {
    debugPrint('Gagal memuat paket premium: $e');
    rethrow;
  }
}

Future<String?> ambilNamaPaketPremium(String code) async {
  if (code.trim().isEmpty) return null;

  try {
    final row = await _supabase
        .from('premium_plans')
        .select('nama')
        .eq('code', code.trim())
        .maybeSingle();
    return row?['nama']?.toString();
  } catch (e) {
    debugPrint('Gagal memuat nama paket premium: $e');
    return null;
  }
}

enum AlasanGagalTransaksi { bukanAdmin, sudahPremium, lain }

class BuatTransaksiException implements Exception {
  final AlasanGagalTransaksi alasan;
  final int? status;

  const BuatTransaksiException(this.alasan, {this.status});
}

String pesanErrorStatusServer(int? status) {
  switch (status) {
    case 400:
      return 'error.bad_request'.tr();
    case 403:
      return 'error.forbidden'.tr();
    case 404:
      return 'error.not_found'.tr();
    case 409:
      return 'error.conflict'.tr();
    case 502:
      return 'error.bad_gateway'.tr();
    default:
      return 'error.generic'.tr();
  }
}

String pesanBuatTransaksi(BuatTransaksiException exception) {
  switch (exception.status) {
    case 400:
      return 'error.bad_request'.tr();
    case 403:
      return 'premium.only_admin'.tr();
    case 404:
      return 'error.not_found'.tr();
    case 409:
      return 'premium.already_premium'.tr();
    case 502:
      return 'error.bad_gateway'.tr();
  }
  switch (exception.alasan) {
    case AlasanGagalTransaksi.bukanAdmin:
      return 'premium.only_admin'.tr();
    case AlasanGagalTransaksi.sudahPremium:
      return 'premium.already_premium'.tr();
    case AlasanGagalTransaksi.lain:
      return 'premium.payment_create_failed'.tr();
  }
}

Future<String?> buatTransaksi({
  required String roomId,
  required String planCode,
}) async {
  final idRoom = roomId.trim();
  final kodePaket = planCode.trim();
  if (idRoom.isEmpty || kodePaket.isEmpty) {
    debugPrint('room_id/plan_code kosong, transaksi dibatalkan');
    return null;
  }

  try {
    final response = await _supabase.functions.invoke(
      'create-transaction',
      body: {'room_id': idRoom, 'plan_code': kodePaket},
    );

    if (response.status == 400) {
      throw const BuatTransaksiException(
        AlasanGagalTransaksi.lain,
        status: 400,
      );
    }
    if (response.status == 403) {
      throw const BuatTransaksiException(
        AlasanGagalTransaksi.bukanAdmin,
        status: 403,
      );
    }
    if (response.status == 404) {
      throw const BuatTransaksiException(
        AlasanGagalTransaksi.lain,
        status: 404,
      );
    }
    if (response.status == 409) {
      throw const BuatTransaksiException(
        AlasanGagalTransaksi.sudahPremium,
        status: 409,
      );
    }
    if (response.status == 502) {
      throw const BuatTransaksiException(
        AlasanGagalTransaksi.lain,
        status: 502,
      );
    }

    if (response.status < 200 || response.status >= 300) {
      debugPrint('Gagal membuat transaksi, status: ${response.status}');
      return null;
    }

    final data = response.data;
    if (data is! Map) {
      debugPrint('Respons create-transaction tidak valid: $data');
      return null;
    }

    final redirectUrl = data['redirect_url']?.toString().trim();
    if (redirectUrl == null || redirectUrl.isEmpty) {
      debugPrint('redirect_url tidak ditemukan: $data');
      return null;
    }

    return redirectUrl;
  } on BuatTransaksiException {
    rethrow;
  } on FunctionsHttpException catch (e) {
    if (e.status == 400 ||
        e.status == 403 ||
        e.status == 404 ||
        e.status == 409 ||
        e.status == 502) {
      final alasan = e.status == 403
          ? AlasanGagalTransaksi.bukanAdmin
          : e.status == 409
          ? AlasanGagalTransaksi.sudahPremium
          : AlasanGagalTransaksi.lain;
      throw BuatTransaksiException(alasan, status: e.status);
    }
    debugPrint(
      'Gagal membuat transaksi, status: ${e.status} (${pesanErrorStatusServer(e.status)})',
    );
    return null;
  } catch (e) {
    debugPrint('Error buatTransaksi: $e');
    return null;
  }
}

enum AlasanGagalBatalTransaksi {
  tidakDitemukan,
  sudahTidakPending,
  midtransDitolak,
  lain,
}

class BatalTransaksiException implements Exception {
  final AlasanGagalBatalTransaksi alasan;
  final int? status;

  const BatalTransaksiException(this.alasan, {this.status});
}

String pesanBatalTransaksi(BatalTransaksiException exception) {
  switch (exception.status) {
    case 400:
      return 'error.bad_request'.tr();
    case 403:
      return 'error.forbidden'.tr();
    case 404:
      return 'premium.order_not_found'.tr();
    case 409:
      return 'premium.order_no_longer_pending'.tr();
    case 502:
      return 'premium.cancel_rejected'.tr();
  }
  switch (exception.alasan) {
    case AlasanGagalBatalTransaksi.tidakDitemukan:
      return 'premium.order_not_found'.tr();
    case AlasanGagalBatalTransaksi.sudahTidakPending:
      return 'premium.order_no_longer_pending'.tr();
    case AlasanGagalBatalTransaksi.midtransDitolak:
      return 'premium.cancel_rejected'.tr();
    case AlasanGagalBatalTransaksi.lain:
      return 'premium.cancel_failed'.tr();
  }
}

Future<bool> batalkanTransaksi(String orderId) async {
  final idPesanan = orderId.trim();
  if (idPesanan.isEmpty) return false;

  Never lemparBerdasarkanStatus(int? status) {
    if (status == 404) {
      throw BatalTransaksiException(
        AlasanGagalBatalTransaksi.tidakDitemukan,
        status: status,
      );
    }
    if (status == 409) {
      throw BatalTransaksiException(
        AlasanGagalBatalTransaksi.sudahTidakPending,
        status: status,
      );
    }
    if (status == 502) {
      throw BatalTransaksiException(
        AlasanGagalBatalTransaksi.midtransDitolak,
        status: status,
      );
    }
    throw BatalTransaksiException(
      AlasanGagalBatalTransaksi.lain,
      status: status,
    );
  }

  try {
    final response = await _supabase.functions.invoke(
      'cancel-transaction',
      body: {'order_id': idPesanan},
    );

    if (response.status < 200 || response.status >= 300) {
      lemparBerdasarkanStatus(response.status);
    }

    final data = response.data;
    if (data is Map && data['ok'] == false) {
      throw const BatalTransaksiException(AlasanGagalBatalTransaksi.lain);
    }

    return true;
  } on BatalTransaksiException {
    rethrow;
  } on FunctionsHttpException catch (e) {
    debugPrint(
      'Gagal membatalkan transaksi, status: ${e.status} (${pesanErrorStatusServer(e.status)})',
    );
    lemparBerdasarkanStatus(e.status);
  } catch (e) {
    debugPrint('Error batalkanTransaksi: $e');
    throw const BatalTransaksiException(AlasanGagalBatalTransaksi.lain);
  }
}

Future<List<Map<String, dynamic>>> _transaksiUserUntukRuang(
  dynamic roomId, {
  String? status,
}) async {
  final userId = _supabase.auth.currentUser?.id;
  final idRuang = roomId?.toString().trim() ?? '';
  if (userId == null || idRuang.isEmpty) return const [];

  for (final kolom in ['room_id', 'id_room']) {
    try {
      final query = _supabase
          .from('transactions')
          .select('order_id, status, created_at')
          .eq('user_id', userId)
          .eq(kolom, idRuang);
      final filtered = status == null ? query : query.eq('status', status);
      final rows = await filtered
          .order('created_at', ascending: false)
          .limit(1);
      return List<Map<String, dynamic>>.from(rows);
    } catch (e) {
      debugPrint('Gagal query transaksi via $kolom: $e');
    }
  }

  return const [];
}

Future<String?> ambilOrderIdPendingTransaksi(dynamic roomId) async {
  final rows = await _transaksiUserUntukRuang(roomId, status: 'pending');
  if (rows.isEmpty) return null;

  final orderId = rows.first['order_id']?.toString().trim();
  return orderId == null || orderId.isEmpty ? null : orderId;
}

Future<bool> cekRuangPremiumAktif(dynamic roomId) async {
  if (roomId == null) return false;

  try {
    final row = await _supabase
        .from('family_room')
        .select('is_premium, premium_expires_at')
        .eq('id_room', roomId.toString())
        .maybeSingle();

    return row != null && OnePlaceSession.premiumAktifFromRow(row);
  } catch (e) {
    debugPrint('Gagal cek status premium ruang: $e');
    return false;
  }
}

Future<bool> tungguRuangPremiumAktif(
  dynamic roomId, {
  int attempts = 5,
  Duration delay = const Duration(seconds: 2),
  void Function(int attempt)? onPending,
}) async {
  for (var attempt = 0; attempt < attempts; attempt++) {
    if (await cekRuangPremiumAktif(roomId)) return true;

    onPending?.call(attempt);
    if (attempt < attempts - 1) await Future.delayed(delay);
  }
  return false;
}

bool statusPembayaranLunas(String? status) {
  switch (status?.toLowerCase()) {
    case 'paid':
    case 'settlement':
    case 'success':
    case 'capture':
      return true;
    default:
      return false;
  }
}

String statusPembayaranLabel(String? status) {
  switch (status?.toLowerCase()) {
    case 'paid':
    case 'settlement':
    case 'success':
    case 'capture':
      return 'Pembayaran berhasil';
    case 'pending':
      return 'Menunggu pembayaran';
    case 'failed':
    case 'expire':
    case 'cancel':
    case 'deny':
      return 'Pembayaran gagal';
    default:
      return 'Status belum tersedia';
  }
}

IconData statusPembayaranIcon(String? status) {
  if (statusPembayaranLunas(status)) return Icons.check_circle_outline_rounded;
  if (status?.toLowerCase() == 'pending') return Icons.hourglass_top_rounded;
  return Icons.error_outline_rounded;
}

Color statusPembayaranWarna(String? status) {
  if (statusPembayaranLunas(status)) return Colors.green.shade700;
  if (status?.toLowerCase() == 'pending') return Colors.orange.shade700;
  return Colors.red.shade700;
}

Future<String?> ambilStatusTransaksiTerakhir() async {
  final userId = _supabase.auth.currentUser?.id;
  if (userId == null) {
    debugPrint('Tidak bisa cek status transaksi: user belum login');
    return null;
  }

  try {
    final rows = await _supabase
        .from('transactions')
        .select('order_id, status, created_at')
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(1);

    return rows.isEmpty ? null : rows.first['status']?.toString();
  } catch (e) {
    debugPrint('Gagal cek status pakai created_at: $e');
  }

  try {
    final rows = await _supabase
        .from('transactions')
        .select('order_id, status')
        .eq('user_id', userId)
        .order('order_id', ascending: false)
        .limit(1);

    return rows.isEmpty ? null : rows.first['status']?.toString();
  } catch (e) {
    debugPrint('Gagal cek status transaksi: $e');
    return null;
  }
}
