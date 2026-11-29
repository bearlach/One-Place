import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'character_catalog.dart';

class CharacterService {
  CharacterService._();

  static final CharacterService instance = CharacterService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<CharacterLook> loadLook(CharacterCatalog catalog) async {
    final user = _client.auth.currentUser;
    if (user == null) return catalog.defaultLook();

    try {
      final rows = await _client
          .from('karakter')
          .select('pakaian')
          .eq('id_user', user.id)
          .limit(1);
      if (rows.isEmpty) return catalog.defaultLook();
      final raw = rows.first['pakaian'] as String?;
      return CharacterLook.tryParse(raw, catalog) ?? catalog.defaultLook();
    } catch (error) {
      debugPrint('Gagal memuat karakter: $error');
      return catalog.defaultLook();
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
