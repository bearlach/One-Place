import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_screen.dart';
import 'study_screen.dart';
import 'chores_screen.dart';
import 'location_screen.dart';
import 'emergency_screen.dart';
import 'group_chat_screen.dart';
import 'reward_screen.dart';
import 'premium_screen.dart';
import 'character_customization_screen.dart';

class RoomFeature {
  final String id;
  final String label;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;

  RoomFeature({
    required this.id,
    required this.label,
    required this.icon,
    required this.iconColor,
    required this.onTap,
  });
}

class FamilyRoomScreen extends StatefulWidget {
  const FamilyRoomScreen({
    super.key,
    required this.roomId,
    required this.roomName,
    required this.enabledFeatureIds,
    this.roomCode,
    this.memberCount = 1,
    this.photoUrl,
  });

  final dynamic roomId;
  final String roomName;
  final List<String> enabledFeatureIds;
  final String? roomCode;
  final int memberCount;
  final String? photoUrl;

  @override
  State<FamilyRoomScreen> createState() => _FamilyRoomScreenState();
}

class _FamilyRoomScreenState extends State<FamilyRoomScreen> {
  static const Color brown = Color(0xFF694A47);
  static const Color teal = Color(0xFF96C1C5);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);
  static const Color gold = Color(0xFFE3B23C);

  late String _roomName;
  String? _photoUrl;
  bool _isUploadingPhoto = false;

  late List<String> _enabledFeatureIds;
  bool _isAddingFeature = false;

  bool _isPremium = false;
  DateTime? _premiumExpiresAt;
  bool _isLoadingPremium = true;

  static const Map<String, String> _iconColumns = {
    'study': 'study_icon_url',
    'chores': 'chore_icon_url',
    'location': 'location_icon_url',
    'emergency': 'emergency_icon_url',
  };

  Map<String, String?> _featureIconUrls = {};
  String? _uploadingFeatureId;

  @override
  void initState() {
    super.initState();

    _roomName = widget.roomName;
    _photoUrl = widget.photoUrl;
    _enabledFeatureIds = List<String>.from(widget.enabledFeatureIds);

    _loadFeatureIcons();
    _loadPremiumStatus();
  }

  bool get _isParent {
    final user = Supabase.instance.client.auth.currentUser;
    final role = user?.userMetadata?['role'] as String? ?? 'child';
    return role == 'parents';
  }

  Future<void> _loadPremiumStatus() async {
    try {
      final result = await Supabase.instance.client
          .from('family_room')
          .select('is_premium, premium_expires_at')
          .eq('id_room', widget.roomId)
          .maybeSingle();

      if (!mounted) return;

      bool premium = result?['is_premium'] == true;
      final expiresAtRaw = result?['premium_expires_at'] as String?;
      final expiresAt = expiresAtRaw != null ? DateTime.tryParse(expiresAtRaw) : null;

      // Kalau premium udah lewat masa berlakunya, anggap nggak
      // premium lagi di tampilan, dan sekalian bersihkan di database
      // biar konsisten buat pengecekan di layar lain (misal
      // JoinRoomScreen) yang cuma baca kolom 'is_premium'.
      if (premium && expiresAt != null && expiresAt.isBefore(DateTime.now())) {
        premium = false;
        Supabase.instance.client
            .from('family_room')
            .update({'is_premium': false})
            .eq('id_room', widget.roomId)
            .then((_) {}, onError: (_) {});
      }

      setState(() {
        _isPremium = premium;
        _premiumExpiresAt = expiresAt;
        _isLoadingPremium = false;
      });
    } catch (e) {
      debugPrint('Gagal load status premium: $e');
      if (mounted) setState(() => _isLoadingPremium = false);
    }
  }

  Future<void> _goToPremiumScreen() async {
    final activated = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PremiumScreen(
          roomId: widget.roomId,
          roomName: _roomName,
          isParent: _isParent,
        ),
      ),
    );

    if (activated == true) {
      _loadPremiumStatus();
    }
  }

  Future<void> _loadFeatureIcons() async {
    try {
      final columns = _iconColumns.values.join(', ');
      final result = await Supabase.instance.client
          .from('family_room')
          .select(columns)
          .eq('id_room', widget.roomId)
          .maybeSingle();

      if (!mounted || result == null) return;

      final loaded = <String, String?>{};
      _iconColumns.forEach((featureId, columnName) {
        loaded[featureId] = result[columnName] as String?;
      });

      setState(() {
        _featureIconUrls = loaded;
      });
    } catch (e) {
      debugPrint('Gagal load feature icons: $e');
    }
  }

  Future<void> _pickAndUploadFeatureIcon(String featureId) async {
    final columnName = _iconColumns[featureId];
    if (columnName == null) return;

    try {
      final picker = ImagePicker();

      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (picked == null) return;

      setState(() => _uploadingFeatureId = featureId);

      final Uint8List bytes = await picked.readAsBytes();

      final fileName =
          '${featureId}_icon_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final supabase = Supabase.instance.client;

      await supabase.storage
          .from('room-photos')
          .uploadBinary(fileName, bytes);

      final newUrl = supabase.storage
          .from('room-photos')
          .getPublicUrl(fileName);

      await supabase
          .from('family_room')
          .update({columnName: newUrl})
          .eq('id_room', widget.roomId);

      if (!mounted) return;

      setState(() {
        _featureIconUrls = {
          ..._featureIconUrls,
          featureId: newUrl,
        };
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal ganti icon: $e',
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingFeatureId = null);
    }
  }

  Future<void> _addFeature(String featureId) async {
    setState(() => _isAddingFeature = true);

    try {
      final updated = [..._enabledFeatureIds, featureId];

      final result = await Supabase.instance.client
          .from('family_room')
          .update({'features': updated})
          .eq('id_room', widget.roomId)
          .select();

      if (result.isEmpty) {
        throw Exception('Tidak ada data yang terupdate (cek izin RLS)');
      }

      if (!mounted) return;

      setState(() {
        _enabledFeatureIds = updated;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fitur berhasil ditambahkan',
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal menambah fitur: $e',
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isAddingFeature = false);
    }
  }

  Future<void> _removeFeature(String featureId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        title: Text(
          'Hapus Fitur',
          style: GoogleFonts.kanit(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: Text(
          'Fitur ini akan dihapus dari room. Yakin?',
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Batal',
              style: GoogleFonts.kanit(
                fontSize: 11,
                color: Colors.black54,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Hapus',
              style: GoogleFonts.kanit(
                fontSize: 11,
                color: Colors.red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isAddingFeature = true);

    try {
      final updated =
          _enabledFeatureIds.where((id) => id != featureId).toList();

      final result = await Supabase.instance.client
          .from('family_room')
          .update({'features': updated})
          .eq('id_room', widget.roomId)
          .select();

      if (result.isEmpty) {
        throw Exception('Tidak ada data yang terupdate (cek izin RLS)');
      }

      if (!mounted) return;

      setState(() {
        _enabledFeatureIds = updated;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fitur berhasil dihapus',
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal menghapus fitur: $e',
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isAddingFeature = false);
    }
  }

  Future<void> _pickAndUploadPhoto() async {
    try {
      final picker = ImagePicker();

      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (picked == null) return;

      setState(() {
        _isUploadingPhoto = true;
      });

      final Uint8List bytes = await picked.readAsBytes();

      final fileName =
          'room_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final supabase = Supabase.instance.client;

      await supabase.storage
          .from('room-photos')
          .uploadBinary(fileName, bytes);

      final newUrl = supabase.storage
          .from('room-photos')
          .getPublicUrl(fileName);

      await supabase
          .from('family_room')
          .update({
            'photo_url': newUrl,
          })
          .eq('id_room', widget.roomId);

      if (!mounted) return;

      setState(() {
        _photoUrl = newUrl;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal ganti foto: $e',
              style: GoogleFonts.kanit(
                fontSize: 11,
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
        });
      }
    }
  }

  Future<void> _editRoomName() async {
    final controller = TextEditingController(
      text: _roomName,
    );

    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        title: Text(
          'Edit Nama Room',
          style: GoogleFonts.kanit(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: GoogleFonts.kanit(
            fontSize: 12,
          ),
          decoration: InputDecoration(
            hintText: 'Nama room',
            hintStyle: GoogleFonts.kanit(
              fontSize: 12,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Batal',
              style: GoogleFonts.kanit(
                fontSize: 11,
                color: Colors.black54,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(
                context,
                controller.text.trim(),
              );
            },
            child: Text(
              'Simpan',
              style: GoogleFonts.kanit(
                fontSize: 11,
                color: brown,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (newName == null ||
        newName.isEmpty ||
        newName == _roomName) {
      return;
    }

    try {
      await Supabase.instance.client
          .from('family_room')
          .update({
            'nama_room': newName,
          })
          .eq('id_room', widget.roomId);

      if (!mounted) return;

      setState(() {
        _roomName = newName;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Gagal update nama: $e',
              style: GoogleFonts.kanit(
                fontSize: 11,
              ),
            ),
          ),
        );
      }
    }
  }

  void _copyRoomCode() {
    if (widget.roomCode == null) return;

    Clipboard.setData(
      ClipboardData(
        text: widget.roomCode!,
      ),
    );

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Kode room berhasil disalin',
          style: GoogleFonts.kanit(
            fontSize: 11,
          ),
        ),
      ),
    );
  }

  List<RoomFeature> _allFeatures(
    BuildContext context,
  ) =>
      [
        RoomFeature(
          id: 'group_chat',
          label: 'Group Chat',
          icon: Icons.chat_bubble_rounded,
          iconColor: brown,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GroupChatScreen(
                  roomId: widget.roomId,
                  roomName: _roomName,
                  roomPhotoUrl: _photoUrl,
                  memberNames: const {},
                  memberPhotos: const {},
                ),
              ),
            );
          },
        ),
        RoomFeature(
          id: 'study',
          label: 'Study & Nilai',
          icon: Icons.menu_book_rounded,
          iconColor: teal,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => StudyScreen(
                  roomId: widget.roomId,
                ),
              ),
            );
          },
        ),
        RoomFeature(
          id: 'chores',
          label: 'Chores & Tugas',
          icon: Icons.checklist_rounded,
          iconColor: brown,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ChoresScreen(
                  roomId: widget.roomId,
                ),
              ),
            );
          },
        ),
        RoomFeature(
          id: 'location',
          label: 'Lokasi Keluarga',
          icon: Icons.location_on_rounded,
          iconColor: teal,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => LocationScreen(
                  roomId: widget.roomId,
                ),
              ),
            );
          },
        ),
        RoomFeature(
          id: 'emergency',
          label: 'Tombol Darurat',
          icon: Icons.warning_amber_rounded,
          iconColor: Colors.red,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => EmergencyScreen(
                  roomId: widget.roomId,
                ),
              ),
            );
          },
        ),
        RoomFeature(
          id: 'reward',
          label: 'Reward',
          icon: Icons.emoji_events_rounded,
          iconColor: teal,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RewardScreen(
                  roomId: widget.roomId,
                ),
              ),
            );
          },
        ),
        RoomFeature(
          id: 'character',
          label: 'Karakter',
          icon: Icons.face_retouching_natural_rounded,
          iconColor: gold,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CharacterCustomizationScreen(
                  roomId: widget.roomId,
                ),
              ),
            );
          },
        ),
      ];

  Widget _buildFeatureIcon(RoomFeature feature) {
    final customUrl = _featureIconUrls[feature.id];

    if (customUrl != null) {
      return Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          image: DecorationImage(
            image: NetworkImage(customUrl),
            fit: BoxFit.cover,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: feature.iconColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        feature.icon,
        size: 18,
        color: feature.iconColor,
      ),
    );
  }

  // ============================================================
  // Banner upgrade Premium.
  // Cuma muncul buat orang tua, selama room belum premium.
  // ============================================================
  Widget _buildPremiumBanner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: _goToPremiumScreen,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [gold, brown],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: gold.withOpacity(0.25),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Upgrade ke Premium',
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Sampai 6 anggota + fitur Karakter',
                      style: GoogleFonts.kanit(
                        fontSize: 9.5,
                        color: Colors.white.withOpacity(0.85),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allFeatures = _allFeatures(context);

    // Fitur Karakter cuma boleh tampil/ditambah selama room premium.
    // Kalau premium-nya habis, fitur ini otomatis disembunyikan lagi
    // dari daftar tanpa perlu dihapus dari 'enabledFeatureIds' --
    // begitu di-upgrade lagi, fiturnya langsung muncul lagi sendiri.
    final features = allFeatures
        .where(
          (f) =>
              (f.id == 'group_chat' || _enabledFeatureIds.contains(f.id)) &&
              (f.id != 'character' || _isPremium),
        )
        .toList();

    final availableToAdd = allFeatures
        .where(
          (f) =>
              f.id != 'group_chat' &&
              !_enabledFeatureIds.contains(f.id) &&
              (f.id != 'character' || _isPremium),
        )
        .toList();

    final showAddSection = _isParent && availableToAdd.isNotEmpty;
    final showPremiumBanner = _isParent && !_isLoadingPremium && !_isPremium;

    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: double.infinity,
                  height: 80,
                  decoration: const BoxDecoration(
                    color: cream,
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(24),
                      bottomRight: Radius.circular(24),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius:
                                  BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                              color: brown,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (_isPremium)
                          GestureDetector(
                            onTap: _isParent ? _goToPremiumScreen : null,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                color: gold.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.workspace_premium_rounded, size: 13, color: gold),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Premium',
                                    style: GoogleFonts.kanit(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: gold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius:
                                BorderRadius.circular(8),
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              const Icon(
                                Icons.notifications_none_rounded,
                                size: 20,
                                color: brown,
                              ),
                              Positioned(
                                top: -2,
                                right: -2,
                                child: Container(
                                  width: 6,
                                  height: 6,
                                  decoration:
                                      const BoxDecoration(
                                    color: Colors.redAccent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  bottom: -28,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: GestureDetector(
                      onTap: _isUploadingPhoto
                          ? null
                          : _pickAndUploadPhoto,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              border: Border.all(
                                color: Colors.white,
                                width: 3,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black
                                      .withOpacity(0.08),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: _photoUrl != null
                                  ? Image.network(
                                      _photoUrl!,
                                      fit: BoxFit.cover,
                                    )
                                  : Container(
                                      color:
                                          const Color(0xFFF0E4DC),
                                      child: const Icon(
                                        Icons.house_rounded,
                                        size: 28,
                                        color: brown,
                                      ),
                                    ),
                            ),
                          ),
                          if (_isUploadingPhoto)
                            const Positioned.fill(
                              child: Center(
                                child:
                                    CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: brown,
                                ),
                              ),
                            ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              padding:
                                  const EdgeInsets.all(5),
                              decoration:
                                  const BoxDecoration(
                                color: brown,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.edit_rounded,
                                size: 11,
                                color: Colors.white,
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
            const SizedBox(height: 45),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
              ),
              child: GestureDetector(
                onTap: _editRoomName,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius:
                        BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color:
                            Colors.black.withOpacity(0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _roomName,
                              style: GoogleFonts.kanit(
                                fontSize: 15,
                                fontWeight:
                                    FontWeight.w700,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.edit_rounded,
                            size: 14,
                            color: Colors.black38,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding:
                                const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: cream,
                              borderRadius:
                                  BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.people_outline_rounded,
                                  size: 14,
                                  color: brown,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${widget.memberCount} Anggota',
                                  style:
                                      GoogleFonts.kanit(
                                    fontSize: 10,
                                    fontWeight:
                                        FontWeight.w600,
                                    color: brown,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (widget.roomCode != null)
                            GestureDetector(
                              onTap: _copyRoomCode,
                              child: Container(
                                padding:
                                    const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: offWhite,
                                  borderRadius:
                                      BorderRadius.circular(8),
                                  border: Border.all(
                                    color:
                                        Colors.grey.shade200,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.vpn_key_rounded,
                                      size: 14,
                                      color: Colors.black54,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      widget.roomCode!,
                                      style:
                                          GoogleFonts.kanit(
                                        fontSize: 10,
                                        fontWeight:
                                            FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(width: 3),
                                    const Icon(
                                      Icons.copy_rounded,
                                      size: 12,
                                      color: Colors.black38,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (_isPremium && _premiumExpiresAt != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Premium aktif sampai ${DateFormat('d MMMM yyyy', 'id').format(_premiumExpiresAt!)}',
                          style: GoogleFonts.kanit(fontSize: 9.5, color: Colors.black45),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (showPremiumBanner) ...[
              const SizedBox(height: 12),
              _buildPremiumBanner(),
            ],
            if (showAddSection) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                ),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.add_circle_outline_rounded,
                            size: 15,
                            color: brown,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Tambah Fitur',
                            style: GoogleFonts.kanit(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.black87,
                            ),
                          ),
                          if (_isAddingFeature) ...[
                            const SizedBox(width: 8),
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: brown,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Pilih fitur yang mau diaktifkan di room ini',
                        style: GoogleFonts.kanit(
                          fontSize: 9,
                          color: Colors.black45,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: availableToAdd.map((feature) {
                          return GestureDetector(
                            onTap: _isAddingFeature
                                ? null
                                : () => _addFeature(feature.id),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: offWhite,
                                borderRadius:
                                    BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.grey.shade300,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    feature.icon,
                                    size: 13,
                                    color: feature.iconColor,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    feature.label,
                                    style: GoogleFonts.kanit(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.add_rounded,
                                    size: 13,
                                    color: brown,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                ),
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        left: 3,
                        bottom: 8,
                      ),
                      child: Text(
                        'FITUR ROOM',
                        style: GoogleFonts.kanit(
                          fontSize: 9,
                          fontWeight:
                              FontWeight.w700,
                          color: Colors.black45,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius:
                            BorderRadius.circular(13),
                        boxShadow: [
                          BoxShadow(
                            color:
                                Colors.black.withOpacity(0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        children: features
                            .asMap()
                            .entries
                            .map(
                              (entry) {
                                final index = entry.key;
                                final feature = entry.value;
                                final isLast =
                                    index == features.length - 1;
                                final canEditIcon =
                                    _iconColumns.containsKey(feature.id);
                                final isUploadingThis =
                                    _uploadingFeatureId == feature.id;

                                return InkWell(
                                  onTap: feature.onTap,
                                  borderRadius:
                                      BorderRadius.only(
                                    topLeft: index == 0
                                        ? const Radius.circular(13)
                                        : Radius.zero,
                                    topRight: index == 0
                                        ? const Radius.circular(13)
                                        : Radius.zero,
                                    bottomLeft: isLast
                                        ? const Radius.circular(13)
                                        : Radius.zero,
                                    bottomRight: isLast
                                        ? const Radius.circular(13)
                                        : Radius.zero,
                                  ),
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    child: Row(
                                      children: [
                                        Stack(
                                          clipBehavior: Clip.none,
                                          children: [
                                            _buildFeatureIcon(feature),
                                            if (canEditIcon && _isParent)
                                              Positioned(
                                                bottom: -4,
                                                right: -4,
                                                child: GestureDetector(
                                                  onTap: isUploadingThis
                                                      ? null
                                                      : () =>
                                                          _pickAndUploadFeatureIcon(
                                                              feature.id),
                                                  child: Container(
                                                    padding:
                                                        const EdgeInsets.all(3),
                                                    decoration:
                                                        const BoxDecoration(
                                                      color: brown,
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: isUploadingThis
                                                        ? const SizedBox(
                                                            width: 8,
                                                            height: 8,
                                                            child:
                                                                CircularProgressIndicator(
                                                              strokeWidth: 1.5,
                                                              color: Colors.white,
                                                            ),
                                                          )
                                                        : const Icon(
                                                            Icons.edit_rounded,
                                                            size: 9,
                                                            color: Colors.white,
                                                          ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            feature.label,
                                            style: GoogleFonts.kanit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: Colors.black87,
                                            ),
                                          ),
                                        ),
                                        if (_isParent &&
                                            feature.id != 'group_chat')
                                          GestureDetector(
                                            onTap: () =>
                                                _removeFeature(feature.id),
                                            child: const Padding(
                                              padding: EdgeInsets.all(4),
                                              child: Icon(
                                                Icons
                                                    .remove_circle_outline_rounded,
                                                color: Colors.redAccent,
                                                size: 18,
                                              ),
                                            ),
                                          )
                                        else
                                          const Icon(
                                            Icons.chevron_right_rounded,
                                            color: Colors.black38,
                                            size: 18,
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}