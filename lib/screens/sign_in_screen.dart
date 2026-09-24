import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sign_up_screen.dart';
import 'main_navigation_screen.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  bool rememberMe = false;
  bool obscurePassword = true;
  bool isLoading = false;

  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  // ============================================================
  // SIGN IN SUPABASE
  // ============================================================

  Future<void> signIn() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email dan password wajib diisi')),
      );
      return;
    }

    setState(() {
      isLoading = true;
    });

    try {
      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (!mounted) return;

      final user = response.user;

      if (user != null) {
        // Simpan pilihan "Remember me" supaya main.dart tau apa
        // sesi ini boleh dipertahankan atau harus di-clear tiap
        // kali aplikasi dibuka ulang.
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('remember_me', rememberMe);

        if (!mounted) return;

        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => const MainNavigationScreen(),
          ),
        );
      }
    } on AuthException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Terjadi kesalahan. Coba lagi.')),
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
          // =================================================
          // PLAIN BACKGROUND (CREAM)
          // =================================================
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(color: Color(0xFFFFF0D3)),
            ),
          ),

          // =================================================
          // FORM CARD -> ngisi sisa layar beneran
          // =================================================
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
                      // TITLE
                      Center(
                        child: Text(
                          'Welcome back',
                          style: GoogleFonts.darumadropOne(
                            color: const Color(0xFF694A47),
                            fontSize: 22,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 15),

                      _label('Email'),
                      const SizedBox(height: 3),
                      _textField(
                        controller: emailController,
                        hint: 'Enter Email',
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 9),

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
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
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
                      const SizedBox(height: 7),

                      // REMEMBER ME + FORGOT PASSWORD
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: Checkbox(
                                  value: rememberMe,
                                  activeColor: const Color(0xFF694A47),
                                  onChanged: (value) {
                                    setState(() {
                                      rememberMe = value ?? false;
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Remember me',
                                style: GoogleFonts.kanit(
                                  fontSize: 9,
                                  color: const Color(0xFF888888),
                                  fontWeight: FontWeight.w300,
                                ),
                              ),
                            ],
                          ),
                          GestureDetector(
                            onTap: () {
                              // TODO: forgot password flow (Supabase resetPasswordForEmail)
                            },
                            child: Text(
                              'Forgot password?',
                              style: GoogleFonts.kanit(
                                fontSize: 9,
                                color: const Color(0xFF694A47),
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 11),

                      // SIGN IN BUTTON
                      SizedBox(
                        width: double.infinity,
                        height: 38,
                        child: ElevatedButton(
                          onPressed: isLoading ? null : signIn,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF694A47),
                            disabledBackgroundColor: const Color(0xFFB9A29E),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          child: isLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  'Sign in',
                                  style: GoogleFonts.kanit(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w400,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 13),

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
                          const SizedBox(width: 18),
                          GestureDetector(
                            onTap: () {
                              // TODO: Apple sign in (Supabase OAuth)
                            },
                            child: Container(
                              width: 42,
                              height: 42,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                border: Border.all(color: const Color(0xFFE5E5E5)),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.apple, size: 23, color: Colors.black),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // DON'T HAVE ACCOUNT
                      Center(
                        child: GestureDetector(
                          onTap: () {
                            Navigator.pushReplacement(
                              context,
                              MaterialPageRoute(builder: (_) => const SignUpScreen()),
                            );
                          },
                          child: RichText(
                            textAlign: TextAlign.center,
                            text: TextSpan(
                              children: [
                                TextSpan(
                                  text: "Don't have an account? ",
                                  style: GoogleFonts.kanit(
                                    fontSize: 10,
                                    color: const Color(0xFFAAAAAA),
                                    fontWeight: FontWeight.w300,
                                  ),
                                ),
                                TextSpan(
                                  text: 'Sign up',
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