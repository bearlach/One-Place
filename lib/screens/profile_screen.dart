import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sign_in_screen.dart';
import 'welcome_screen.dart';
import 'edit_profile_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const Color brown = Color(0xFF694A47);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);

  Future<void> _goToEditProfile() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );

    if (result == true && mounted) {
      setState(() {}); // refresh biar data terbaru (nama/foto) ke-load
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final isLoggedIn = user != null;

    String name = '';
    String role = '';
    String? photoUrl;

    if (isLoggedIn) {
      final metadata = user.userMetadata;
      name = metadata?['name'] as String? ?? 'User';
      final rawRole = metadata?['role'] as String? ?? 'child';
      role = rawRole == 'child' ? 'Child' : 'Parent';
      photoUrl = metadata?['photo_url'] as String?;
    }

    final isIndonesian = context.locale.languageCode == 'id';

    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(bottom: 40),
                decoration: const BoxDecoration(
                  color: cream,
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(32),
                    bottomRight: Radius.circular(32),
                  ),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 20),
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: photoUrl != null
                            ? Image.network(photoUrl, fit: BoxFit.cover)
                            : Container(
                                color: const Color(0xFFF0E4DC),
                                child: Icon(Icons.person_rounded, size: 40, color: brown),
                              ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              if (!isLoggedIn) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    'youre_not_signed_in'.tr(),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.kanit(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black87),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    'sign_in_to_manage'.tr(),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.kanit(fontSize: 13, color: Colors.black54),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SignInScreen()),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brown,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                  child: Text(
                    'sign_in'.tr(),
                    style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ),
              ] else ...[
                Text(
                  name,
                  style: GoogleFonts.kanit(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.black87),
                ),
                const SizedBox(height: 4),
                Text(
                  '$role  •  ${'family_member'.tr()}',
                  style: GoogleFonts.kanit(fontSize: 13, color: Colors.black54, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 16),

                OutlinedButton.icon(
                  onPressed: _goToEditProfile,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(
                    'edit_profile'.tr(),
                    style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: brown,
                    side: const BorderSide(color: brown, width: 1.5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                ),

                const SizedBox(height: 24),

                _buildSectionTitle('account'.tr()),
                _buildMenuCard([
                  _buildMenuItem(Icons.person_outline_rounded, 'personal_information'.tr()),
                  const Divider(height: 1, color: Color(0xFFF0F0F0), indent: 56),
                  _buildMenuItem(Icons.notifications_none_rounded, 'notification'.tr()),
                ]),

                const SizedBox(height: 16),

                _buildSectionTitle('app'.tr()),
                _buildMenuCard([
                  _buildMenuItem(Icons.home_outlined, 'my_room'.tr()),
                  const Divider(height: 1, color: Color(0xFFF0F0F0), indent: 56),
                  _buildMenuItem(Icons.settings_outlined, 'settings'.tr()),
                  const Divider(height: 1, color: Color(0xFFF0F0F0), indent: 56),
                  _buildMenuItem(Icons.help_outline_rounded, 'help_support'.tr()),
                  const Divider(height: 1, color: Color(0xFFF0F0F0), indent: 56),
                  InkWell(
                    onTap: () {
                      final newLocale = isIndonesian ? const Locale('en') : const Locale('id');
                      context.setLocale(newLocale);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: cream, borderRadius: BorderRadius.circular(8)),
                            child: const Icon(Icons.language_rounded, size: 18, color: brown),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'language'.tr(),
                              style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.black87),
                            ),
                          ),
                          Text(
                            isIndonesian ? 'Indonesia' : 'English',
                            style: GoogleFonts.kanit(fontSize: 12, color: Colors.black45),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, color: Colors.black38, size: 20),
                        ],
                      ),
                    ),
                  ),
                ]),

                const SizedBox(height: 24),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  child: GestureDetector(
                    onTap: () async {
                      await Supabase.instance.client.auth.signOut();
                      if (context.mounted) {
                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(builder: (_) => const WelcomeScreen()),
                          (route) => false,
                        );
                      }
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.red.shade100),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.logout_rounded, size: 18, color: Colors.red.shade700),
                          const SizedBox(width: 8),
                          Text(
                            'log_out'.tr(),
                            style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.red.shade700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Text(
        title.toUpperCase(),
        style: GoogleFonts.kanit(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.black45, letterSpacing: 1.2),
      ),
    );
  }

  Widget _buildMenuCard(List<Widget> children) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildMenuItem(IconData icon, String label) {
    return InkWell(
      onTap: () {
        // TODO: navigasi sesuai menu
      },
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: cream, borderRadius: BorderRadius.circular(8)),
              child: Icon(icon, size: 18, color: brown),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w500, color: Colors.black87),
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.black38, size: 20),
          ],
        ),
      ),
    );
  }
}