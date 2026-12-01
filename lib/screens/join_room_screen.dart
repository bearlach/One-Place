import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../services/oneplace_session.dart';
import '../services/room_feature_catalog.dart';
import '../services/room_refresh_notifier.dart';
import '../theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'family_room_screen.dart';

class _JoinRoomException implements Exception {
  const _JoinRoomException(this.key, {this.args});

  final String key;
  final Map<String, String>? args;
}

class JoinRoomScreen extends StatefulWidget {
  const JoinRoomScreen({super.key});

  @override
  State<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends State<JoinRoomScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;

  static Color get brown => AppColors.brown;
  static Color get lightBrown => AppColors.primary.withValues(alpha: 0.72);
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;
  static Color get lightBrownBg => AppColors.header;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _handleJoin() async {
    final code = _codeController.text.trim().toUpperCase();

    if (code.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('room.code_required'.tr())));
      return;
    }

    setState(() => _isLoading = true);

    try {
      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) throw const _JoinRoomException('room.login_required');

      Map<String, dynamic>? room;
      try {
        final rpcResult = await supabase.rpc(
          'oneplace_lookup_room_by_code',
          params: {'p_kode': code},
        );
        if (rpcResult is List && rpcResult.isNotEmpty) {
          room = Map<String, dynamic>.from(rpcResult.first as Map);
        } else if (rpcResult is Map<String, dynamic>) {
          room = rpcResult;
        }
      } catch (_) {
        room = await supabase
            .from('family_room')
            .select()
            .eq('kode', code)
            .maybeSingle();
      }

      if (room == null) {
        throw const _JoinRoomException('room.not_found');
      }

      final roomId = room['id_room'];
      final premiumAktif = OnePlaceSession.premiumAktifFromRow(room);
      final maxAllowed = OnePlaceSession.batasAnggotaFromRow(room);

      final currentCount =
          (room['member_count'] as num?)?.toInt() ??
          await OnePlaceSession.memberCount(roomId);

      if (currentCount >= maxAllowed) {
        throw _JoinRoomException(
          premiumAktif ? 'room.member_limit_premium' : 'room.member_limit_free',
          args: {'max': '$maxAllowed'},
        );
      }

      if (!mounted) return;
      final roomName =
          room['nama_room']?.toString() ?? 'room.default_name'.tr();
      final confirmed = await _showConfirmDialog(roomName);
      if (confirmed != true) {
        setState(() => _isLoading = false);
        return;
      }

      await OnePlaceSession.linkUserToRoom(roomId: roomId, userId: userId);
      RoomRefreshNotifier.bump();

      final memberCount = await OnePlaceSession.memberCount(roomId);
      final featuresList = RoomFeatureCatalog.normalizeIds(room['features']);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('room.joined'.tr(namedArgs: {'roomName': roomName})),
          ),
        );
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => FamilyRoomScreen(
              roomId: roomId,
              roomName: room!['nama_room'] ?? 'room.family_default_name'.tr(),
              enabledFeatureIds: featuresList,
              roomCode: room!['kode'],
              memberCount: memberCount,
              photoUrl: room!['photo_url'],
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Gagal gabung room: $e');
      if (mounted) {
        final pesan = e is _JoinRoomException
            ? e.key.tr(namedArgs: e.args ?? const <String, String>{})
            : 'room.join_failed'.tr();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(pesan)));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool?> _showConfirmDialog(String roomName) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cream,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'room.confirm_title'.tr(),
          style: GoogleFonts.kanit(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        content: Text(
          'room.confirm_body'.tr(namedArgs: {'roomName': roomName}),
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'cancel'.tr(),
              style: GoogleFonts.kanit(color: Colors.black54),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: brown,
              foregroundColor: Colors.white,
            ),
            child: Text('join_room'.tr(), style: GoogleFonts.kanit()),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: offWhite,
      body: Column(
        children: [
          // =========================================
          // HEADER
          // =========================================
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            decoration: BoxDecoration(
              color: cream,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(26),
                bottomRight: Radius.circular(26),
              ),
            ),
            child: Column(
              children: [
                SafeArea(
                  bottom: false,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: brown,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                      Text(
                        'join_room'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.black87,
                        ),
                      ),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.notifications_none_rounded,
                          size: 16,
                          color: brown,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // =========================================
          // CONTENT
          // =========================================
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 12),

                  // ---------- ILUSTRASI (Warna Coklat) ----------
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: lightBrownBg, // Coklat muda
                    ),
                    child: Icon(Icons.home_filled, size: 56, color: brown),
                  ),

                  const SizedBox(height: 20),

                  Text(
                    'room.join_title'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: brown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'room.join_hint'.tr(),
                    textAlign: TextAlign.center,
                    style: GoogleFonts.kanit(
                      fontSize: 12,
                      color: Colors.black54,
                      height: 1.4,
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ---------- ROOM CODE LABEL + INPUT ----------
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'room.code_label'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: brown,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: brown.withValues(alpha: 0.25)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.person_outline, size: 20, color: brown),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _codeController,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 6,
                            style: GoogleFonts.kanit(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: brown,
                            ),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              counterText: '',
                              hintText: 'room.code_hint'.tr(),
                              hintStyle: GoogleFonts.kanit(
                                fontSize: 14,
                                color: Colors.black38,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ---------- TOMBOL JOIN ROOM (Warna Coklat, Font Putih) ----------
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _handleJoin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brown, // Coklat
                        foregroundColor: Colors.white, // Font putih
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(25),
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
                              'join_room'.tr(),
                              style: GoogleFonts.kanit(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // ---------- TIPS BOX (Warna Coklat Muda, Font Coklat) ----------
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: lightBrownBg, // Coklat muda
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lightbulb_outline, size: 24, color: brown),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'room.no_code'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: brown,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'room.ask_invite'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
