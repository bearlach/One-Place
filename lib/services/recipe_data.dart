import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'oneplace_session.dart';

class RecipeIngredient {
  final String nama;
  final String takaran;

  const RecipeIngredient({required this.nama, required this.takaran});

  Map<String, dynamic> toJson() => {'nama': nama, 'takaran': takaran};

  factory RecipeIngredient.fromJson(Map<String, dynamic> json) {
    return RecipeIngredient(
      nama: json['nama'] as String? ?? '',
      takaran: json['takaran'] as String? ?? '',
    );
  }
}

class Recipe {
  final String id;
  final String idRoom;
  final String idUser;
  final String namaMakanan;
  final String? fotoPath;
  final String deskripsi;
  final List<RecipeIngredient> ingredients;
  final List<String> steps;
  final String? waktuMasak;
  final int? porsi;
  final String kategori;
  final DateTime? createdAt;

  Recipe({
    required this.id,
    required this.idRoom,
    required this.idUser,
    required this.namaMakanan,
    this.fotoPath,
    this.deskripsi = '',
    this.ingredients = const [],
    this.steps = const [],
    this.waktuMasak,
    this.porsi,
    this.kategori = 'Breakfast',
    this.createdAt,
  });

  factory Recipe.fromMap(Map<String, dynamic> map) {
    final rawIngredients = map['bahan_bahan'];
    final rawSteps = map['langkah_langkah'];
    return Recipe(
      id: map['id'].toString(),
      idRoom: map['id_room'].toString(),
      idUser: map['id_user'].toString(),
      namaMakanan: map['nama_makanan'] as String? ?? 'Resep',
      fotoPath: map['foto_path'] as String?,
      deskripsi: map['deskripsi'] as String? ?? '',
      ingredients: rawIngredients is List
          ? rawIngredients
              .whereType<Map<String, dynamic>>()
              .map(RecipeIngredient.fromJson)
              .toList()
          : const [],
      steps: rawSteps is List
          ? rawSteps.map((e) => e.toString()).toList()
          : const [],
      waktuMasak: map['waktu_memasak'] as String?,
      porsi: map['porsi'] as int?,
      kategori: map['kategori'] as String? ?? 'Breakfast',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
    );
  }
}

class RecipeRepository {
  static const String bucket = 'recipe-photos';
  static const List<String> categories = [
    'Breakfast',
    'Lunch',
    'Dinner',
    'Snack',
    'Dessert',
  ];

  static SupabaseClient get _client => Supabase.instance.client;

  static Future<List<Recipe>> load(String roomId) async {
    final rows = await _client
        .from('recipes')
        .select()
        .eq('id_room', roomId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows).map(Recipe.fromMap).toList();
  }

  static Future<String> uploadPhoto(
    File file,
    String roomId,
    String userId, {
    String prefix = 'recipes',
  }) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final path = '$prefix/$roomId/$userId/$stamp.jpg';
    await _client.storage.from(bucket).upload(
          path,
          file,
          fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
        );
    return path;
  }

  static Future<void> insert({
    required String roomId,
    required String userId,
    required String namaMakanan,
    required String deskripsi,
    required List<RecipeIngredient> ingredients,
    required List<String> steps,
    required String kategori,
    String? waktuMasak,
    int? porsi,
    String? fotoPath,
  }) async {
    await _client.from('recipes').insert({
      'id_room': roomId,
      'id_user': userId,
      'nama_makanan': namaMakanan,
      'deskripsi': deskripsi,
      'bahan_bahan': ingredients.map((e) => e.toJson()).toList(),
      'langkah_langkah': steps,
      'kategori': kategori,
      'waktu_memasak': waktuMasak,
      'porsi': porsi,
      'foto_path': fotoPath,
    });
  }

  static Future<void> update(
    String recipeId, {
    required String namaMakanan,
    required String deskripsi,
    required List<RecipeIngredient> ingredients,
    required List<String> steps,
    required String kategori,
    String? waktuMasak,
    int? porsi,
    String? fotoPath,
  }) async {
    await _client.from('recipes').update({
      'nama_makanan': namaMakanan,
      'deskripsi': deskripsi,
      'bahan_bahan': ingredients.map((e) => e.toJson()).toList(),
      'langkah_langkah': steps,
      'kategori': kategori,
      'waktu_memasak': waktuMasak,
      'porsi': porsi,
      'foto_path': fotoPath,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', recipeId);
  }

  static Future<void> delete(String recipeId) async {
    await _client.from('recipes').delete().eq('id', recipeId);
  }

  static Future<String> photoUrl(String path) =>
      OnePlaceSession.signedUrl(bucket, path);
}
