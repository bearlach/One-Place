import 'dart:typed_data';

import '../theme/app_theme.dart';

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/oneplace_session.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  static Color get brown => AppColors.brown;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  String? _photoUrl;
  bool _isUploadingPhoto = false;
  bool _isSaving = false;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();

    final user = Supabase.instance.client.auth.currentUser;
    _nameController.text = user?.userMetadata?['name'] as String? ?? '';
    _emailController.text = user?.email ?? '';
    _photoUrl = user?.userMetadata?['photo_url'] as String?;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadPhoto() async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (picked == null) return;

      setState(() => _isUploadingPhoto = true);

      final Uint8List bytes = await picked.readAsBytes();
      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser!.id;
      final roomId = await OnePlaceSession.findRoomId(userId);
      if (roomId == null) {
        throw Exception('Kamu belum bergabung ke Family Room');
      }

      final fileName =
          'gallery/$roomId/$userId/profile_${DateTime.now().millisecondsSinceEpoch}.jpg';

      await supabase.storage.from('room-photos').uploadBinary(fileName, bytes);
      final newUrl = supabase.storage
          .from('room-photos')
          .getPublicUrl(fileName);

      if (!mounted) return;

      setState(() {
        _photoUrl = newUrl;
      });
    } catch (e) {
      debugPrint('Profile photo upload error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'profile.photo_upload_failed'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingPhoto = false);
    }
  }

  Future<void> _saveProfile() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'profile.name_required'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
      return;
    }

    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'profile.email_required'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
      return;
    }

    if (password.isNotEmpty) {
      if (password.length < 6) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'auth.password_too_short'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
        return;
      }
      if (password != confirmPassword) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'profile.password_mismatch'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
        return;
      }
    }

    setState(() => _isSaving = true);

    try {
      final currentUser = Supabase.instance.client.auth.currentUser;
      final currentEmail = currentUser?.email ?? '';

      // Update nama, foto, password dulu (independen dari email).
      // Dipisah biar kalau update email gagal/perlu konfirmasi,
      // nama tetap kesimpen.
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(
          password: password.isNotEmpty ? password : null,
          data: {'name': name, 'photo_url': _photoUrl},
        ),
      );

      // Nama & foto juga disimpen di tabel 'parents'/'child' (bukan
      // cuma metadata auth), soalnya halaman lain (ToDo List,
      // Chat, dll) ambil data member dari kolom di tabel itu, bukan
      // dari auth metadata masing-masing user (auth metadata cuma
      // bisa dibaca sama pemiliknya sendiri, nggak bisa dipakai buat
      // nampilin foto member lain di room yang sama).
      if (currentUser != null) {
        final role = currentUser.userMetadata?['role'] as String? ?? 'child';
        final table = role == 'parents' ? 'parents' : 'child';
        await Supabase.instance.client
            .from(table)
            .update({'nama': name, 'photo_url': _photoUrl})
            .eq('id_user', currentUser.id);
      }

      String? emailNotice;
      if (email != currentEmail) {
        try {
          // Cuma minta Supabase kirim link konfirmasi ke email baru.
          // TIDAK update tabel parents/child di sini -- itu baru
          // dilakukan otomatis oleh listener global (lihat main.dart)
          // setelah user beneran klik link konfirmasinya, supaya data
          // di tabel selalu sinkron dengan email yang benar-benar aktif.
          await Supabase.instance.client.auth.updateUser(
            UserAttributes(email: email),
          );
          emailNotice = 'profile.email_change_notice'.tr();
        } on AuthException catch (e) {
          debugPrint('Profile email update AuthException: $e');
          emailNotice = 'profile.email_change_failed'.tr();
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            emailNotice ?? 'profile.update_success'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );

      Navigator.pop(context, true);
    } on AuthException catch (e) {
      debugPrint('Profile update AuthException: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'profile.update_failed'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Profile update error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'profile.update_failed'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: Column(
          children: [
            // HEADER
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.chevron_left_rounded,
                        size: 20,
                        color: brown,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        'edit_profile'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 32),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // FOTO PROFIL
                    GestureDetector(
                      onTap: _isUploadingPhoto ? null : _pickAndUploadPhoto,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 88,
                            height: 88,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: _photoUrl != null
                                  ? Image.network(_photoUrl!, fit: BoxFit.cover)
                                  : Container(
                                      color: AppColors.header,
                                      child: Icon(
                                        Icons.person_rounded,
                                        size: 40,
                                        color: brown,
                                      ),
                                    ),
                            ),
                          ),
                          if (_isUploadingPhoto)
                            Positioned.fill(
                              child: Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: brown,
                                ),
                              ),
                            ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: brown,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.edit_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 28),

                    _label('common.name'.tr()),
                    const SizedBox(height: 6),
                    _textField(
                      controller: _nameController,
                      hint: 'common.enter_name'.tr(),
                    ),
                    const SizedBox(height: 16),

                    _label('common.email'.tr()),
                    const SizedBox(height: 6),
                    _textField(
                      controller: _emailController,
                      hint: 'common.enter_email'.tr(),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'profile.email_confirm_hint'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 10,
                          color: Colors.black38,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    _label('profile.new_password'.tr()),
                    const SizedBox(height: 6),
                    _passwordField(
                      controller: _passwordController,
                      hint: 'profile.password_leave_blank'.tr(),
                    ),
                    const SizedBox(height: 16),

                    _label('profile.confirm_new_password'.tr()),
                    const SizedBox(height: 6),
                    _passwordField(
                      controller: _confirmPasswordController,
                      hint: 'profile.repeat_password'.tr(),
                    ),
                    const SizedBox(height: 28),

                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: _isSaving ? null : _saveProfile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: brown,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _isSaving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'save'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: GoogleFonts.kanit(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: Colors.black54,
        ),
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
  }) {
    return SizedBox(
      height: 44,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        style: GoogleFonts.kanit(fontSize: 13, color: Colors.black87),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.kanit(fontSize: 12, color: Colors.black38),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: AppColors.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: brown),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: AppColors.divider),
          ),
        ),
      ),
    );
  }

  Widget _passwordField({
    required TextEditingController controller,
    required String hint,
  }) {
    return SizedBox(
      height: 44,
      child: TextField(
        controller: controller,
        obscureText: _obscurePassword,
        style: GoogleFonts.kanit(fontSize: 13, color: Colors.black87),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.kanit(fontSize: 12, color: Colors.black38),
          filled: true,
          fillColor: Colors.white,
          suffixIcon: IconButton(
            onPressed: () =>
                setState(() => _obscurePassword = !_obscurePassword),
            icon: Icon(
              _obscurePassword
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              size: 18,
              color: Colors.grey,
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: AppColors.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: brown),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: AppColors.divider),
          ),
        ),
      ),
    );
  }
}
