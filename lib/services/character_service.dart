import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'character_avatar_resolver.dart';
import 'character_catalog.dart';

class CharacterService {
  CharacterService._();

  static final CharacterService instance = CharacterService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<CharacterLook> loadLook(CharacterCatalog catalog) async {
    final source = await loadAvatarSource(
      photoUrl: null,
      catalog: catalog,
    );
    return source.look ?? catalog.defaultLook();
  }

  Future<CharacterAvatarSource> loadAvatarSource({
    required String? photoUrl,
    required CharacterCatalog catalog,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return CharacterAvatarSource.resolve(
        rawPakaian: null,
        photoUrl: photoUrl,
        catalog: catalog,
      );
    }

    try {
      final rows = await _client
          .from('karakter')
          .select('pakaian')
          .eq('id_user', user.id)
          .limit(1);
      final raw = rows.isEmpty ? null : rows.first['pakaian'] as String?;
      return CharacterAvatarSource.resolve(
        rawPakaian: raw,
        photoUrl: photoUrl,
        catalog: catalog,
      );
    } catch (error) {
      debugPrint('Gagal memuat karakter: $error');
      return CharacterAvatarSource.resolve(
        rawPakaian: null,
        photoUrl: photoUrl,
        catalog: catalog,
      );
    }
  }

  Future<bool> saveLook(CharacterLook look) async {
    final user = _client.auth.currentUser;
    if (user == null) return false;

    final raw = look.toRaw();
    try {
      final existing = await _client
          .from('karakter')
          .select('id_user')
          .eq('id_user', user.id)
          .limit(1);
      if (existing.isEmpty) {
        await _client.from('karakter').insert(<String, dynamic>{
          'id_user': user.id,
          'pakaian': raw,
        });
      } else {
        await _client
            .from('karakter')
            .update(<String, dynamic>{'pakaian': raw})
            .eq('id_user', user.id);
      }
      return true;
    } catch (error) {
      debugPrint('Gagal menyimpan karakter: $error');
      return false;
    }
  }
}
