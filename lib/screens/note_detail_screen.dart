import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NoteDetailScreen extends StatefulWidget {
  const NoteDetailScreen({
    super.key,
    required this.note,
  });

  final Map<String, dynamic> note;

  @override
  State<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends State<NoteDetailScreen> {
  static const Color brown = Color(0xFF694A47);
  static const Color teal = Color(0xFF96C1C5);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);

  Uint8List? _selectedImageBytes;

  bool _isSubmitting = false;
  String? _buktiFoto;

  @override
  void initState() {
    super.initState();
    _buktiFoto = widget.note['bukti_foto'] as String?;
  }

  bool get _isStudy => widget.note['source'] == 'study';

  // Dihitung langsung dari role user yang sedang login, bukan
  // dari parameter luar (isChildRole) yang gampang kelupaan
  // di-set benar oleh pemanggil widget ini.
  bool get _isParent {
    final user = Supabase.instance.client.auth.currentUser;
    final role = user?.userMetadata?['role'] as String? ?? 'child';
    return role == 'parents';
  }

  String _formattedDate(dynamic createdAt) {
    if (createdAt == null) return 'Tanggal tidak diketahui';
    final dt = DateTime.tryParse(createdAt.toString())?.toLocal();
    if (dt == null) return 'Tanggal tidak diketahui';
    return DateFormat('d MMMM yyyy, HH:mm').format(dt);
  }

  String _statusLabel(String? status) {
    switch (status) {
      case 'menunggu_verifikasi':
        return 'Menunggu Verifikasi';
      case 'selesai':
        return 'Selesai';
      default:
        return 'Belum Dikerjakan';
    }
  }

  // Fungsi Pilih Foto dari Galeri / Kamera
  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    final pickedFile = await picker.pickImage(source: source, imageQuality: 70);

    if (pickedFile != null) {
      final bytes = await pickedFile.readAsBytes();
      setState(() {
        _selectedImageBytes = bytes;
      });
    }
  }

  // BottomSheet opsi pilihan Kamera atau Galeri
  void _showImagePickerModal() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Pilih Sumber Foto',
              style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded, color: brown),
              title: Text('Kamera', style: GoogleFonts.kanit(fontSize: 13)),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, color: brown),
              title: Text('Galeri', style: GoogleFonts.kanit(fontSize: 13)),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitProof() async {

    final bytes = _selectedImageBytes;

    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pilih foto dulu sebelum kirim', style: GoogleFonts.kanit(fontSize: 11))),
      );
      return;
    }

    try {
      setState(() => _isSubmitting = true);

      final fileName =
          'chore_${widget.note['id']}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final supabase = Supabase.instance.client;

      await supabase.storage
          .from('chore-proof')
          .uploadBinary(fileName, bytes);

      final url = supabase.storage
          .from('chore-proof')
          .getPublicUrl(fileName);

      await supabase
          .from('chores')
          .update({
            'status': 'selesai',
            'bukti_foto': url,
          })
          .eq('id_tugas', widget.note['id']);

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal kirim bukti: $e'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Widget _buildFeatureIcon() {
    final iconUrl = widget.note['icon_url'] as String?;
    final fallbackIcon = _isStudy ? Icons.menu_book_rounded : Icons.checklist_rounded;
    final fallbackColor = _isStudy ? brown : teal;

    if (iconUrl != null) {
      return Image.network(
        iconUrl,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Icon(fallbackIcon, color: fallbackColor, size: 16),
      );
    }

    return Icon(fallbackIcon, color: fallbackColor, size: 16);
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.note['title'] as String? ?? 'Tanpa Judul';
    final subtitle = widget.note['subtitle'] as String? ?? 'Tidak ada deskripsi.';
    final createdAt = _formattedDate(widget.note['created_at']);
    final buktiFotoUrl = widget.note['bukti_foto'] as String?;

    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: Column(
          children: [
            // =========================================
            // HEADER (Judul Presisi di Tengah)
            // =========================================
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 20),
              decoration: const BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: SizedBox(
                height: 32,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(
                      left: 0,
                      child: GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: const BoxDecoration(color: brown, shape: BoxShape.circle),
                          child: const Icon(Icons.chevron_left_rounded, size: 18, color: Colors.white),
                        ),
                      ),
                    ),
                    Text(
                      _isStudy ? 'Detail Study' : 'Detail Chores',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.kanit(
                        fontSize: 14, 
                        fontWeight: FontWeight.w700, 
                        color: Colors.black87,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: const Icon(Icons.notifications_none_rounded, size: 16, color: brown),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // =========================================
            // BODY CONTENT
            // =========================================
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. ICON + TITLE
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _isStudy ? cream : teal.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _isStudy ? brown.withOpacity(0.2) : teal.withOpacity(0.3),
                              width: 1,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          alignment: Alignment.center,
                          child: _buildFeatureIcon(),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            title,
                            style: GoogleFonts.kanit(
                              fontSize: 16, 
                              fontWeight: FontWeight.w700, 
                              color: Colors.black87,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // 2. MAIN CARD
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: _isStudy ? brown : teal,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: (_isStudy ? brown : teal).withOpacity(0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: _isStudy
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.star_rounded, color: Colors.yellow.shade300, size: 16),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Nilai Diperoleh',
                                      style: GoogleFonts.kanit(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (widget.note['nilai']?.toString() ?? '-'),
                                  style: GoogleFonts.kanit(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: 0.5),
                                ),
                              ],
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Status Tugas',
                                      style: GoogleFonts.kanit(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w500),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _statusLabel(widget.note['status'] as String?),
                                      style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
                                    ),
                                  ],
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white.withOpacity(0.3)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.diamond_rounded, color: Colors.white, size: 14),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${widget.note['points'] ?? 0} Pts',
                                        style: GoogleFonts.kanit(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),

                    const SizedBox(height: 14),

                    // 3. DETAILS CARD
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.description_rounded, size: 15, color: Colors.black54),
                              const SizedBox(width: 6),
                              Text(
                                'Deskripsi',
                                style: GoogleFonts.kanit(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black87),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            subtitle,
                            style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54, height: 1.4),
                          ),
                          const SizedBox(height: 12),
                          const Divider(height: 1, color: Color(0xFFF0F0F0)),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              const Icon(Icons.access_time_rounded, size: 15, color: Colors.black54),
                              const SizedBox(width: 6),
                              Text(
                                'Dibuat pada',
                                style: GoogleFonts.kanit(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black87),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            createdAt,
                            style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // =========================================
                    // 4. SECTION BUKTI FOTO
                    // =========================================
                    Text(
                      'Bukti Foto',
                      style: GoogleFonts.kanit(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.black87),
                    ),
                    const SizedBox(height: 6),

                    // Jika Foto Sudah Diterbitkan dari Server
                    if (buktiFotoUrl != null && _selectedImageBytes == null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          buktiFotoUrl,
                          width: double.infinity,
                          height: 140,
                          fit: BoxFit.cover,
                        ),
                      )
                    // Jika Anak Memilih Foto Baru dari Perangkat
                    else if (_selectedImageBytes != null)
                      Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.memory(
                              _selectedImageBytes!,
                              width: double.infinity,
                              height: 140,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton.icon(
                            onPressed: _showImagePickerModal,
                            icon: const Icon(Icons.refresh_rounded, size: 16, color: brown),
                            label: Text('Ganti Foto', style: GoogleFonts.kanit(fontSize: 12, color: brown)),
                          ),
                        ],
                      )
                    // Jika Belum Ada Foto Sama Sekali & Role SAAT INI adalah Anak
                    // (dihitung langsung dari _isParent, bukan parameter luar)
                    else if (!_isParent)
                      GestureDetector(
                        onTap: _showImagePickerModal,
                        child: Container(
                          width: double.infinity,
                          height: 100,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.add_a_photo_rounded, size: 28, color: Colors.grey),
                              const SizedBox(height: 6),
                              Text(
                                'Ketuk untuk pilih / ambil bukti foto',
                                style: GoogleFonts.kanit(fontSize: 11, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                      )
                    // Kalau parent dan belum ada foto sama sekali, kasih
                    // teks info aja, jangan kasih apa-apa yang bisa di-tap
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: Text(
                            'Anak belum mengirim bukti foto',
                            style: GoogleFonts.kanit(fontSize: 11, color: Colors.grey.shade600),
                          ),
                        ),
                      ),

                    // Tombol Kirim Foto -> HANYA untuk anak (role dihitung
                    // langsung dari _isParent), orang tua tidak pernah
                    // melihat tombol ini sama sekali.
                    if (!_isStudy && !_isParent && widget.note['status'] != 'selesai') ...[
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _isSubmitting ? null : _submitProof,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: brown,
                            minimumSize: const Size(0, 44),
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  'Kirim Bukti Foto',
                                  style: GoogleFonts.kanit(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 16),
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