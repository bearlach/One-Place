import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/oneplace_session.dart';
import '../services/recipe_data.dart';
import '../theme/app_theme.dart';

String _recipeCategoryLabel(String category) {
  switch (category) {
    case 'All':
      return 'recipe.all'.tr();
    case 'Breakfast':
      return 'meal.breakfast'.tr();
    case 'Lunch':
      return 'meal.lunch'.tr();
    case 'Dinner':
      return 'meal.dinner'.tr();
    case 'Snack':
      return 'meal.snack'.tr();
    case 'Dessert':
      return 'recipe.dessert'.tr();
    default:
      return category;
  }
}

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({
    super.key,
    required this.roomId,
    required this.roomName,
  });

  final String roomId;
  final String roomName;

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> {
  static Color get brown => AppColors.brown;
  static Color get teal => AppColors.teal;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  final TextEditingController _searchController = TextEditingController();
  final Map<String, Future<String>> _urlCache = {};

  List<Recipe> _recipes = [];
  Map<String, String> _names = {};
  String? _error;
  bool _loading = true;
  String _category = 'All';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        RecipeRepository.load(widget.roomId),
        OnePlaceSession.memberNames(widget.roomId),
      ]);
      final recipes = results[0] as List<Recipe>;
      final names = results[1] as Map<String, String>;
      for (final recipe in recipes) {
        final path = recipe.fotoPath;
        if (path != null && path.isNotEmpty) {
          _urlCache[path] = RecipeRepository.photoUrl(path);
        }
      }
      if (!mounted) return;
      setState(() {
        _recipes = recipes;
        _names = names;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Gagal memuat resep: $e');
      if (!mounted) return;
      setState(() {
        _error = 'recipe.load_failed'.tr();
        _loading = false;
      });
    }
  }

  List<Recipe> get _filtered {
    final query = _searchController.text.trim().toLowerCase();
    return _recipes.where((recipe) {
      final matchCategory = _category == 'All' || recipe.kategori == _category;
      final matchQuery =
          query.isEmpty ||
          recipe.namaMakanan.toLowerCase().contains(query) ||
          recipe.deskripsi.toLowerCase().contains(query) ||
          recipe.ingredients.any((i) => i.nama.toLowerCase().contains(query));
      return matchCategory && matchQuery;
    }).toList();
  }

  Future<void> _openForm({Recipe? recipe}) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RecipeFormScreen(roomId: widget.roomId, recipe: recipe),
      ),
    );
    if (changed == true) await _load();
  }

  Future<void> _openDetail(Recipe recipe) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RecipeDetailScreen(
          recipe: recipe,
          authorName: _names[recipe.idUser] ?? 'gallery_unknown_uploader'.tr(),
        ),
      ),
    );
    if (changed == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final crossAxisCount = width >= 900
        ? 3
        : width >= 600
        ? 2
        : 1;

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
              'recipe.family_title'.tr(),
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
      floatingActionButton: FloatingActionButton(
        backgroundColor: brown,
        onPressed: () => _openForm(),
        child: const Icon(Icons.add_rounded, color: Colors.white),
      ),
      body: Column(
        children: [
          Container(
            color: cream,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              controller: _searchController,
              style: GoogleFonts.kanit(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'recipe.search_hint'.tr(),
                hintStyle: GoogleFonts.kanit(
                  fontSize: 12,
                  color: Colors.black38,
                ),
                prefixIcon: Icon(Icons.search_rounded, size: 18, color: brown),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                for (final category in ['All', ...RecipeRepository.categories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(
                        _recipeCategoryLabel(category),
                        style: GoogleFonts.kanit(
                          fontSize: 11,
                          color: _category == category
                              ? Colors.white
                              : Colors.black54,
                        ),
                      ),
                      selected: _category == category,
                      selectedColor: brown,
                      backgroundColor: Colors.white,
                      side: BorderSide(
                        color: _category == category
                            ? brown
                            : Colors.grey.shade200,
                      ),
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _category = category),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? Center(child: CircularProgressIndicator(color: brown))
                : _error != null
                ? _stateMessage(Icons.error_outline_rounded, _error!, _load)
                : _filtered.isEmpty
                ? _stateMessage(
                    Icons.restaurant_menu_rounded,
                    _recipes.isEmpty
                        ? 'recipe.empty'.tr()
                        : 'recipe.no_match'.tr(),
                    _recipes.isEmpty
                        ? () => _openForm()
                        : () => setState(() {
                            _category = 'All';
                            _searchController.clear();
                          }),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: crossAxisCount == 1 ? 1.35 : 1.1,
                    ),
                    itemCount: _filtered.length,
                    itemBuilder: (context, index) =>
                        _buildCard(_filtered[index]),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _stateMessage(IconData icon, String message, VoidCallback action) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: teal),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: brown),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: action,
              child: Text(
                (_error != null ? 'recipe.retry' : 'recipe.add').tr(),
                style: GoogleFonts.kanit(fontSize: 12, color: brown),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCard(Recipe recipe) {
    final path = recipe.fotoPath;
    return GestureDetector(
      onTap: () => _openDetail(recipe),
      child: Card(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        elevation: 2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 112,
              width: double.infinity,
              child: path != null && path.isNotEmpty
                  ? FutureBuilder<String>(
                      future:
                          _urlCache[path] ?? RecipeRepository.photoUrl(path),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done ||
                            !snapshot.hasData) {
                          return Container(
                            color: Colors.grey.shade200,
                            child: const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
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
                          errorBuilder: (_, __, ___) => _imagePlaceholder(),
                        );
                      },
                    )
                  : _imagePlaceholder(),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: teal.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _recipeCategoryLabel(recipe.kategori),
                      style: GoogleFonts.kanit(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: brown,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    recipe.namaMakanan,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.kanit(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 13,
                        color: Colors.black45,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        recipe.waktuMasak ?? '-',
                        style: GoogleFonts.kanit(
                          fontSize: 10,
                          color: Colors.black54,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.person_rounded,
                        size: 13,
                        color: Colors.black45,
                      ),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          _names[recipe.idUser] ??
                              'gallery_unknown_uploader'.tr(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.kanit(
                            fontSize: 10,
                            color: Colors.black54,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _imagePlaceholder() {
    return Container(
      color: cream,
      child: Icon(
        Icons.restaurant_rounded,
        size: 38,
        color: brown.withValues(alpha: 0.35),
      ),
    );
  }
}

class RecipeFormScreen extends StatefulWidget {
  const RecipeFormScreen({super.key, required this.roomId, this.recipe});

  final String roomId;
  final Recipe? recipe;

  @override
  State<RecipeFormScreen> createState() => _RecipeFormScreenState();
}

class _RecipeFormScreenState extends State<RecipeFormScreen> {
  static Color get brown => AppColors.brown;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _timeController = TextEditingController();
  final TextEditingController _portionsController = TextEditingController();
  final List<_IngredientController> _ingredients = [];
  final List<TextEditingController> _steps = [];

  File? _photoFile;
  String? _photoPath;
  String _category = 'Breakfast';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final recipe = widget.recipe;
    if (recipe != null) {
      _nameController.text = recipe.namaMakanan;
      _descriptionController.text = recipe.deskripsi;
      _timeController.text = recipe.waktuMasak ?? '';
      _portionsController.text = recipe.porsi?.toString() ?? '';
      _category = recipe.kategori;
      _photoPath = recipe.fotoPath;
      for (final ingredient in recipe.ingredients) {
        _ingredients.add(
          _IngredientController(
            name: TextEditingController(text: ingredient.nama),
            amount: TextEditingController(text: ingredient.takaran),
          ),
        );
      }
      for (final step in recipe.steps) {
        _steps.add(TextEditingController(text: step));
      }
    }
    if (_ingredients.isEmpty) _addIngredient();
    if (_steps.isEmpty) _steps.add(TextEditingController());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _timeController.dispose();
    _portionsController.dispose();
    for (final item in _ingredients) {
      item.name.dispose();
      item.amount.dispose();
    }
    for (final controller in _steps) {
      controller.dispose();
    }
    super.dispose();
  }

  void _addIngredient() {
    setState(() {
      _ingredients.add(
        _IngredientController(
          name: TextEditingController(),
          amount: TextEditingController(),
        ),
      );
    });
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
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showError('recipe.name_required'.tr());
      return;
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      _showError('room.login_required'.tr());
      return;
    }

    setState(() => _saving = true);
    try {
      var path = _photoPath;
      if (_photoFile != null) {
        path = await RecipeRepository.uploadPhoto(
          _photoFile!,
          widget.roomId,
          user.id,
        );
      }
      final ingredients = _ingredients
          .map(
            (e) => RecipeIngredient(
              nama: e.name.text.trim(),
              takaran: e.amount.text.trim(),
            ),
          )
          .where((e) => e.nama.isNotEmpty || e.takaran.isNotEmpty)
          .toList();
      final steps = _steps
          .map((e) => e.text.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      final portions = int.tryParse(_portionsController.text.trim());

      final recipe = widget.recipe;
      if (recipe == null) {
        await RecipeRepository.insert(
          roomId: widget.roomId,
          userId: user.id,
          namaMakanan: name,
          deskripsi: _descriptionController.text.trim(),
          ingredients: ingredients,
          steps: steps,
          kategori: _category,
          waktuMasak: _timeController.text.trim().isEmpty
              ? null
              : _timeController.text.trim(),
          porsi: portions,
          fotoPath: path,
        );
      } else {
        await RecipeRepository.update(
          recipe.id,
          namaMakanan: name,
          deskripsi: _descriptionController.text.trim(),
          ingredients: ingredients,
          steps: steps,
          kategori: _category,
          waktuMasak: _timeController.text.trim().isEmpty
              ? null
              : _timeController.text.trim(),
          porsi: portions,
          fotoPath: path,
        );
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Gagal menyimpan resep: $e');
      _showError('recipe.save_failed'.tr());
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
          widget.recipe == null ? 'recipe.add'.tr() : 'recipe.edit'.tr(),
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
            GestureDetector(
              onTap: _pickPhoto,
              child: Container(
                height: 160,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: cream,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: brown.withValues(alpha: 0.25)),
                ),
                clipBehavior: Clip.antiAlias,
                child: _photoFile != null
                    ? Image.file(_photoFile!, fit: BoxFit.cover)
                    : (_photoPath != null && _photoPath!.isNotEmpty)
                    ? FutureBuilder<String>(
                        future: RecipeRepository.photoUrl(_photoPath!),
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
            const SizedBox(height: 16),
            _label('recipe.food_name'.tr()),
            _textField(_nameController, 'recipe.name_hint'.tr()),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('recipe.cook_time'.tr()),
                      _textField(_timeController, 'recipe.time_hint'.tr()),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('recipe.portions_label'.tr()),
                      _textField(
                        _portionsController,
                        'recipe.portions_hint'.tr(),
                        keyboardType: TextInputType.number,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _label('recipe.category'.tr()),
            Wrap(
              spacing: 8,
              children: RecipeRepository.categories.map((category) {
                return ChoiceChip(
                  label: Text(
                    _recipeCategoryLabel(category),
                    style: GoogleFonts.kanit(
                      fontSize: 11,
                      color: _category == category
                          ? Colors.white
                          : Colors.black54,
                    ),
                  ),
                  selected: _category == category,
                  selectedColor: brown,
                  backgroundColor: Colors.white,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _category = category),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            _label('recipe.description'.tr()),
            _textField(
              _descriptionController,
              'recipe.description_hint'.tr(),
              maxLines: 3,
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _label('recipe.ingredients'.tr()),
                const Spacer(),
                TextButton.icon(
                  onPressed: _addIngredient,
                  icon: Icon(Icons.add_rounded, size: 16, color: brown),
                  label: Text(
                    'recipe.add_ingredient'.tr(),
                    style: GoogleFonts.kanit(fontSize: 11, color: brown),
                  ),
                ),
              ],
            ),
            ...List.generate(_ingredients.length, (index) {
              final item = _ingredients[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: _textField(
                        item.name,
                        'recipe.ingredient_name'.tr(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _textField(item.amount, 'recipe.amount'.tr()),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.black38,
                        size: 18,
                      ),
                      onPressed: () =>
                          setState(() => _ingredients.removeAt(index)),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
            Row(
              children: [
                _label('recipe.steps'.tr()),
                const Spacer(),
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _steps.add(TextEditingController())),
                  icon: Icon(Icons.add_rounded, size: 16, color: brown),
                  label: Text(
                    'recipe.add_step'.tr(),
                    style: GoogleFonts.kanit(fontSize: 11, color: brown),
                  ),
                ),
              ],
            ),
            ...List.generate(_steps.length, (index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 11,
                      backgroundColor: brown,
                      child: Text(
                        '${index + 1}',
                        style: GoogleFonts.kanit(
                          fontSize: 10,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _textField(_steps[index], 'recipe.step_hint'.tr()),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.black38,
                        size: 18,
                      ),
                      onPressed: () => setState(() => _steps.removeAt(index)),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _photoPrompt() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.add_a_photo_outlined, size: 30, color: brown),
        const SizedBox(height: 6),
        Text(
          'recipe.tap_photo'.tr(),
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
        style: GoogleFonts.kanit(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.black87,
        ),
      ),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String hint, {
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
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

class _IngredientController {
  final TextEditingController name;
  final TextEditingController amount;

  _IngredientController({required this.name, required this.amount});
}

class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({
    super.key,
    required this.recipe,
    required this.authorName,
  });

  final Recipe recipe;
  final String authorName;

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  static Color get brown => AppColors.brown;
  static Color get teal => AppColors.teal;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  bool _deleting = false;

  String? get _myId => OnePlaceSession.currentUserId;
  bool get _isOwner => widget.recipe.idUser == _myId;

  Future<void> _edit() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RecipeFormScreen(
          roomId: widget.recipe.idRoom,
          recipe: widget.recipe,
        ),
      ),
    );
    if (changed == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'recipe.delete_title'.tr(),
          style: GoogleFonts.kanit(fontSize: 14),
        ),
        content: Text(
          'recipe.delete_body'.tr(
            namedArgs: {'name': widget.recipe.namaMakanan},
          ),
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

    setState(() => _deleting = true);
    try {
      await RecipeRepository.delete(widget.recipe.id);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Gagal menghapus resep: $e');
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('recipe.delete_failed'.tr())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipe = widget.recipe;
    final portionLabel = 'recipe.portions_unit'.tr();
    return Scaffold(
      backgroundColor: offWhite,
      appBar: AppBar(
        backgroundColor: cream,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: brown, size: 18),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'recipe.detail'.tr(),
          style: GoogleFonts.kanit(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: brown,
          ),
        ),
        actions: [
          if (_isOwner)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              color: brown,
              onPressed: _edit,
            ),
          if (_isOwner)
            IconButton(
              icon: _deleting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline_rounded),
              color: Colors.red,
              onPressed: _deleting ? null : _delete,
            ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 230,
              width: double.infinity,
              child: recipe.fotoPath != null && recipe.fotoPath!.isNotEmpty
                  ? FutureBuilder<String>(
                      future: RecipeRepository.photoUrl(recipe.fotoPath!),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return Container(
                            color: cream,
                            child: const Center(
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }
                        return Image.network(
                          snapshot.data!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _placeholder(),
                        );
                      },
                    )
                  : _placeholder(),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: teal.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _recipeCategoryLabel(recipe.kategori),
                      style: GoogleFonts.kanit(fontSize: 11, color: brown),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    recipe.namaMakanan,
                    style: GoogleFonts.kanit(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _metaChip(
                        Icons.schedule_rounded,
                        recipe.waktuMasak ?? '-',
                      ),
                      const SizedBox(width: 10),
                      _metaChip(
                        Icons.people_outline_rounded,
                        '${recipe.porsi ?? '-'} $portionLabel',
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _metaChip(
                          Icons.person_outline_rounded,
                          widget.authorName,
                        ),
                      ),
                    ],
                  ),
                  if (recipe.deskripsi.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _sectionTitle('recipe.description'.tr()),
                    Text(
                      recipe.deskripsi,
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        color: Colors.black54,
                        height: 1.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  _sectionTitle('recipe.ingredients'.tr()),
                  if (recipe.ingredients.isEmpty)
                    Text(
                      'recipe.no_ingredients'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        color: Colors.black45,
                      ),
                    )
                  else
                    ...recipe.ingredients.map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Icon(Icons.circle, size: 6, color: brown),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                item.nama,
                                style: GoogleFonts.kanit(fontSize: 12),
                              ),
                            ),
                            Text(
                              item.takaran,
                              style: GoogleFonts.kanit(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                  _sectionTitle('recipe.steps'.tr()),
                  if (recipe.steps.isEmpty)
                    Text(
                      'recipe.no_steps'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        color: Colors.black45,
                      ),
                    )
                  else
                    ...List.generate(recipe.steps.length, (index) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 12,
                              backgroundColor: brown,
                              child: Text(
                                '${index + 1}',
                                style: GoogleFonts.kanit(
                                  fontSize: 10,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                recipe.steps[index],
                                style: GoogleFonts.kanit(
                                  fontSize: 12,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Container(
      color: cream,
      child: Icon(
        Icons.restaurant_rounded,
        size: 54,
        color: brown.withValues(alpha: 0.3),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: GoogleFonts.kanit(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: brown,
        ),
      ),
    );
  }

  Widget _metaChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: brown),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.kanit(fontSize: 10, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }
}
