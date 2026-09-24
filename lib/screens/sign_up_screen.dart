import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sign_in_screen.dart';
import 'main_navigation_screen.dart';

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
        (now.month == _selectedBirthDate!.month && now.day < _selectedBirthDate!.day)) {
      age--;
    }
    return age;
  }

  String get _formattedBirthDate {
    if (_selectedBirthDate == null) return '';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
    ];
    return '${_selectedBirthDate!.day} ${months[_selectedBirthDate!.month - 1]} ${_selectedBirthDate!.year}';
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year - 10, now.month, now.day),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
      helpText: 'Pilih Tanggal Lahir',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF694A47), // warna header & tombol kalender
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

    if (name.isEmpty || _selectedBirthDate == null || email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all fields')),
      );
      return;
    }

    final age = _calculatedAge!;

    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password must be at least 6 characters')),
      );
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
        // ======================================================
        // INSERT KE TABEL child ATAU parents SESUAI UMUR
        // ======================================================
        await Supabase.instance.client.from(role).insert({
          'id_user': user.id,
          'nama': name,
          'email': email,
          'birth_year': _selectedBirthDate!.year,
        });

        if (response.session != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Account created! Welcome aboard 🎉')),
          );

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Account created! Please check your email to confirm, then sign in.'),
            ),
          );

          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const SignInScreen()),
          );
        }
      }
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Something went wrong: $error')),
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
      backgroundColor: const Color(0xFFFFF0D3),
      body: Stack(
        children: [
          // CREAM BACKGROUND
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(color: Color(0xFFFFF0D3)),
            ),
          ),

          // DEKORASI ATAS
          Positioned(
            top: -25,
            left: -20,
            child: Container(
              width: 80,
              height: 80,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFF8B6F6B),
              ),
            ),
          ),
          Positioned(
            top: 35,
            right: 25,
            child: Container(
              width: 65,
              height: 65,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xFFC7B3B0),
              ),
            ),
          ),
          Positioned(
            top: 80,
            right: 45,
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Colors.white, Color(0xFFC7B3B0)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.10),
                    blurRadius: 8,
                    offset: const ui.Offset(2, 4),
                  ),
                ],
              ),
            ),
          ),

          // FORM CARD
          Positioned(
            top: topAreaHeight,
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
              decoration: const BoxDecoration(
                color: Color(0xFFF9F7F7),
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
                        'Get Started',
                        style: GoogleFonts.darumadropOne(
                          color: const Color(0xFF694A47),
                          fontSize: 24,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ),
                    const SizedBox(height: 11),

                    _label('Name'),
                    const SizedBox(height: 3),
                    _textField(controller: nameController, hint: 'Enter Name'),
                    const SizedBox(height: 7),

                    _label('Date of Birth'),
                    const SizedBox(height: 3),
                    GestureDetector(
                      onTap: _pickBirthDate,
                      child: Container(
                        height: 37,
                        padding: const EdgeInsets.symmetric(horizontal: 11),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE1E1E1)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _selectedBirthDate == null
                                    ? 'Select Date of Birth'
                                    : _formattedBirthDate,
                                style: GoogleFonts.kanit(
                                  fontSize: _selectedBirthDate == null ? 10 : 11,
                                  color: _selectedBirthDate == null
                                      ? const Color(0xFFB8B8B8)
                                      : const Color(0xFF444444),
                                  fontWeight: _selectedBirthDate == null
                                      ? FontWeight.w300
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.calendar_today_outlined,
                              size: 15,
                              color: Color(0xFFB8B8B8),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 7),

                    _label('Email'),
                    const SizedBox(height: 3),
                    _textField(
                      controller: emailController,
                      hint: 'Enter Email',
                      keyboardType: TextInputType.emailAddress,
                    ),
                    const SizedBox(height: 7),

                    _label('Password'),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: 37,
                      child: TextField(
                        controller: passwordController,
                        obscureText: obscurePassword,
                        style: GoogleFonts.kanit(
                          fontSize: 11,
                          color: const Color(0xFF444444),
                        ),
                        decoration: InputDecoration(
                          hintText: 'Enter Password',
                          hintStyle: GoogleFonts.kanit(
                            fontSize: 10,
                            color: const Color(0xFFB8B8B8),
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
                          contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFFE1E1E1)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: Color(0xFF694A47)),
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
                          backgroundColor: const Color(0xFF694A47),
                          disabledBackgroundColor: const Color(0xFFB9A29E),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                'Sign up',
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
                        const Expanded(child: Divider(color: Color(0xFFE9E9E9), thickness: 1)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 9),
                          child: Text(
                            'Or continue with',
                            style: GoogleFonts.kanit(
                              fontSize: 10,
                              color: const Color(0xFFAAAAAA),
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                        ),
                        const Expanded(child: Divider(color: Color(0xFFE9E9E9), thickness: 1)),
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
                              await Supabase.instance.client.auth.signInWithOAuth(
                                OAuthProvider.google,
                                redirectTo: 'oneplace://login-callback/',
                              );
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('Google sign in gagal: $e')),
                              );
                            }
                          },
                          child: Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border.all(color: const Color(0xFFE5E5E5)),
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
                              border: Border.all(color: const Color(0xFFE5E5E5)),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.apple, size: 21, color: Colors.black),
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
                            MaterialPageRoute(builder: (_) => const SignInScreen()),
                          );
                        },
                        child: RichText(
                          textAlign: TextAlign.center,
                          text: TextSpan(
                            children: [
                              TextSpan(
                                text: 'Already have an account? ',
                                style: GoogleFonts.kanit(
                                  fontSize: 10,
                                  color: const Color(0xFFAAAAAA),
                                  fontWeight: FontWeight.w300,
                                ),
                              ),
                              TextSpan(
                                text: 'Sign in',
                                style: GoogleFonts.kanit(
                                  fontSize: 10,
                                  color: const Color(0xFF694A47),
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
        color: const Color(0xFF555555),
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
        style: GoogleFonts.kanit(fontSize: 11, color: const Color(0xFF444444)),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.kanit(
            fontSize: 10,
            color: const Color(0xFFB8B8B8),
            fontWeight: FontWeight.w300,
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFFE1E1E1)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF694A47)),
          ),
        ),
      ),
    );
  }
}