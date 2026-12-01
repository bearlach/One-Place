import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

import '../theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sign_in_screen.dart';
import 'main_navigation_screen.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  bool obscurePassword = true;
  bool isLoading = false;

  final TextEditingController nameController = TextEditingController();
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  DateTime? _selectedBirthDate;

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  int? get _calculatedAge {
    if (_selectedBirthDate == null) return null;
    final now = DateTime.now();
    int age = now.year - _selectedBirthDate!.year;
    if (now.month < _selectedBirthDate!.month ||
        (now.month == _selectedBirthDate!.month &&
            now.day < _selectedBirthDate!.day)) {
      age--;
    }
    return age;
  }

  String get _formattedBirthDate {
    if (_selectedBirthDate == null) return '';
    final month = DateFormat.MMM(
      context.locale.languageCode,
    ).format(DateTime(2024, _selectedBirthDate!.month));
    return '${_selectedBirthDate!.day} $month ${_selectedBirthDate!.year}';
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 10, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'common.select_date_of_birth'.tr(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: AppColors.brown, // warna header & tombol kalender
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedBirthDate = picked;
      });
    }
  }

  // ============================================================
  // SIGN UP SUPABASE
  // ============================================================

  Future<void> _signUp() async {
    final name = nameController.text.trim();
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (name.isEmpty ||
        _selectedBirthDate == null ||
        email.isEmpty ||
        password.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('auth.fill_all_fields'.tr())));
      return;
    }

    final age = _calculatedAge!;

    if (password.length < 6) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('auth.password_too_short'.tr())));
      return;
    }

    // Tentukan role berdasarkan umur: di bawah 19 -> child, 19 ke atas -> parents
    final role = age < 19 ? 'child' : 'parents';

    setState(() {
      isLoading = true;
    });

    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        data: {
          'name': name,
          'birth_date': _selectedBirthDate!.toIso8601String(),
          'age': age,
          'role': role,
        },
      );

      if (!mounted) return;

      final user = response.user;

      if (user != null) {
        if (response.session != null) {
          // ======================================================
          // INSERT KE TABEL child ATAU parents SESUAI UMUR
          // ======================================================
          await Supabase.instance.client.from(role).insert({
            'id_user': user.id,
            'nama': name,
            'email': email,
            'birth_year': _selectedBirthDate!.year,
          });

          if (!mounted) return;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('auth.account_created'.tr())));

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
          );
        } else {
          // Email konfirmasi diperlukan: belum ada session aktif,
          // jadi jangan insert ke tabel (akan ditolak RLS) atau masuk ke beranda.
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('auth.check_email_confirm'.tr())),
          );

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const SignInScreen()),
          );
        }
      }
    } on AuthException catch (error) {
      debugPrint('Sign up AuthException: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('auth.sign_up_failed'.tr())));
    } catch (error) {
      debugPrint('Sign up error: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('common.something_went_wrong'.tr())),
      );
    } finally {
      if (mounted) {
        setState(() {
          isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final topAreaHeight = screenHeight * 0.16;

    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Stack(
        children: [
          // CREAM BACKGROUND
          Positioned.fill(
            child: Container(decoration: BoxDecoration(color: AppColors.cream)),
          ),

          // FORM CARD
          Positioned(
            top: topAreaHeight,
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
              decoration: BoxDecoration(
                color: AppColors.offWhite,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(28),
                  topRight: Radius.circular(28),
                ),
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Text(
                        'auth.get_started'.tr(),
                        style: GoogleFonts.darumadropOne(
                          color: AppColors.brown,
                          fontSize: 24,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                    const SizedBox(height: 11),

                    _label('common.name'.tr()),
                    const SizedBox(height: 3),
                    _textField(
                      controller: nameController,
                      hint: 'common.enter_name'.tr(),
                    ),
                    const SizedBox(height: 7),

                    _label('common.date_of_birth'.tr()),
                    const SizedBox(height: 3),
                    GestureDetector(
                      onTap: _pickBirthDate,
                      child: Container(
                        height: 37,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.divider),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _selectedBirthDate == null
                                    ? 'common.select_date_of_birth'.tr()
                                    : _formattedBirthDate,
                                style: GoogleFonts.kanit(
                                  fontSize: _selectedBirthDate == null
                                      ? 10
                                      : 11,
                                  color: _selectedBirthDate == null
                                      ? AppColors.textHint
                                      : AppColors.textPrimary,
                                  fontWeight: _selectedBirthDate == null
                                      ? FontWeight.w300
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 15,
                              color: AppColors.textHint,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),

                    _label('common.email'.tr()),
                    const SizedBox(height: 3),
                    _textField(
                      controller: emailController,
                      hint: 'common.enter_email'.tr(),
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 7),

                    _label('common.password'.tr()),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 37,
                      child: TextField(
                        controller: passwordController,
                        obscureText: obscurePassword,
                        style: GoogleFonts.kanit(
                          fontSize: 11,
                          color: AppColors.textPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'common.enter_password'.tr(),
                          hintStyle: GoogleFonts.kanit(
                            fontSize: 10,
                            color: AppColors.textHint,
                            fontWeight: FontWeight.w300,
                          ),
                          suffixIcon: IconButton(
                            onPressed: () {
                              setState(() {
                                obscurePassword = !obscurePassword;
                              });
                            },
                            icon: Icon(
                              obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 16,
                              color: Colors.grey,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 8,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: AppColors.divider),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: BorderSide(color: AppColors.brown),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // SIGN UP BUTTON
                    SizedBox(
                      width: double.infinity,
                      height: 38,
                      child: ElevatedButton(
                        onPressed: isLoading ? null : _signUp,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brown,
                          disabledBackgroundColor: AppColors.divider,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'sign_up'.tr(),
                                style: GoogleFonts.kanit(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // OR CONTINUE WITH
                    Row(
                      children: [
                        Expanded(
                          child: Divider(
                            color: AppColors.divider,
                            thickness: 1,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          child: Text(
                            'auth.or_continue_with'.tr(),
                            style: GoogleFonts.kanit(
                              fontSize: 10,
                              color: AppColors.textHint,
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            color: AppColors.divider,
                            thickness: 1,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // GOOGLE + APPLE
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GestureDetector(
                          onTap: () async {
                            try {
                              await Supabase.instance.client.auth
                                  .signInWithOAuth(
                                    OAuthProvider.google,
                                    redirectTo: kIsWeb
                                        ? null
                                        : 'oneplace://login-callback/',
                                  );
                            } catch (e) {
                              debugPrint('Google sign in error: $e');
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'common.google_sign_in_failed'.tr(),
                                  ),
                                ),
                              );
                            }
                          },
                          child: Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.divider),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Image.asset(
                              'assets/images/google_logo.jpg',
                              width: 20,
                              height: 20,
                              errorBuilder: (_, __, ___) => Text(
                                'G',
                                style: GoogleFonts.kanit(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF4285F4),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 20),
                        GestureDetector(
                          onTap: () {
                            // TODO: Apple sign up (Supabase OAuth)
                          },
                          child: Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border.all(color: AppColors.divider),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.apple,
                              size: 21,
                              color: Colors.black,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // ALREADY HAVE ACCOUNT
                    Center(
                      child: GestureDetector(
                        onTap: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SignInScreen(),
                            ),
                          );
                        },
                        child: RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text: 'auth.already_have_account'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 10,
                                  color: AppColors.textHint,
                                  fontWeight: FontWeight.w300,
                                ),
                              ),
                              TextSpan(
                                text: 'sign_in'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 10,
                                  color: AppColors.brown,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: GoogleFonts.kanit(
        fontSize: 9,
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w400,
      ),
    );
  }

  Widget _textField({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
  }) {
    return SizedBox(
      height: 37,
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        style: GoogleFonts.kanit(fontSize: 11, color: AppColors.textPrimary),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.kanit(
            fontSize: 10,
            color: AppColors.textHint,
            fontWeight: FontWeight.w300,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 11,
            vertical: 8,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: AppColors.divider),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: AppColors.brown),
          ),
        ),
      ),
    );
  }
}
