import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/meal_plan_data.dart';
import '../services/oneplace_session.dart';
import '../services/recipe_data.dart';
import '../services/room_feature_catalog.dart';
import '../services/room_feature_service.dart';
import '../theme/app_theme.dart';
import '../widgets/feature_locked_screen.dart';
import 'recipes_screen.dart';

String _mealTimeLabel(String mealTime) {
  switch (mealTime) {
    case 'Breakfast':
      return 'meal.breakfast'.tr();
    case 'Lunch':
      return 'meal.lunch'.tr();
    case 'Dinner':
      return 'meal.dinner'.tr();
    case 'Snack':
      return 'meal.snack'.tr();
    default:
      return mealTime;
  }
}

class MealPlannerScreen extends StatefulWidget {
  const MealPlannerScreen({
    super.key,
    required this.roomId,
    required this.roomName,
  });

  final String roomId;
  final String roomName;

  @override
  State<MealPlannerScreen> createState() => _MealPlannerScreenState();
}

class _MealPlannerScreenState extends State<MealPlannerScreen> {
  static Color get brown => AppColors.brown;
  static Color get teal => AppColors.teal;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  static const List<String> _mealTimes = [
    'Breakfast',
    'Lunch',
    'Dinner',
    'Snack',
  ];

  final Map<String, Future<String>> _urlCache = {};

  DateTime _weekStart = _mondayOf(DateTime.now());
  int _selectedDay = DateTime.now().weekday - 1;
  List<MealPlan> _plans = [];
  List<Recipe> _recipes = [];
  Map<String, String> _names = {};
  bool _loading = true;
  bool _isParent = false;
  bool _locked = false;
  String? _error;
  String? _accessMessage;

  String get _featureLabel =>
      RoomFeatureCatalog.labelOf(RoomFeatureCatalog.mealPlannerId);

  static DateTime _mondayOf(DateTime date) {
    final today = DateTime(date.year, date.month, date.day);
    return today.subtract(Duration(days: today.weekday - 1));
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  DateTime get _weekEnd => _weekStart.add(const Duration(days: 6));
  DateTime get _selectedDate => _weekStart.add(Duration(days: _selectedDay));

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
      _accessMessage = null;
    });
    try {
      final isParent = await OnePlaceSession.isParent(widget.roomId);
      await RoomFeatureService.refresh(widget.roomId);
      if (!mounted) return;
      setState(() => _isParent = isParent);

      if (!RoomFeatureService.isOpenCached(
        widget.roomId,
        RoomFeatureCatalog.mealPlannerId,
      )) {
        setState(() {
          _locked = true;
          _loading = false;
        });
        return;
      }

      final results = await Future.wait([
        MealPlanRepository.load(widget.roomId, _weekStart, _weekEnd),
        RecipeRepository.load(widget.roomId),
        OnePlaceSession.memberNames(widget.roomId),
      ]);
      final plans = results[0] as List<MealPlan>;
      final recipes = results[1] as List<Recipe>;
      final names = results[2] as Map<String, String>;
      if (!isParent) {
        if (!mounted) return;
        setState(() {
          _isParent = false;
          _loading = false;
          _error = 'meal.parents_only'.tr();
        });
        return;
      }
      for (final plan in plans) {
        final path =
            plan.fotoPath ??
            recipes
                .where((r) => r.id == plan.recipeId)
                .map((r) => r.fotoPath)
                .firstWhere(
                  (p) => p != null && p.isNotEmpty,
                  orElse: () => null,
                );
        if (path != null && path.isNotEmpty) {
          _urlCache[path] = MealPlanRepository.photoUrl(path);
        }
      }
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _recipes = recipes;
        _names = names;
        _locked = false;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Gagal memuat jadwal: $e');
      if (!mounted) return;
      if (RoomFeatureService.isAccessDenied(e)) {
        setState(() {
          _locked = true;
          _accessMessage = RoomFeatureService.accessDeniedMessage(
            _featureLabel,
          );
          _loading = false;
        });
        return;
      }
      setState(() {
        _error = 'meal.load_failed'.tr();
        _loading = false;
      });
    }
  }

  void _shiftWeek(int weeks) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: 7 * weeks));
    });
    _load();
  }

  List<MealPlan> _plansFor(DateTime date, String mealTime) {
    final key = MealPlanRepository.dateKey(date);
    return _plans
        .where(
          (plan) =>
              MealPlanRepository.dateKey(plan.tanggal) == key &&
              plan.waktuMakan == mealTime,
        )
        .toList();
  }

  Future<void> _openForm({
    DateTime? date,
    String? mealTime,
    MealPlan? plan,
  }) async {
    if (!_isParent) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('meal.parents_only_action'.tr())));
      return;
    }
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => MealPlanFormScreen(
          roomId: widget.roomId,
          recipes: _recipes,
          initialDate: date ?? _selectedDate,
          initialMealTime: mealTime ?? 'Breakfast',
          plan: plan,
        ),
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _openRecipe(MealPlan plan) async {
    if (plan.recipeId == null) {
      _showPlanDetail(plan);
      return;
    }
    final recipe = _recipes.where((r) => r.id == plan.recipeId).firstOrNull;
    if (recipe == null) {
      _showPlanDetail(plan);
      return;
    }
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RecipeDetailScreen(
          recipe: recipe,
          authorName: _names[recipe.idUser] ?? 'gallery_unknown_uploader'.tr(),
        ),
      ),
    );
  }

  void _showPlanDetail(MealPlan plan) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          plan.namaMakanan,
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_mealTimeLabel(plan.waktuMakan)} · ${DateFormat('EEEE, d MMMM', context.locale.languageCode).format(plan.tanggal)}',
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
            ),
            const SizedBox(height: 12),
            Text(
              plan.catatan.isEmpty ? 'meal.no_notes'.tr() : plan.catatan,
              style: GoogleFonts.kanit(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              'meal.close'.tr(),
              style: GoogleFonts.kanit(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(MealPlan plan) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'meal.delete_title'.tr(),
          style: GoogleFonts.kanit(fontSize: 14),
        ),
        content: Text(
          'meal.delete_body'.tr(namedArgs: {'name': plan.namaMakanan}),
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('cancel'.tr(), style: GoogleFonts.kanit(fontSize: 12)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'delete'.tr(),
              style: GoogleFonts.kanit(fontSize: 12, color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await MealPlanRepository.delete(plan.id);
      await _load();
    } catch (e) {
      debugPrint('Gagal menghapus jadwal: $e');
      if (mounted) {
        final message = RoomFeatureService.isAccessDenied(e)
            ? RoomFeatureService.accessDeniedMessage(_featureLabel)
            : 'meal.delete_failed'.tr();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_locked) {
      return FeatureLockedScreen(
        featureLabel: _featureLabel,
        roomId: widget.roomId,
        roomName: widget.roomName,
        isParent: _isParent,
        message: _accessMessage,
        onUnlocked: () => _load(),
      );
    }

    return Scaffold(
      backgroundColor: offWhite,
      appBar: AppBar(
        backgroundColor: cream,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: brown, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _featureLabel,
              style: GoogleFonts.kanit(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: brown,
              ),
            ),
            Text(
              widget.roomName,
              style: GoogleFonts.kanit(fontSize: 10, color: Colors.black45),
            ),
          ],
        ),
      ),
      floatingActionButton: _isParent
          ? FloatingActionButton(
              backgroundColor: brown,
              onPressed: () => _openForm(date: _selectedDate),
              child: const Icon(Icons.add_rounded, color: Colors.white),
            )
          : null,
      body: Column(
        children: [
          Container(
            color: cream,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Row(
              children: [
                IconButton(
                  icon: Icon(Icons.chevron_left_rounded, color: brown),
                  onPressed: () => _shiftWeek(-1),
                ),
                Expanded(
                  child: Column(
                    children: [
                      Text(
                        '${DateFormat('d MMM', context.locale.languageCode).format(_weekStart)} - ${DateFormat('d MMM yyyy', context.locale.languageCode).format(_weekEnd)}',
                        style: GoogleFonts.kanit(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: brown,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _weekStart = _mondayOf(DateTime.now());
                            _selectedDay = DateTime.now().weekday - 1;
                          });
                          _load();
                        },
                        child: Text(
                          'meal.back_to_this_week'.tr(),
                          style: GoogleFonts.kanit(
                            fontSize: 10,
                            color: Colors.black45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.chevron_right_rounded, color: brown),
                  onPressed: () => _shiftWeek(1),
                ),
              ],
            ),
          ),
          if (!_isParent && !_loading)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: teal.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.visibility_rounded, size: 15, color: brown),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'meal.view_only_notice'.tr(),
                      style: GoogleFonts.kanit(fontSize: 10, color: brown),
                    ),
                  ),
                ],
              ),
            ),
          SizedBox(
            height: 66,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: 7,
              itemBuilder: (context, index) {
                final date = _weekStart.add(Duration(days: index));
                final selected = index == _selectedDay;
                return GestureDetector(
                  onTap: () => setState(() => _selectedDay = index),
                  child: Container(
                    width: 54,
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: selected ? brown : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? brown : Colors.grey.shade200,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          DateFormat(
                            'E',
                            context.locale.languageCode,
                          ).format(date),
                          style: GoogleFonts.kanit(
                            fontSize: 10,
                            color: selected ? Colors.white70 : Colors.black45,
                          ),
                        ),
                        Text(
                          '${date.day}',
                          style: GoogleFonts.kanit(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : brown,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: brown))
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 40,
                            color: teal,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.kanit(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _load,
                            child: Text(
                              'meal.retry'.tr(),
                              style: GoogleFonts.kanit(
                                fontSize: 12,
                                color: brown,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 90),
                    itemCount: _mealTimes.length,
                    itemBuilder: (context, index) =>
                        _buildSlot(_mealTimes[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlot(String mealTime) {
    final plans = _plansFor(_selectedDate, mealTime);
    final icon = mealTime == 'Breakfast'
        ? Icons.wb_sunny_outlined
        : mealTime == 'Lunch'
        ? Icons.lunch_dining_outlined
        : mealTime == 'Dinner'
        ? Icons.dinner_dining_outlined
        : Icons.cookie_outlined;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6, left: 4),
            child: Row(
              children: [
                Icon(icon, size: 15, color: brown),
                const SizedBox(width: 6),
                Text(
                  _mealTimeLabel(mealTime),
                  style: GoogleFonts.kanit(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: brown,
                  ),
                ),
                const Spacer(),
                if (_isParent)
                  InkWell(
                    onTap: () =>
                        _openForm(date: _selectedDate, mealTime: mealTime),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        Icons.add_circle_outline_rounded,
                        size: 18,
                        color: brown,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (plans.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Text(
                'meal.unscheduled'.tr(),
                textAlign: TextAlign.center,
                style: GoogleFonts.kanit(fontSize: 11, color: Colors.black38),
              ),
            )
          else
            ...plans.map((plan) => _buildPlanCard(plan)),
        ],
      ),
    );
  }

  Widget _buildPlanCard(MealPlan plan) {
    final recipe = _recipes.where((r) => r.id == plan.recipeId).firstOrNull;
    final path = plan.fotoPath ?? recipe?.fotoPath;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openRecipe(plan),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 58,
                  height: 58,
                  child: path != null && path.isNotEmpty
                      ? FutureBuilder<String>(
                          future:
                              _urlCache[path] ??
                              MealPlanRepository.photoUrl(path),
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              return _photoPlaceholder();
                            }
                            if (snapshot.connectionState !=
                                    ConnectionState.done ||
                                !snapshot.hasData) {
                              return Container(
                                color: cream,
                                child: const Center(
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              );
                            }
                            return Image.network(
                              snapshot.data!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => _photoPlaceholder(),
                            );
                          },
                        )
                      : _photoPlaceholder(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      recipe?.namaMakanan ?? plan.namaMakanan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.kanit(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      plan.catatan.isEmpty
                          ? (plan.recipeId != null
                                ? 'meal.from_recipes'.tr()
                                : 'meal.manual_food'.tr())
                          : plan.catatan,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.kanit(
                        fontSize: 10,
                        color: Colors.black54,
                      ),
                    ),
                    if (plan.recipeId != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Icon(Icons.link_rounded, size: 11, color: teal),
                            const SizedBox(width: 3),
                            Text(
                              'meal.view_recipe'.tr(),
                              style: GoogleFonts.kanit(
                                fontSize: 9,
                                color: teal,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (_isParent) ...[
                IconButton(
                  icon: Icon(Icons.edit_outlined, size: 17, color: brown),
                  onPressed: () => _openForm(
                    date: plan.tanggal,
                    mealTime: plan.waktuMakan,
                    plan: plan,
                  ),
                ),
                IconButton(
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 17,
                    color: Colors.red,
                  ),
                  onPressed: () => _delete(plan),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _photoPlaceholder() {
    return Container(
      color: cream,
      child: Icon(
        Icons.fastfood_outlined,
        size: 24,
        color: brown.withValues(alpha: 0.4),
      ),
    );
  }
}

class MealPlanFormScreen extends StatefulWidget {
  const MealPlanFormScreen({
    super.key,
    required this.roomId,
    required this.recipes,
    required this.initialDate,
    required this.initialMealTime,
    this.plan,
  });

  final String roomId;
  final List<Recipe> recipes;
  final DateTime initialDate;
  final String initialMealTime;
  final MealPlan? plan;

  @override
  State<MealPlanFormScreen> createState() => _MealPlanFormScreenState();
}

class _MealPlanFormScreenState extends State<MealPlanFormScreen> {
  static Color get brown => AppColors.brown;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  static const List<String> _mealTimes = [
    'Breakfast',
    'Lunch',
    'Dinner',
    'Snack',
  ];

  final TextEditingController _manualNameController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  late DateTime _date;
  late String _mealTime;
  String? _recipeId;
  File? _photoFile;
  String? _photoPath;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final plan = widget.plan;
    _date = plan?.tanggal ?? widget.initialDate;
    _mealTime = plan?.waktuMakan ?? widget.initialMealTime;
    _recipeId = plan?.recipeId;
    _photoPath = plan?.fotoPath;
    _manualNameController.text = plan?.namaMakanan ?? '';
    _notesController.text = plan?.catatan ?? '';
  }

  @override
  void dispose() {
    _manualNameController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(primary: brown),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
      );
      if (picked == null || !mounted) return;
      setState(() => _photoFile = File(picked.path));
    } catch (e) {
      debugPrint('Gagal memilih foto: $e');
      _showError('room.photo_pick_failed'.tr());
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    if (!await OnePlaceSession.isParent(widget.roomId)) {
      _showError('meal.parents_only_action'.tr());
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      _showError('room.login_required'.tr());
      return;
    }
    final recipe = widget.recipes.where((r) => r.id == _recipeId).firstOrNull;
    final name = recipe?.namaMakanan ?? _manualNameController.text.trim();
    if (name.isEmpty) {
      _showError('meal.recipe_or_name_required'.tr());
      return;
    }

    setState(() => _saving = true);
    try {
      var path = _photoPath;
      if (_photoFile != null) {
        path = await MealPlanRepository.uploadPhoto(
          _photoFile!,
          widget.roomId,
          user.id,
        );
      }
      final plan = widget.plan;
      if (plan == null) {
        await MealPlanRepository.insert(
          roomId: widget.roomId,
          idParent: user.id,
          tanggal: _date,
          waktuMakan: _mealTime,
          recipeId: _recipeId,
          namaMakanan: name,
          fotoPath: path ?? recipe?.fotoPath,
          catatan: _notesController.text.trim(),
        );
      } else {
        await MealPlanRepository.update(
          plan.id,
          tanggal: _date,
          waktuMakan: _mealTime,
          recipeId: _recipeId,
          namaMakanan: name,
          fotoPath: path ?? recipe?.fotoPath,
          catatan: _notesController.text.trim(),
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Gagal menyimpan jadwal: $e');
      _showError(
        RoomFeatureService.isAccessDenied(e)
            ? RoomFeatureService.accessDeniedMessage(
                RoomFeatureCatalog.labelOf(RoomFeatureCatalog.mealPlannerId),
              )
            : 'meal.save_failed'.tr(),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: offWhite,
      appBar: AppBar(
        backgroundColor: cream,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.close_rounded, color: brown),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.plan == null ? 'meal.add'.tr() : 'meal.edit'.tr(),
          style: GoogleFonts.kanit(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: brown,
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    'save'.tr(),
                    style: GoogleFonts.kanit(fontSize: 13, color: brown),
                  ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('event_date'.tr()),
            InkWell(
              onTap: _pickDate,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_outlined, size: 16, color: brown),
                    const SizedBox(width: 10),
                    Text(
                      DateFormat(
                        'EEEE, d MMMM yyyy',
                        context.locale.languageCode,
                      ).format(_date),
                      style: GoogleFonts.kanit(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            _label('meal.meal_time'.tr()),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: DropdownButton<String>(
                value: _mealTime,
                isExpanded: true,
                underline: const SizedBox(),
                items: _mealTimes
                    .map(
                      (time) => DropdownMenuItem(
                        value: time,
                        child: Text(
                          _mealTimeLabel(time),
                          style: GoogleFonts.kanit(fontSize: 12),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _mealTime = value);
                },
              ),
            ),
            const SizedBox(height: 14),
            _label('meal.choose_recipe'.tr()),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: DropdownButton<String?>(
                value: _recipeId,
                isExpanded: true,
                underline: const SizedBox(),
                hint: Text(
                  'meal.manual_hint'.tr(),
                  style: GoogleFonts.kanit(fontSize: 12, color: Colors.black38),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'meal.manual_food'.tr(),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  ...widget.recipes.map(
                    (recipe) => DropdownMenuItem<String?>(
                      value: recipe.id,
                      child: Text(
                        recipe.namaMakanan,
                        style: GoogleFonts.kanit(fontSize: 12),
                      ),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _recipeId = value),
              ),
            ),
            if (_recipeId == null) ...[
              const SizedBox(height: 14),
              _label('recipe.food_name'.tr()),
              _textField(_manualNameController, 'meal.name_hint'.tr()),
            ],
            const SizedBox(height: 14),
            _label('meal.notes'.tr()),
            _textField(_notesController, 'meal.notes_hint'.tr(), maxLines: 3),
            const SizedBox(height: 14),
            _label('meal.photo_optional'.tr()),
            GestureDetector(
              onTap: _pickPhoto,
              child: Container(
                height: 130,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: cream,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: brown.withValues(alpha: 0.2)),
                ),
                clipBehavior: Clip.antiAlias,
                child: _photoFile != null
                    ? Image.file(_photoFile!, fit: BoxFit.cover)
                    : (_photoPath != null && _photoPath!.isNotEmpty)
                    ? FutureBuilder<String>(
                        future: MealPlanRepository.photoUrl(_photoPath!),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          return Image.network(
                            snapshot.data!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _photoPrompt(),
                          );
                        },
                      )
                    : _photoPrompt(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photoPrompt() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.add_a_photo_outlined, size: 24, color: brown),
        const SizedBox(height: 4),
        Text(
          'meal.tap_photo'.tr(),
          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black45),
        ),
      ],
    );
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: GoogleFonts.kanit(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String hint, {
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: GoogleFonts.kanit(fontSize: 12),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: GoogleFonts.kanit(fontSize: 11, color: Colors.black38),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
      ),
    );
  }
}
