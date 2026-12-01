import 'dart:async';

import 'package:flutter/material.dart';

import '../services/character_avatar_resolver.dart';
import '../services/character_catalog.dart';
import '../services/character_service.dart';
import '../services/oneplace_session.dart';
import '../services/push_notification_service.dart';
import '../services/room_refresh_notifier.dart';
import '../theme/app_theme.dart';
import '../widgets/character_avatar.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'sign_in_screen.dart';
import 'welcome_screen.dart';
import 'edit_profile_screen.dart';
import 'settings_screen.dart';
import 'premium_screen.dart';
import 'notification_screen.dart';
import 'family_room_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static Color get brown => AppColors.brown;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  CharacterCatalog? _characterCatalog;
  CharacterAvatarSource? _avatarSource;

  @override
  void initState() {
    super.initState();
    unawaited(_loadMyAvatar());
  }

  String? get _currentPhotoUrl {
    final user = Supabase.instance.client.auth.currentUser;
    return user?.userMetadata?['photo_url'] as String?;
  }

  Future<void> _loadMyAvatar() async {
    try {
      final catalog = await CharacterCatalog.load();
      final source = await CharacterService.instance.loadAvatarSource(
        photoUrl: _currentPhotoUrl,
        catalog: catalog,
      );
      if (!mounted) return;
      setState(() {
        _characterCatalog = catalog;
        _avatarSource = source;
      });
    } catch (error) {
      debugPrint('Gagal memuat avatar karakter Profil: $error');
    }
  }

  Widget _myAvatarWidget() {
    final source = _avatarSource;
    final catalog = _characterCatalog;
    final look = source?.look;
    if (look != null && catalog != null) {
      return CharacterAvatar(
        baseId: look.base,
        equippedItems: look.items,
        catalog: catalog,
        size: 80,
      );
    }

    final url = source?.url ?? _currentPhotoUrl;
    return url != null
        ? Image.network(url, fit: BoxFit.cover)
        : Container(
            color: AppColors.header,
            child: Icon(Icons.person_rounded, size: 40, color: brown),
          );
  }

  String _roleKey(String rawRole) =>
      rawRole == 'child' ? 'profile.role_child' : 'profile.role_parent';

  Future<void> _goToEditProfile() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );

    if (result == true && mounted) {
      setState(() {}); // refresh biar data terbaru (nama/foto) ke-load
      unawaited(_loadMyAvatar());
    }
  }

  Future<void> _goToMyRoom() async {
    try {
      final session = await OnePlaceSession.resolve();
      if (!mounted) return;
      if (session == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('room.not_found'.tr())));
        return;
      }
      final memberCount = await OnePlaceSession.memberCount(session.roomId);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FamilyRoomScreen(
            roomId: session.roomId,
            roomName: session.roomName,
            enabledFeatureIds: session.features,
            roomCode: session.roomCode,
            memberCount: memberCount,
            photoUrl: session.photoUrl,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Gagal buka room dari profil: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('home.room_load_failed'.tr())));
    }
  }

  Future<void> _goToPremium() async {
    try {
      final session = await OnePlaceSession.resolve();
      if (!mounted) return;

      if (session == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('room.not_found'.tr())));
        return;
      }

      final activated = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => PremiumScreen(
            roomId: session.roomId,
            roomName: session.roomName,
            isParent: session.isParent,
          ),
        ),
      );

      if (activated == true && mounted) {
        // Beranda ikut berubah saat paket premium aktif.
        RoomRefreshNotifier.bump();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('premium.payment_success'.tr())));
      }
    } catch (e) {
      debugPrint('Gagal buka premium dari profil: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('home.room_load_failed'.tr())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final isLoggedIn = user != null;

    String name = '';
    String role = '';

    if (isLoggedIn) {
      final metadata = user.userMetadata;
      name = metadata?['name'] as String? ?? 'profile.default_name'.tr();
      final rawRole = metadata?['role'] as String? ?? 'child';
      role = _roleKey(rawRole);
    }

    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(bottom: 40),
                decoration: BoxDecoration(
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
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipOval(child: _myAvatarWidget()),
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
                    style: GoogleFonts.kanit(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    'sign_in_to_manage'.tr(),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.kanit(
                      fontSize: 13,
                      color: Colors.black54,
                    ),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    'sign_in'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ] else ...[
                Text(
                  name,
                  style: GoogleFonts.kanit(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${role.tr()}  •  ${'family_member'.tr()}',
                  style: GoogleFonts.kanit(
                    fontSize: 13,
                    color: Colors.black54,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 16),

                OutlinedButton.icon(
                  onPressed: _goToEditProfile,
                  icon: Icon(Icons.edit_outlined, size: 18),
                  label: Text(
                    'edit_profile'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: brown,
                    side: BorderSide(color: brown, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 12,
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                _buildSectionTitle('account'.tr()),
                _buildMenuCard([
                  _buildMenuItem(
                    Icons.person_outline_rounded,
                    'personal_information'.tr(),
                    onTap: _goToEditProfile,
                  ),
                  Divider(height: 1, color: AppColors.divider, indent: 56),
                  _buildMenuItem(
                    Icons.notifications_none_rounded,
                    'notification'.tr(),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const NotificationScreen(),
                      ),
                    ),
                  ),
                ]),

                const SizedBox(height: 16),

                _buildSectionTitle('app'.tr()),
                _buildMenuCard([
                  _buildMenuItem(
                    Icons.workspace_premium_rounded,
                    'profile.upgrade_premium'.tr(),
                    onTap: _goToPremium,
                  ),
                  Divider(height: 1, color: AppColors.divider, indent: 56),
                  _buildMenuItem(
                    Icons.home_outlined,
                    'my_room'.tr(),
                    onTap: _goToMyRoom,
                  ),
                  Divider(height: 1, color: AppColors.divider, indent: 56),
                  _buildMenuItem(
                    Icons.settings_outlined,
                    'settings'.tr(),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const SettingsScreen(),
                        ),
                      );
                    },
                  ),
                  Divider(height: 1, color: AppColors.divider, indent: 56),
                  _buildMenuItem(
                    Icons.help_outline_rounded,
                    'help_support'.tr(),
                    onTap: () => showAboutDialog(
                      context: context,
                      applicationName: 'OnePlace',
                      applicationVersion: '1.0.0',
                      children: [
                        Text(
                          'help_support_body'.tr(),
                          style: GoogleFonts.kanit(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: AppColors.divider, indent: 56),
                  _buildLanguageSelector(),
                ]),

                const SizedBox(height: 24),

                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  child: GestureDetector(
                    onTap: () async {
                      await PushNotificationService.instance
                          .unregisterBeforeSignOut();
                      await Supabase.instance.client.auth.signOut();
                      if (context.mounted) {
                        Navigator.pushAndRemoveUntil(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const WelcomeScreen(),
                          ),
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
                          Icon(
                            Icons.logout_rounded,
                            size: 18,
                            color: Colors.red.shade700,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'log_out'.tr(),
                            style: GoogleFonts.kanit(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.red.shade700,
                            ),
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
        style: GoogleFonts.kanit(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.black45,
          letterSpacing: 1.2,
        ),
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
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildMenuItem(IconData icon, String label, {VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, size: 18, color: brown),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.kanit(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Colors.black87,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: Colors.black38, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageSelector() {
    final isIndonesian = context.locale.languageCode == 'id';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.language_rounded,
                  size: 18,
                  color: AppColors.brown,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'language'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Row(
            children: [
              Expanded(
                child: _languageOption('Indonesia', isIndonesian, () async {
                  await context.setLocale(const Locale('id'));
                  await PushNotificationService.instance.onLocaleChanged('id');
                }),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _languageOption('English', !isIndonesian, () async {
                  await context.setLocale(const Locale('en'));
                  await PushNotificationService.instance.onLocaleChanged('en');
                }),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _languageOption(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.brown : AppColors.cream,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.brown : AppColors.divider,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: GoogleFonts.kanit(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? Colors.white : Colors.black54,
            ),
          ),
        ),
      ),
    );
  }
}
