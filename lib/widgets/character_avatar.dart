import 'package:flutter/material.dart';

import '../services/character_catalog.dart';

class CharacterAvatar extends StatelessWidget {
  const CharacterAvatar({
    super.key,
    required this.baseId,
    required this.equippedItems,
    required this.catalog,
    this.size = 64,
    this.fit = BoxFit.contain,
  });

  final String baseId;
  final Map<String, String> equippedItems;
  final CharacterCatalog catalog;
  final double size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final unitX = size / catalog.canvasWidth;
    final unitY = size / catalog.canvasHeight;
    final selectedBase = catalog.base(baseId) ?? catalog.base(catalog.defaultBaseId);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.antiAlias,
        children: <Widget>[
          if (selectedBase != null)
            _layer(
              path: selectedBase.image,
              dx: 0,
              dy: 0,
              scale: 1,
              unitX: unitX,
              unitY: unitY,
            ),
          ...catalog.stackFor(CharacterLook.normalize(catalog, equippedItems)).map(
                (item) => _layer(
                  path: item.image,
                  dx: item.dx,
                  dy: item.dy,
                  scale: item.scale,
                  unitX: unitX,
                  unitY: unitY,
                ),
              ),
        ],
      ),
    );
  }

  Widget _layer({
    required String path,
    required double dx,
    required double dy,
    required double scale,
    required double unitX,
    required double unitY,
  }) {
    return Positioned.fill(
      child: Transform.translate(
        offset: Offset(dx * unitX, dy * unitY),
        child: Transform.scale(
          scale: scale,
          child: Image.asset(
            path,
            fit: fit,
            errorBuilder: (context, error, stackTrace) =>
                const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}
