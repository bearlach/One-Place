import 'dart:convert';

import 'package:flutter/services.dart';

class CharacterBase {
  const CharacterBase({
    required this.id,
    required this.names,
    required this.image,
  });

  final String id;
  final Map<String, String> names;
  final String image;

  String label(String localeCode) =>
      names[localeCode] ?? names['en'] ?? names['id'] ?? id;
}

class CharacterItem {
  const CharacterItem({
    required this.id,
    required this.slot,
    required this.names,
    required this.image,
    required this.z,
    required this.dx,
    required this.dy,
    required this.scale,
  });

  final String id;
  final String slot;
  final Map<String, String> names;
  final String image;
  final int z;
  final double dx;
  final double dy;
  final double scale;

  String label(String localeCode) =>
      names[localeCode] ?? names['en'] ?? names['id'] ?? id;
}

class CharacterLook {
  const CharacterLook({
    required this.base,
    required this.items,
  });

  final String base;
  final Map<String, String> items;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'base': base,
        'items': Map<String, String>.from(items),
      };

  String toRaw() => jsonEncode(toJson());

  static Map<String, String> normalize(
    CharacterCatalog catalog,
    Map<String, String> source,
  ) {
    final outfitId = source['outfit'];
    final hasOutfit =
        outfitId != null && catalog.item(outfitId)?.slot == 'outfit';
    final result = <String, String>{};

    for (final slot in catalog.slots) {
      if (hasOutfit && (slot == 'top' || slot == 'bottom')) continue;
      final id = source[slot];
      if (id == null) continue;
      final item = catalog.item(id);
      if (item == null || item.slot != slot) continue;
      result[slot] = id;
    }
    if (hasOutfit) result['outfit'] = outfitId!;
    return result;
  }

  CharacterLook withBase(String baseId) => CharacterLook(
        base: baseId,
        items: Map<String, String>.from(items),
      );

  CharacterLook toggled(CharacterCatalog catalog, CharacterItem item) {
    final next = Map<String, String>.from(items);
    if (next[item.slot] == item.id) {
      next.remove(item.slot);
    } else {
      next[item.slot] = item.id;
    }
    return CharacterLook(
      base: base,
      items: normalize(catalog, next),
    );
  }

  static CharacterLook? tryParse(String? raw, CharacterCatalog catalog) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (!trimmed.startsWith('{')) return null;

    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map<String, dynamic>) return null;

      final baseId = decoded['base'] as String?;
      final base = baseId != null ? catalog.base(baseId) : null;
      final rawItems = decoded['items'];
      final parsed = <String, String>{};

      if (rawItems is Map<String, dynamic>) {
        for (final entry in rawItems.entries) {
          if (entry.value is String) parsed[entry.key] = entry.value as String;
        }
      }

      return CharacterLook(
        base: base?.id ?? catalog.defaultBaseId,
        items: normalize(catalog, parsed),
      );
    } catch (_) {
      return null;
    }
  }
}

class CharacterCatalog {
  CharacterCatalog({
    required this.defaultBaseId,
    required this.bases,
    required this.items,
    required this.slots,
    required this.canvasWidth,
    required this.canvasHeight,
  });

  final String defaultBaseId;
  final List<CharacterBase> bases;
  final List<CharacterItem> items;
  final List<String> slots;
  final double canvasWidth;
  final double canvasHeight;

  static CharacterCatalog? _cached;

  static Future<CharacterCatalog> load() async {
    final cached = _cached;
    if (cached != null) return cached;

    final raw = await rootBundle.loadString('assets/characters/catalog.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;

    final canvas = decoded['canvas'] as Map<String, dynamic>?;
    final bases = decoded['bases'] as List<dynamic>? ?? <dynamic>[];
    final items = decoded['items'] as List<dynamic>? ?? <dynamic>[];
    final slots = decoded['slots'] as List<dynamic>? ?? <dynamic>[];

    final parsedBases = bases
        .whereType<Map<String, dynamic>>()
        .map(
          (entry) => CharacterBase(
            id: entry['id'] as String,
            names: _parseNames(entry['names']),
            image: entry['image'] as String,
          ),
        )
        .toList();

    final parsedItems = items
        .whereType<Map<String, dynamic>>()
        .map(
          (entry) => CharacterItem(
            id: entry['id'] as String,
            slot: entry['slot'] as String,
            names: _parseNames(entry['names']),
            image: entry['image'] as String,
            z: (entry['z'] as num?)?.toInt() ?? 0,
            dx: (entry['dx'] as num?)?.toDouble() ?? 0,
            dy: (entry['dy'] as num?)?.toDouble() ?? 0,
            scale: (entry['scale'] as num?)?.toDouble() ?? 1,
          ),
        )
        .toList();

    final catalog = CharacterCatalog(
      defaultBaseId: decoded['defaultBase'] as String? ?? 'base_01',
      bases: parsedBases,
      items: parsedItems,
      slots: slots.whereType<String>().toList(),
      canvasWidth: (canvas?['width'] as num?)?.toDouble() ?? 1024,
      canvasHeight: (canvas?['height'] as num?)?.toDouble() ?? 1024,
    );
    _cached = catalog;
    return catalog;
  }

  static Map<String, String> _parseNames(dynamic value) {
    if (value is! Map<String, dynamic>) return <String, String>{};
    return value.map(
      (key, value) => MapEntry<String, String>(
        key,
        value is String ? value : key,
      ),
    );
  }

  CharacterBase? base(String id) {
    for (final entry in bases) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  CharacterItem? item(String id) {
    for (final entry in items) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  List<CharacterItem> itemsForSlot(String slot) =>
      items.where((entry) => entry.slot == slot).toList();

  List<CharacterItem> stackFor(Map<String, String> equipped) {
    final ids = equipped.values.toSet();
    final layers = items.where((entry) => ids.contains(entry.id)).toList();
    layers.sort((a, b) => a.z.compareTo(b.z));
    return layers;
  }

  CharacterLook defaultLook() => CharacterLook(
        base: base(defaultBaseId)?.id ?? defaultBaseId,
        items: const <String, String>{},
      );

  String slotLabel(String slot, String localeCode) {
    switch (slot) {
      case 'top':
        return localeCode == 'id' ? 'Atasan' : 'Top';
      case 'bottom':
        return localeCode == 'id' ? 'Bawahan' : 'Bottom';
      case 'outfit':
        return localeCode == 'id' ? 'Setelan' : 'Outfit';
      case 'shoes':
        return localeCode == 'id' ? 'Sepatu' : 'Shoes';
      case 'glasses':
        return localeCode == 'id' ? 'Kacamata' : 'Glasses';
      case 'hat':
        return localeCode == 'id' ? 'Topi' : 'Hat';
      case 'base':
        return localeCode == 'id' ? 'Karakter' : 'Character';
      default:
        return slot;
    }
  }
}
