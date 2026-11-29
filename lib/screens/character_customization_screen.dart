import 'dart:async';

import '../services/character_catalog.dart';
import '../services/character_service.dart';
import '../theme/app_theme.dart';
import '../widgets/character_avatar.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class CharacterCustomizationScreen extends StatefulWidget {
  const CharacterCustomizationScreen({super.key});

  @override
  State<CharacterCustomizationScreen> createState() =>
      _CharacterCustomizationScreenState();
}

class _CharacterCustomizationScreenState
    extends State<CharacterCustomizationScreen> {
  CharacterCatalog? _catalog;
  CharacterLook _look = const CharacterLook(
    base: 'base_01',
    items: <String, String>{},
  );
  bool _isLoading = true;
  bool _isSaving = false;
  bool _dirty = false;
  String _tab = 'top';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final catalog = await CharacterCatalog.load();
      final look = await CharacterService.instance.loadLook(catalog);
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _look = look;
        _isLoading = false;
      });
      unawaited(_precache(catalog));
    } catch (error) {
      debugPrint('Gagal membuka kustomisasi karakter: $error');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _precache(CharacterCatalog catalog) async {
    final paths = <String>{
      for (final base in catalog.bases) base.image,
      for (final item in catalog.items) item.image,
    };
    for (final path in paths) {
      if (!mounted) return;
      try {
        await precacheImage(AssetImage(path), context);
      } catch (_) {
        debugPrint('Gagal precache aset karakter: $path');
      }
    }
  }

  String _slotLabel(String slot) {
    switch (slot) {
      case 'base':
        return 'character.base'.tr();
      case 'top':
        return 'character.top'.tr();
      case 'bottom':
        return 'character.bottom'.tr();
      case 'outfit':
        return 'character.outfit'.tr();
      case 'shoes':
        return 'character.shoes'.tr();
      case 'glasses':
        return 'character.glasses'.tr();
      case 'hat':
        return 'character.hat'.tr();
      default:
        return slot;
    }
  }

  void _selectBase(CharacterBase base) {
    setState(() {
      _look = _look.withBase(base.id);
      _dirty = true;
    });
  }

  void _toggleItem(CharacterItem item) {
    final catalog = _catalog;
    if (catalog == null) return;
    setState(() {
      _look = _look.toggled(catalog, item);
      _dirty = true;
    });
  }

  Future<void> _save() async {
    final catalog = _catalog;
    if (catalog == null || _isSaving) return;
    setState(() => _isSaving = true);
    final ok = await CharacterService.instance.saveLook(_look);
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      if (ok) _dirty = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'character.saved'.tr() : 'character.save_failed'.tr(),
        ),
      ),
    );
  }

  Future<void> _reset() async {
    final catalog = _catalog;
    if (catalog == null || _isSaving) return;
    setState(() => _isSaving = true);
    final defaultLook = catalog.defaultLook();
    final ok = await CharacterService.instance.saveLook(defaultLook);
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      if (ok) {
        _look = defaultLook;
        _dirty = false;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? 'character.reset_done'.tr() : 'character.reset_failed'.tr(),
        ),
      ),
    );
  }

  String _summary(CharacterCatalog catalog) {
    final localeCode = context.locale.languageCode;
    final labels = <String>[
      catalog.base(_look.base)?.label(localeCode) ?? catalog.defaultBaseId,
      for (final item in catalog.stackFor(_look.items))
        item.label(localeCode),
    ];
    return labels.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accent;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        foregroundColor: AppColors.brown,
        elevation: 0,
        title: Text(
          'character.customize'.tr(),
          style: GoogleFonts.kanit(
            fontWeight: FontWeight.w600,
            color: AppColors.brown,
          ),
        ),
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const CircularProgressIndicator(color: AppColors.brown),
                  const SizedBox(height: 12),
                  Text(
                    'character.loading'.tr(),
                    style: GoogleFonts.kanit(color: AppColors.textSecondary),
                  ),
                ],
              ),
            )
          : _catalog == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'character.load_failed'.tr(),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.kanit(color: AppColors.textSecondary),
                    ),
                  ),
                )
              : _buildBody(_catalog!, accent),
    );
  }

  Widget _buildBody(CharacterCatalog catalog, Color accent) {
    final localeCode = context.locale.languageCode;
    final tabs = <String>['base', ...catalog.slots];
    final isBaseTab = _tab == 'base';
    final selectedItems = isBaseTab
        ? <dynamic>[]
        : catalog.itemsForSlot(_tab);

    return Column(
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    children: <Widget>[
                      Text(
                        'character.preview'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.brown,
                        ),
                      ),
                      const SizedBox(height: 8),
                      AspectRatio(
                        aspectRatio: 200 / 260,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.offWhite,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Center(
                            child: CharacterAvatar(
                              baseId: _look.base,
                              equippedItems: _look.items,
                              catalog: catalog,
                              size: 220,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${'character.selected'.tr()}: ${_summary(catalog)}',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.kanit(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final tab in tabs)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(_slotLabel(tab)),
                            selected: _tab == tab,
                            selectedColor: accent.withValues(alpha: 0.35),
                            backgroundColor: AppColors.surface,
                            side: BorderSide(color: AppColors.divider),
                            onSelected: (_) {
                              setState(() => _tab = tab);
                            },
                            labelStyle: GoogleFonts.kanit(
                              fontSize: 12,
                              color: AppColors.brown,
                              fontWeight: _tab == tab
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  isBaseTab
                      ? 'character.tap_to_select'.tr()
                      : 'character.tap_to_remove'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 11,
                    color: AppColors.textHint,
                  ),
                ),
                const SizedBox(height: 8),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.78,
                  ),
                  itemCount:
                      isBaseTab ? catalog.bases.length : selectedItems.length,
                  itemBuilder: (context, index) {
                    if (isBaseTab) {
                      final base = catalog.bases[index];
                      return _optionCard(
                        label: base.label(localeCode),
                        selected: _look.base == base.id,
                        preview: CharacterAvatar(
                          baseId: base.id,
                          equippedItems: const <String, String>{},
                          catalog: catalog,
                          size: 72,
                        ),
                        onTap: () => _selectBase(base),
                      );
                    }
                    final item = selectedItems[index] as CharacterItem;
                    return _optionCard(
                      label: item.label(localeCode),
                      selected: _look.items[item.slot] == item.id,
                      preview: CharacterAvatar(
                        baseId: _look.base,
                        equippedItems: <String, String>{item.slot: item.id},
                        catalog: catalog,
                        size: 72,
                      ),
                      onTap: () => _toggleItem(item),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isSaving ? null : _reset,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: Text('character.reset'.tr()),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.brown,
                    side: BorderSide(color: AppColors.divider),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: GoogleFonts.kanit(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _save,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_rounded, size: 18),
                  label: Text('save'.tr()),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brown,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    textStyle: GoogleFonts.kanit(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _optionCard({
    required String label,
    required bool selected,
    required Widget preview,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accent.withValues(alpha: 0.18)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.brown : AppColors.divider,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Stack(
          children: <Widget>[
            Center(child: preview),
            if (selected)
              const Positioned(
                top: 4,
                right: 4,
                child: Icon(
                  Icons.check_circle_rounded,
                  size: 18,
                  color: AppColors.brown,
                ),
              ),
            Positioned(
              left: 4,
              right: 4,
              bottom: 6,
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.kanit(
                  fontSize: 11,
                  color: AppColors.brown,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
