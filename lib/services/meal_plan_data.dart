import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'oneplace_session.dart';

class MealPlan {
  final String id;
  final String idRoom;
  final String idParent;
  final DateTime tanggal;
  final String waktuMakan;
  final String? recipeId;
  final String namaMakanan;
  final String? fotoPath;
  final String catatan;

  MealPlan({
    required this.id,
    required this.idRoom,
    required this.idParent,
    required this.tanggal,
    required this.waktuMakan,
    this.recipeId,
    required this.namaMakanan,
    this.fotoPath,
    this.catatan = '',
  });

  factory MealPlan.fromMap(Map<String, dynamic> map) {
    return MealPlan(
      id: map['id'].toString(),
      idRoom: map['id_room'].toString(),
      idParent: map['id_parent'].toString(),
      tanggal: DateTime.tryParse(map['tanggal']?.toString() ?? '') ??
          DateTime.now(),
      waktuMakan: map['waktu_makan'] as String? ?? 'Breakfast',
      recipeId: map['recipe_id']?.toString(),
      namaMakanan: map['nama_makanan'] as String? ?? '',
      fotoPath: map['foto_path'] as String?,
      catatan: map['catatan'] as String? ?? '',
    );
  }
}

class MealPlanRepository {
  static SupabaseClient get _client => Supabase.instance.client;

  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  static Future<List<MealPlan>> load(
    String roomId,
    DateTime from,
    DateTime to,
  ) async {
    final rows = await _client
        .from('meal_plans')
        .select()
        .eq('id_room', roomId)
        .gte('tanggal', dateKey(from))
        .lte('tanggal', dateKey(to))
        .order('tanggal', ascending: true);
    return List<Map<String, dynamic>>.from(rows).map(MealPlan.fromMap).toList();
  }

  static Future<String> uploadPhoto(
    File file,
    String roomId,
    String userId,
  ) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final path = 'meal-plans/$roomId/$userId/$stamp.jpg';
    await _client.storage.from('recipe-photos').upload(
          path,
          file,
          fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
        );
    return path;
  }

  static Future<void> insert({
    required String roomId,
    required String idParent,
    required DateTime tanggal,
    required String waktuMakan,
    String? recipeId,
    required String namaMakanan,
    String? fotoPath,
    required String catatan,
  }) async {
    await _client.from('meal_plans').insert({
      'id_room': roomId,
      'id_parent': idParent,
      'tanggal': dateKey(tanggal),
      'waktu_makan': waktuMakan,
      'recipe_id': recipeId,
      'nama_makanan': namaMakanan,
      'foto_path': fotoPath,
      'catatan': catatan,
    });
  }

  static Future<void> update(
    String id, {
    required DateTime tanggal,
    required String waktuMakan,
    String? recipeId,
    required String namaMakanan,
    String? fotoPath,
    required String catatan,
  }) async {
    await _client.from('meal_plans').update({
      'tanggal': dateKey(tanggal),
      'waktu_makan': waktuMakan,
      'recipe_id': recipeId,
      'nama_makanan': namaMakanan,
      'foto_path': fotoPath,
      'catatan': catatan,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', id);
  }

  static Future<void> delete(String id) async {
    await _client.from('meal_plans').delete().eq('id', id);
  }

  static Future<String> photoUrl(String path) =>
      OnePlaceSession.signedUrl('recipe-photos', path);
}
