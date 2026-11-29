import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

import '../theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'main_navigation_screen.dart';
import 'sign_in_screen.dart';
import 'sign_up_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  String _selected = 'signup';

  void _handleTap(String target) {
    if (_selected == target) {
      if (target == 'signin') {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SignInScreen()),
        );
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SignUpScreen()),
        );
      }
    } else {
      setState(() {
        _selected = target;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
      ),
      child: Scaffold(
        body: Stack(
          children: [
            // Background
            Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(color: AppColors.cream),
            ),

            // Bottom Gradient
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 220,
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.cream.withOpacity(0),
                      AppColors.cream.withOpacity(0.6),
                    ],
                  ),
                ),
              ),
            ),

            SafeArea(
              child: Column(
                children: [
                  // Later Button
                  Padding(
                    padding: const EdgeInsets.only(left: 24, top: 8),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          overlayColor: Colors.transparent,
                        ),
                        onPressed: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const MainNavigationScreen(),
                            ),
                          );
                        },
                        child: Text(
                          'auth.later'.tr(),
                          style: GoogleFonts.kanit(
                            color: AppColors.brown,
                            fontSize: 16,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Center Text
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'auth.welcome_back'.tr(),
                            textAlign: TextAlign.center,
                            style: GoogleFonts.darumadropOne(
                              color: AppColors.brown,
                              fontSize: 30,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'auth.welcome_subtitle'.tr(),
                            textAlign: TextAlign.center,
                            style: GoogleFonts.kanit(
                              color: AppColors.brown,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Sliding Toggle
                  Padding(
                    padding: const EdgeInsets.only(
                      left: 24,
                      right: 24,
                      bottom: 24,
                    ),
                    child: Container(
                      height: 52,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(.35),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          return Stack(
                            children: [
                              AnimatedAlign(
                                duration: const Duration(milliseconds: 250),
                                curve: Curves.easeInOut,
                                alignment: _selected == 'signin'
                                    ? Alignment.centerLeft
                                    : Alignment.centerRight,
                                child: Container(
                                  width: (constraints.maxWidth / 2 - 4).clamp(
                                    0.0,
                                    double.infinity,
                                  ),
                                  margin: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: AppColors.brown,
                                    borderRadius: BorderRadius.circular(28),
                                  ),
                                ),
                              ),

                              Row(
                                children: [
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () => _handleTap('signin'),
                                      child: Center(
                                        child: AnimatedDefaultTextStyle(
                                          duration: const Duration(
                                            milliseconds: 250,
                                          ),
                                          style: GoogleFonts.kanit(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                            fontStyle: FontStyle.normal,
                                            letterSpacing: 0.5,
                                            color: _selected == 'signin'
                                                ? Colors.white
                                                : AppColors.brown,
                                          ),
                                          child: Text('sign_in'.tr()),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: GestureDetector(
                                      onTap: () => _handleTap('signup'),
                                      child: Center(
                                        child: AnimatedDefaultTextStyle(
                                          duration: const Duration(
                                            milliseconds: 250,
                                          ),
                                          style: GoogleFonts.kanit(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                            letterSpacing: 0.5,
                                            color: _selected == 'signup'
                                                ? Colors.white
                                                : AppColors.brown,
                                          ),
                                          child: Text('sign_up'.tr()),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
