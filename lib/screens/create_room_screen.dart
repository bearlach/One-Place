import 'dart:math';

import '../theme/app_theme.dart';
import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/oneplace_session.dart';
import '../services/room_feature_catalog.dart';
import '../services/room_refresh_notifier.dart';
import 'app_bottom_nav.dart';
import 'family_room_screen.dart';
import 'main_navigation_screen.dart';

class CreateRoomScreen extends StatefulWidget {
  const CreateRoomScreen({super.key});

  @override
  State<CreateRoomScreen> createState() => _CreateRoomScreenState();
}

class _CreateRoomScreenState extends State<CreateRoomScreen> {
  final TextEditingController roomNameController = TextEditingController();
  Uint8List? _photoBytes;
  bool _isLoading = false;

  static Color get brown => AppColors.brown;
  static Color get teal => AppColors.teal;
  static Color get cream => AppColors.offWhite;

  final List<String> _selectedFeatureIds = RoomFeatureCatalog.alwaysOnIds;

  @override
  void dispose() {
    roomNameController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      setState(() => _photoBytes = bytes);
    } catch (e) {
      debugPrint('Gagal ambil foto: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('room.photo_pick_failed'.tr())));
      }
    }
  }

  String _generateRoomCode() {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final rand = Random();
    return List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  List<RoomFeatureDefinition> get _remainingFeatures {
    return RoomFeatureCatalog.forNewRoom
        .where((feature) => !_selectedFeatureIds.contains(feature.id))
        .toList();
  }

  Future<void> _handleCreate() async {
    final roomName = roomNameController.text.trim();

    if (roomName.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('room.name_required'.tr())));
      return;
    }

    setState(() => _isLoading = true);

    try {
      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('room.login_required'.tr());

      final roomCode = _generateRoomCode();
      final featuresList = _selectedFeatureIds.toList();

      final roomResponse = await supabase
          .from('family_room')
          .insert({
            'nama_room': roomName,
            'kode': roomCode,
            'id_admin': userId,
            'photo_url': null,
            'features': featuresList,
          })
          .select()
          .single();

      final roomId = roomResponse['id_room'];

      // Room sudah tersimpan. Mulai dari sini kegagalan apa pun tidak boleh
      // dilaporkan sebagai "gagal membuat room", karena room tetap ada.
      await OnePlaceSession.linkUserToRoom(roomId: roomId, userId: userId);
      RoomRefreshNotifier.bump();

      String? photoUrl;
      if (_photoBytes != null) {
        final fileName =
            'gallery/$roomId/$userId/room_${DateTime.now().millisecondsSinceEpoch}.jpg';
        try {
          await supabase.storage
              .from('room-photos')
              .uploadBinary(fileName, _photoBytes!);
          photoUrl = supabase.storage
              .from('room-photos')
              .getPublicUrl(fileName);
          await supabase
              .from('family_room')
              .update({'photo_url': photoUrl})
              .eq('id_room', roomId);
        } catch (e) {
          debugPrint('Gagal upload foto room (room tetap dibuat): $e');
          photoUrl = null;
        }
      }

      int memberCount;
      try {
        memberCount = await OnePlaceSession.memberCount(roomId);
      } catch (e) {
        debugPrint('Gagal hitung anggota room: $e');
        memberCount = 1;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('room.created'.tr(namedArgs: {'code': roomCode})),
          ),
        );
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => FamilyRoomScreen(
              roomId: roomId,
              roomName: roomName,
              enabledFeatureIds: featuresList,
              roomCode: roomCode,
              memberCount: memberCount,
              photoUrl: photoUrl,
            ),
          ),
        );
      }
    } catch (e) {
      debugPrint('Gagal membuat room: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('room.create_failed'.tr())));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _handleNavTap(int index) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Localizations.override(
      context: context,
      locale: const Locale('en', 'US'),
      delegates: const [
        DefaultMaterialLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      child: Scaffold(
      backgroundColor: brown,
      bottomNavigationBar: AppBottomNav(currentIndex: 0, onTap: _handleNavTap),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // =================================================
            // HEADER
            // =================================================
            Container(
              color: cream,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: const Icon(
                      Icons.arrow_back_ios_new,
                      size: 16,
                      color: Colors.black,
                    ),
                  ),
                  Text(
                    'create_room'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
                    ),
                  ),
                  const Icon(
                    Icons.notifications_none,
                    size: 20,
                    color: Colors.black,
                  ),
                ],
              ),
            ),

            // =================================================
            // ROOM NAME (BROWN, di atas background cream)
            // =================================================
            Container(
              color: cream,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: brown,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(22),
                    topRight: Radius.circular(22),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'room.name_label'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 11,
                        fontWeight: FontWeight.w400,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: cream,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextField(
                          controller: roomNameController,
                          style: GoogleFonts.kanit(
                            fontSize: 11,
                            color: Colors.black,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            isCollapsed: true,
                            contentPadding: EdgeInsets.zero,
                            hintText: 'room.name_hint'.tr(),
                            hintStyle: GoogleFonts.kanit(
                              fontSize: 11,
                              color: AppColors.textHint,
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // =================================================
            // SISA KONTEN (TEAL) -> numpuk dikit ke atas biar nutupin garis tipis rendering
            // =================================================
            Expanded(
              child: Transform.translate(
                offset: const Offset(0, -2),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: teal,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(22),
                      topRight: Radius.circular(22),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'room.icon_label'.tr(),
                          style: GoogleFonts.kanit(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: Colors.black,
                          ),
                        ),
                        const SizedBox(height: 10),

                        Row(
                          children: [
                            Column(
                              children: [
                                GestureDetector(
                                  onTap: _pickPhoto,
                                  child: Container(
                                    width: 56,
                                    height: 56,
                                    decoration: BoxDecoration(
                                      color: cream,
                                      shape: BoxShape.circle,
                                    ),
                                    child: _photoBytes == null
                                        ? const Icon(
                                            Icons.add,
                                            size: 22,
                                            color: Colors.black,
                                          )
                                        : ClipOval(
                                            child: Image.memory(
                                              _photoBytes!,
                                              width: 56,
                                              height: 56,
                                              fit: BoxFit.cover,
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'photo'.tr(),
                                  style: GoogleFonts.kanit(
                                    fontSize: 9,
                                    color: Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _photoBytes == null
                                  ? 'gallery_add_photo'.tr()
                                  : 'room.photo_selected'.tr(),
                              style: GoogleFonts.kanit(
                                fontSize: 11,
                                color: Colors.black87,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        Text(
                          'features'.tr(),
                          style: GoogleFonts.kanit(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: Colors.black,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'room.features_hint'.tr(),
                          style: GoogleFonts.kanit(
                            fontSize: 9,
                            color: Colors.black54,
                          ),
                        ),
                        const SizedBox(height: 10),

                        _remainingFeatures.isEmpty
                            ? Container(
                                width: double.infinity,
                                height: 40,
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
                                decoration: BoxDecoration(
                                  color: cream,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  'room.all_features_selected'.tr(),
                                  style: GoogleFonts.kanit(
                                    fontSize: 11,
                                    color: Colors.black45,
                                  ),
                                ),
                              )
                            : PopupMenuButton<String>(
                                padding: EdgeInsets.zero,
                                color: cream,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                onSelected: (id) {
                                  setState(() {
                                    _selectedFeatureIds.add(id);
                                  });
                                },
                                itemBuilder: (context) => _remainingFeatures
                                    .map(
                                      (feature) => PopupMenuItem<String>(
                                        value: feature.id,
                                        child: Text(
                                          feature.label,
                                          style: GoogleFonts.kanit(
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                child: Container(
                                  width: double.infinity,
                                  height: 40,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cream,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'room.choose_features'.tr(),
                                        style: GoogleFonts.kanit(
                                          fontSize: 11,
                                          color: Colors.black54,
                                          fontWeight: FontWeight.w300,
                                        ),
                                      ),
                                      const Icon(
                                        Icons.keyboard_arrow_down,
                                        size: 18,
                                        color: Colors.black54,
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                        const SizedBox(height: 8),

                        ..._selectedFeatureIds.map(
                          (id) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Container(
                              width: double.infinity,
                              height: 40,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                color: cream,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    RoomFeatureCatalog.labelOf(id),
                                    style: GoogleFonts.kanit(
                                      fontSize: 11,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  RoomFeatureCatalog.isAlwaysOn(id)
                                      ? const SizedBox(width: 15)
                                      : GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              _selectedFeatureIds.remove(id);
                                            });
                                          },
                                          child: const Icon(
                                            Icons.close,
                                            size: 15,
                                            color: Colors.black45,
                                          ),
                                        ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        Align(
                          alignment: Alignment.centerRight,
                          child: SizedBox(
                            width: 90,
                            height: 34,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _handleCreate,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: cream,
                                foregroundColor: Colors.black,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.black,
                                      ),
                                    )
                                  : Text(
                                      'room.create'.tr(),
                                      style: GoogleFonts.kanit(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }
}
