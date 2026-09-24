import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'family_room_screen.dart';

class JoinRoomScreen extends StatefulWidget {
  const JoinRoomScreen({super.key});

  @override
  State<JoinRoomScreen> createState() => _JoinRoomScreenState();
}

class _JoinRoomScreenState extends State<JoinRoomScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;

  static const Color brown = Color(0xFF694A47);
  static const Color lightBrown = Color(0xFF8B6F6B);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);
  static const Color lightBrownBg = Color(0xFFE8DDD9); // Background coklat muda

  static const int maxFreeMembers = 3;
  static const int maxPremiumMembers = 6;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  bool _isEffectivelyPremium(Map<String, dynamic> room) {
    final isPremium = room['is_premium'] == true;
    if (!isPremium) return false;

    final expiresAtRaw = room['premium_expires_at'] as String?;
    if (expiresAtRaw == null) return true;

    final expiresAt = DateTime.tryParse(expiresAtRaw);
    if (expiresAt == null) return true;

    return expiresAt.isAfter(DateTime.now());
  }

  Future<void> _handleJoin() async {
    final code = _codeController.text.trim().toUpperCase();

    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Masukkan kode room terlebih dahulu')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) throw Exception('User belum login');

      final room = await supabase
          .from('family_room')
          .select()
          .eq('kode', code)
          .maybeSingle();

      if (room == null) {
        throw Exception('Kode tidak ditemukan. Cek kembali kode room.');
      }

      final roomId = room['id_room'];
      final isPremium = _isEffectivelyPremium(room);

      final parentsCount = await supabase.from('parents').select('id_user').eq('id_room', roomId);
      final childCount = await supabase.from('child').select('id_user').eq('id_room', roomId);
      final currentCount = parentsCount.length + childCount.length;

      final maxAllowed = isPremium ? maxPremiumMembers : maxFreeMembers;

      if (currentCount >= maxAllowed) {
        throw Exception(
          isPremium
              ? 'Room sudah penuh (maksimal $maxPremiumMembers anggota).'
              : 'Room sudah penuh. Minta salah satu orang tua upgrade ke Premium lewat halaman Family Room buat nambah anggota.',
        );
      }

      if (!mounted) return;
      final confirmed = await _showConfirmDialog(room['nama_room'] ?? 'Room');
      if (confirmed != true) {
        setState(() => _isLoading = false);
        return;
      }

      final role = supabase.auth.currentUser?.userMetadata?['role'] as String? ?? 'child';
      final table = role == 'parents' ? 'parents' : 'child';

      await supabase.from(table).update({
        'id_room': roomId,
      }).eq('id_user', userId);

      final featuresList = List<String>.from(room['features'] ?? []);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Berhasil join ke ${room['nama_room']}')),
        );
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => FamilyRoomScreen(
              roomId: roomId,
              roomName: room['nama_room'] ?? 'Family Room',
              enabledFeatureIds: featuresList,
              roomCode: room['kode'],
              memberCount: currentCount + 1,
              photoUrl: room['photo_url'],
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
        );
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
          'Gabung ke room ini?',
          style: GoogleFonts.kanit(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        content: Text(
          'Kamu akan bergabung ke room "$roomName"',
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal', style: GoogleFonts.kanit(color: Colors.black54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: brown, foregroundColor: Colors.white),
            child: Text('Gabung', style: GoogleFonts.kanit()),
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
            decoration: const BoxDecoration(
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
                          decoration: const BoxDecoration(color: brown, shape: BoxShape.circle),
                          child: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                      Text(
                        'Join Room',
                        style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.black87),
                      ),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: const Icon(Icons.notifications_none_rounded, size: 16, color: brown),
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
                    child: const Icon(Icons.home_filled, size: 56, color: brown),
                  ),

                  const SizedBox(height: 20),

                  Text(
                    'Join a Room',
                    style: GoogleFonts.kanit(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: brown,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Enter the room code shared by your family member to join their room.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54, height: 1.4),
                  ),

                  const SizedBox(height: 28),

                  // ---------- ROOM CODE LABEL + INPUT ----------
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Room Code',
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
                      border: Border.all(color: brown.withOpacity(0.25)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.person_outline, size: 20, color: brown),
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
                              hintText: 'e.g. ABC123',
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
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              'Join Room',
                              style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700),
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
                        const Icon(Icons.lightbulb_outline, size: 24, color: brown),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                "Don't have a code?",
                                style: GoogleFonts.kanit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: brown,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Ask your family member to invite you.',
                                style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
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