import 'dart:typed_data';

import '../services/oneplace_session.dart';
import '../theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class NoteDetailScreen extends StatefulWidget {
  const NoteDetailScreen({super.key, required this.roomId, required this.note});

  final dynamic roomId;
  final Map<String, dynamic> note;

  @override
  State<NoteDetailScreen> createState() => _NoteDetailScreenState();
}

class _NoteDetailScreenState extends State<NoteDetailScreen> {
  static Color get brown => AppColors.brown;
  static Color get teal => AppColors.teal;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  Uint8List? _selectedImageBytes;

  bool _isSubmitting = false;
  bool _isParent = false;
  bool _roleLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRole();
  }

  Future<void> _loadRole() async {
    final parent = await OnePlaceSession.isParent(widget.roomId);
    if (!mounted) return;
    setState(() {
      _isParent = parent;
      _roleLoading = false;
    });
  }

  String _formattedDate(dynamic createdAt) {
    if (createdAt == null) return 'note.date_unknown'.tr();
    final dt = DateTime.tryParse(createdAt.toString())?.toLocal();
    if (dt == null) return 'note.date_unknown'.tr();
    return DateFormat(
      'd MMMM yyyy, HH:mm',
      context.locale.languageCode,
    ).format(dt);
  }

  String _statusLabel(String? status) {
    switch (status) {
      case 'menunggu_verifikasi':
        return 'todo.status_waiting_verification'.tr();
      case 'selesai':
        return 'todo.status_done'.tr();
      default:
        return 'todo.status_not_done'.tr();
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
              'gallery_choose_source'.tr(),
              style: GoogleFonts.kanit(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.camera_alt_rounded, color: brown),
              title: Text(
                'note.camera'.tr(),
                style: GoogleFonts.kanit(fontSize: 13),
              ),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: Icon(Icons.photo_library_rounded, color: brown),
              title: Text(
                'gallery'.tr(),
                style: GoogleFonts.kanit(fontSize: 13),
              ),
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
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('room.login_required'.tr())));
      return;
    }
    if (_isParent) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('todo.only_assigned_child'.tr())));
      return;
    }
    if (widget.note['id_child']?.toString() != user.id) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('todo.not_assigned_to_you'.tr())));
      return;
    }

    final bytes = _selectedImageBytes;

    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'note.select_photo_first'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
      return;
    }

    try {
      setState(() => _isSubmitting = true);

      final supabase = Supabase.instance.client;
      final fileName =
          'chores/${widget.roomId}/${user.id}/chore_${widget.note['id']}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      await supabase.storage.from('chore-proof').uploadBinary(fileName, bytes);

      final url = supabase.storage.from('chore-proof').getPublicUrl(fileName);

      await supabase
          .from('todos')
          .update({'status': 'menunggu_verifikasi', 'bukti_foto': url})
          .eq('id_tugas', widget.note['id']);

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('Gagal kirim bukti: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('todo.proof_upload_failed'.tr())),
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

    if (iconUrl != null) {
      return Image.network(
        iconUrl,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            Icon(Icons.checklist_rounded, color: teal, size: 16),
      );
    }

    return Icon(Icons.checklist_rounded, color: teal, size: 16);
  }

  @override
  Widget build(BuildContext context) {
    if (_roleLoading) {
      return Scaffold(
        backgroundColor: offWhite,
        body: Center(child: CircularProgressIndicator(color: brown)),
      );
    }

    final title = widget.note['title'] as String? ?? 'home.untitled'.tr();
    final subtitle =
        widget.note['subtitle'] as String? ?? 'note.no_description'.tr();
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
              decoration: BoxDecoration(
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
                          decoration: BoxDecoration(
                            color: brown,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.chevron_left_rounded,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      'note.detail_title'.tr(),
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
                            color: teal.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: teal.withValues(alpha: 0.3),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: teal,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: teal.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'note.task_status'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 11,
                                  color: Colors.white70,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _statusLabel(widget.note['status'] as String?),
                                style: GoogleFonts.kanit(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ],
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
                            color: Colors.black.withValues(alpha: 0.03),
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
                              Icon(
                                Icons.description_rounded,
                                size: 15,
                                color: Colors.black54,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'note.description'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            subtitle,
                            style: GoogleFonts.kanit(
                              fontSize: 12,
                              color: Colors.black54,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Divider(height: 1, color: AppColors.divider),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Icon(
                                Icons.access_time_rounded,
                                size: 15,
                                color: Colors.black54,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'note.created_on'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            createdAt,
                            style: GoogleFonts.kanit(
                              fontSize: 12,
                              color: Colors.black54,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // =========================================
                    // 4. SECTION BUKTI FOTO
                    // =========================================
                    Text(
                      'note.proof_photo'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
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
                            icon: Icon(
                              Icons.refresh_rounded,
                              size: 16,
                              color: brown,
                            ),
                            label: Text(
                              'note.change_photo'.tr(),
                              style: GoogleFonts.kanit(
                                fontSize: 12,
                                color: brown,
                              ),
                            ),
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
                            border: Border.all(
                              color: Colors.grey.shade300,
                              style: BorderStyle.solid,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.add_a_photo_rounded,
                                size: 28,
                                color: Colors.grey,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'note.tap_to_choose_proof'.tr(),
                                style: GoogleFonts.kanit(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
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
                            'note.no_proof_from_child'.tr(),
                            style: GoogleFonts.kanit(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ),
                      ),

                    // Tombol Kirim Foto -> HANYA untuk anak (role dihitung
                    // langsung dari _isParent), orang tua tidak pernah
                    // melihat tombol ini sama sekali.
                    if (!_isParent && widget.note['status'] != 'selesai') ...[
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
                                  'note.submit_proof_photo'.tr(),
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
