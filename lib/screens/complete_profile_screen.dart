import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

import '../services/push_notification_service.dart';
import '../theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key, required this.onDone});

  /// Dipanggil setelah profil berhasil dibuat.
  final VoidCallback onDone;

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  static Color get brown => AppColors.brown;

  final TextEditingController _nameController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();
  DateTime? _birthDate;
  bool _isLoading = false;
  
  @override
  void initState() {
    super.initState();
    // Fokus ke field nama saat halaman dibuka (Flutter web fix)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _nameFocusNode.requestFocus();
    });
    final meta = Supabase.instance.client.auth.currentUser?.userMetadata;
    _nameController.text =
        (meta?['full_name'] ?? meta?['name'] ?? '') as String;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    super.dispose();
  }

  int _ageFrom(DateTime birth) {
    final now = DateTime.now();
    int age = now.year - birth.year;
    if (now.month < birth.month ||
        (now.month == birth.month && now.day < birth.day)) {
      age--;
    }
    return age;
  }

  String _formatDate(DateTime d) {
    final month = DateFormat.MMM(
      context.locale.languageCode,
    ).format(DateTime(2024, d.month));
    return '${d.day} $month ${d.year}';
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 10, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'common.select_date_of_birth'.tr(),
      builder: (context, child) => Theme(
        data: Theme.of(
          context,
        ).copyWith(colorScheme: ColorScheme.light(primary: brown)),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _birthDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('auth.complete_profile_required'.tr())),
      );
      return;
    }

    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return;

    final age = _ageFrom(_birthDate!);
    final role = age < 19 ? 'child' : 'parents';

    setState(() => _isLoading = true);

    try {
      // Simpan role dkk ke metadata, karena LocationScreen dan main.dart
      // baca role dari userMetadata.
      await client.auth.updateUser(
        UserAttributes(
          data: {
            'name': name,
            'birth_date': _birthDate!.toIso8601String(),
            'age': age,
            'role': role,
          },
        ),
      );

      await client.from(role).insert({
        'id_user': user.id,
        'nama': name,
        'email': user.email,
        'birth_year': _birthDate!.year,
      });

      if (!mounted) return;
      widget.onDone();
    } catch (e) {
      debugPrint('Complete profile save error: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('auth.profile_save_failed'.tr())));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.offWhite,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Text(
                      'auth.complete_profile'.tr(),
                      style: GoogleFonts.darumadropOne(
                        color: brown,
                        fontSize: 22,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'common.name'.tr(),
                    style: GoogleFonts.kanit(fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    controller: _nameController,
                    style: GoogleFonts.kanit(fontSize: 12),
                    decoration: InputDecoration(
                      hintText: 'common.enter_name'.tr(),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'common.date_of_birth'.tr(),
                    style: GoogleFonts.kanit(fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: _pickDate,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.divider),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _birthDate == null
                                  ? 'common.select_date_of_birth'.tr()
                                  : _formatDate(_birthDate!),
                              style: GoogleFonts.kanit(
                                fontSize: 12,
                                color: _birthDate == null
                                    ? AppColors.textHint
                                    : AppColors.textPrimary,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 16,
                            color: AppColors.textHint,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brown,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'save'.tr(),
                              style: GoogleFonts.kanit(fontSize: 13),
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: () async {
                        await PushNotificationService.instance
                            .unregisterBeforeSignOut();
                        await Supabase.instance.client.auth.signOut();
                      },
                      child: Text(
                        'cancel'.tr(),
                        style: GoogleFonts.kanit(fontSize: 11, color: brown),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
