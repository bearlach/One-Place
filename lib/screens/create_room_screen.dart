import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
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

  static const Color brown = Color(0xFF694A47);
  static const Color teal = Color(0xFF96C1C5);
  static const Color cream = Color(0xFFF9F7F7);

  final List<Map<String, String>> _availableFeatures = const [
    {'id': 'study', 'label': 'Study'},
    {'id': 'chores', 'label': 'Chores'},
    {'id': 'location', 'label': 'Location'},
    {'id': 'emergency', 'label': 'Tombol Darurat'},
  ];

  final List<String> _selectedFeatureIds = [];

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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal ambil foto: $e')),
        );
      }
    }
  }

  String _generateRoomCode() {
    const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
    final rand = Random();
    return List.generate(6, (_) => chars[rand.nextInt(chars.length)]).join();
  }

  List<Map<String, String>> get _remainingFeatures {
    return _availableFeatures
        .where((f) => !_selectedFeatureIds.contains(f['id']))
        .toList();
  }

  String _labelOf(String id) {
    return _availableFeatures.firstWhere((f) => f['id'] == id)['label']!;
  }

  Future<void> _handleCreate() async {
    final roomName = roomNameController.text.trim();

    if (roomName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nama room tidak boleh kosong')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User belum login');

      String? photoUrl;
      if (_photoBytes != null) {
        final fileName = 'room_${DateTime.now().millisecondsSinceEpoch}.jpg';
        await supabase.storage.from('room-photos').uploadBinary(fileName, _photoBytes!);
        photoUrl = supabase.storage.from('room-photos').getPublicUrl(fileName);
      }

      final roomCode = _generateRoomCode();
      final featuresList = _selectedFeatureIds.toList();

      final roomResponse = await supabase.from('family_room').insert({
        'nama_room': roomName,
        'kode': roomCode,
        'id_admin': userId,
        'photo_url': photoUrl,
        'features': featuresList,
      }).select().single();

      final roomId = roomResponse['id_room'];

      await supabase.from('parents').update({
        'id_room': roomId,
      }).eq('id_user', userId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Room berhasil dibuat! Kode: $roomCode')),
        );
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => FamilyRoomScreen(
              roomId: roomId,
              roomName: roomName,
              enabledFeatureIds: featuresList,
              roomCode: roomCode,
              memberCount: 1,
              photoUrl: photoUrl,
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuat room: $e')),
        );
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
    return Scaffold(
      backgroundColor: brown,
      bottomNavigationBar: AppBottomNav(
        currentIndex: 0,
        onTap: _handleNavTap,
      ),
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
                    child: const Icon(Icons.arrow_back_ios_new, size: 16, color: Colors.black),
                  ),
                  Text(
                    'Create Room',
                    style: GoogleFonts.kanit(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
                    ),
                  ),
                  const Icon(Icons.notifications_none, size: 20, color: Colors.black),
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
                decoration: const BoxDecoration(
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
                      'Room Name',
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
                          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            isCollapsed: true,
                            contentPadding: EdgeInsets.zero,
                            hintText: 'Enter room name',
                            hintStyle: GoogleFonts.kanit(
                              fontSize: 11,
                              color: const Color(0xFFB8B8B8),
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
                decoration: const BoxDecoration(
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
                        'Room Icon',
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
                                  decoration: const BoxDecoration(
                                    color: cream,
                                    shape: BoxShape.circle,
                                  ),
                                  child: _photoBytes == null
                                      ? const Icon(Icons.add, size: 22, color: Colors.black)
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
                                'Photo',
                                style: GoogleFonts.kanit(fontSize: 9, color: Colors.black87),
                              ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Text(
                            _photoBytes == null ? 'Add Family Photo' : 'Photo selected',
                            style: GoogleFonts.kanit(fontSize: 11, color: Colors.black87),
                          ),
                        ],
                      ),

                      const SizedBox(height: 20),

                      Text(
                        'Features',
                        style: GoogleFonts.kanit(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Pilih fitur yang ingin diaktifkan di room ini',
                        style: GoogleFonts.kanit(fontSize: 9, color: Colors.black54),
                      ),
                      const SizedBox(height: 10),

                      _remainingFeatures.isEmpty
                          ? Container(
                              width: double.infinity,
                              height: 40,
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              decoration: BoxDecoration(
                                color: cream,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'All features selected',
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
                                    (f) => PopupMenuItem<String>(
                                      value: f['id'],
                                      child: Text(
                                        f['label']!,
                                        style: GoogleFonts.kanit(fontSize: 11),
                                      ),
                                    ),
                                  )
                                  .toList(),
                              child: Container(
                                width: double.infinity,
                                height: 40,
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: cream,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Choose few features',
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
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: cream,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _labelOf(id),
                                  style: GoogleFonts.kanit(
                                    fontSize: 11,
                                    color: Colors.black87,
                                  ),
                                ),
                                GestureDetector(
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
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                  )
                                : Text(
                                    'Create',
                                    style: GoogleFonts.kanit(fontSize: 11, fontWeight: FontWeight.w500),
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
    );
  }
}