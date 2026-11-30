import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/premium_screen.dart';
import '../theme/app_theme.dart';

class FeatureLockedScreen extends StatelessWidget {
  const FeatureLockedScreen({
    super.key,
    required this.featureLabel,
    required this.roomId,
    required this.roomName,
    required this.isParent,
    this.message,
    this.onUnlocked,
  });

  final String featureLabel;
  final dynamic roomId;
  final String roomName;
  final bool isParent;
  final String? message;
  final VoidCallback? onUnlocked;

  String get _body {
    if (message != null && message!.isNotEmpty) return message!;
    final args = {'feature': featureLabel};
    return isParent
        ? 'feature_locked.parent_body'.tr(namedArgs: args)
        : 'feature_locked.child_body'.tr(namedArgs: args);
  }

  Future<void> _upgrade(BuildContext context) async {
    final activated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PremiumScreen(
          roomId: roomId,
          roomName: roomName,
          isParent: isParent,
        ),
      ),
    );
    if (activated == true) onUnlocked?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.offWhite,
      appBar: AppBar(
        backgroundColor: AppColors.cream,
        elevation: 0,
        iconTheme: IconThemeData(color: AppColors.brown),
        title: Text(
          'feature_locked.title'.tr(),
          style: GoogleFonts.kanit(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.brown,
          ),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock_rounded,
                  size: 34,
                  color: AppColors.brown,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                featureLabel,
                textAlign: TextAlign.center,
                style: GoogleFonts.kanit(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _body,
                textAlign: TextAlign.center,
                style: GoogleFonts.kanit(
                  fontSize: 12,
                  height: 1.4,
                  color: Colors.black54,
                ),
              ),
              if (isParent) ...[
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brown,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: const Icon(Icons.workspace_premium_rounded, size: 16),
                  label: Text(
                    'premium.upgrade_family'.tr(),
                    style: GoogleFonts.kanit(fontSize: 12),
                  ),
                  onPressed: () => _upgrade(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
