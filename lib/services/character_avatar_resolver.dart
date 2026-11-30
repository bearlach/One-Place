import 'dart:convert';

import 'character_catalog.dart';

enum CharacterAvatarKind { look, legacyUrl, profilePhoto }

class CharacterAvatarSource {
  const CharacterAvatarSource._({
    required this.kind,
    this.look,
    this.url,
  });

  final CharacterAvatarKind kind;
  final CharacterLook? look;
  final String? url;

  static CharacterAvatarSource resolve({
    required String? rawPakaian,
    required String? photoUrl,
    CharacterCatalog? catalog,
  }) {
    final trimmed = rawPakaian?.trim();
    final fallbackUrl = _cleanUrl(photoUrl);

    if (trimmed != null && trimmed.startsWith('{')) {
      final look = catalog == null ? null : _parseLook(trimmed, catalog);
      if (look != null) {
        return CharacterAvatarSource._(
          kind: CharacterAvatarKind.look,
          look: look,
        );
      }
      return CharacterAvatarSource._(
        kind: CharacterAvatarKind.profilePhoto,
        url: fallbackUrl,
      );
    }

    if (trimmed != null && trimmed.isNotEmpty) {
      return CharacterAvatarSource._(
        kind: CharacterAvatarKind.legacyUrl,
        url: trimmed,
      );
    }

    return CharacterAvatarSource._(
      kind: CharacterAvatarKind.profilePhoto,
      url: fallbackUrl,
    );
  }

  static CharacterLook? _parseLook(String raw, CharacterCatalog catalog) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;

      final baseId = decoded['base'] as String?;
      final rawItems = decoded['items'];
      if (baseId == null || catalog.base(baseId) == null) return null;
      if (rawItems is! Map<String, dynamic>) return null;

      final items = <String, String>{};
      for (final entry in rawItems.entries) {
        if (entry.value is String) items[entry.key] = entry.value as String;
      }

      return CharacterLook(
        base: baseId,
        items: CharacterLook.normalize(catalog, items),
      );
    } catch (_) {
      return null;
    }
  }

  static String? _cleanUrl(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }
}
