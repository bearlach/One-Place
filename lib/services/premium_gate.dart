import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/premium_screen.dart';
import '../theme/app_theme.dart';

Future<bool> showPremiumRequiredDialog(
  BuildContext context, {
  required dynamic roomId,
  required String roomName,
  required bool isParent,
  String message = 'premium.gate.default_message',
  String? upgradeLabel,
}) async {
  final body = message == 'premium.gate.default_message'
      ? 'premium.gate.default_message'.tr()
      : message;

  final upgrade = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: Colors.white,
      title: Row(
        children: [
          Icon(Icons.lock_rounded, size: 18, color: AppColors.accent),
          const SizedBox(width: 8),
          Text(
            'premium.gate.title'.tr(),
            style: GoogleFonts.kanit(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.brown,
            ),
          ),
        ],
      ),
      content: Text(body, style: GoogleFonts.kanit(fontSize: 12, height: 1.4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(
            'auth.later'.tr(),
            style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brown,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(
            upgradeLabel ?? 'premium.upgrade'.tr(),
            style: GoogleFonts.kanit(fontSize: 12),
          ),
        ),
      ],
    ),
  );

  if (upgrade != true || !context.mounted) return false;
  final activated = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) =>
          PremiumScreen(roomId: roomId, roomName: roomName, isParent: isParent),
    ),
  );
  return activated == true;
}
