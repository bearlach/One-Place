import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ChoresScreen extends StatefulWidget {
  const ChoresScreen({super.key, required this.roomId});

  final dynamic roomId;

  @override
  State<ChoresScreen> createState() => _ChoresScreenState();
}

class _ChoresScreenState extends State<ChoresScreen> {
  // ✅ Warna yang kamu mau
  static const Color brown = Color(0xFF694A47);
  static const Color teal = Color(0xFF96C1C5);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7); // Background

  bool _isLoading = true;
  bool _isParent = false;
  List<Map<String, dynamic>> _chores = [];
  List<Map<String, dynamic>> _childrenInRoom = [];
  String? _choreIconUrl;

  // id_tugas yang lagi proses upload bukti foto (buat nampilin loading per-kartu)
  String? _uploadingChoreId;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      final role = user.userMetadata?['role'] as String? ?? 'child';
      _isParent = role == 'parents';

      final choresData = await supabase
          .from('chores')
          .select()
          .eq('id_room', widget.roomId)
          .order('created_at', ascending: false);

      final childrenData = await supabase
          .from('child')
          .select('id_user, nama')
          .eq('id_room', widget.roomId);

      final roomData = await supabase
          .from('family_room')
          .select('chore_icon_url')
          .eq('id_room', widget.roomId)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _chores = List<Map<String, dynamic>>.from(choresData);
          _childrenInRoom = List<Map<String, dynamic>>.from(childrenData);
          _choreIconUrl = roomData?['chore_icon_url'] as String?;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Gagal load chores: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showAddChoreDialog() async {
    if (_childrenInRoom.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada anak di room ini')),
      );
      return;
    }

    final titleController = TextEditingController();
    final descController = TextEditingController();
    final pointsController = TextEditingController(text: '10');
    String? selectedChildId = _childrenInRoom.first['id_user'];

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              actionsPadding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
              title: Text(
                'Tambah Tugas',
                style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Untuk anak', style: GoogleFonts.kanit(fontSize: 10, color: Colors.grey)),
                    const SizedBox(height: 3),
                    DropdownButtonFormField<String>(
                      initialValue: selectedChildId,
                      items: _childrenInRoom.map((c) {
                        return DropdownMenuItem<String>(
                          value: c['id_user'] as String,
                          child: Text(c['nama'] as String? ?? 'Anak', style: GoogleFonts.kanit(fontSize: 11)),
                        );
                      }).toList(),
                      onChanged: (value) => setDialogState(() => selectedChildId = value),
                      decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: titleController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      decoration: InputDecoration(
                        labelText: 'Judul tugas',
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: descController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Deskripsi (opsional)',
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: pointsController,
                      keyboardType: TextInputType.number,
                      style: GoogleFonts.kanit(fontSize: 11),
                      decoration: InputDecoration(
                        labelText: 'Poin',
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Batal', style: GoogleFonts.kanit(fontSize: 12)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: brown,
                    minimumSize: const Size(0, 34),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: () async {
                    final title = titleController.text.trim();
                    if (title.isEmpty || selectedChildId == null) return;

                    try {
                      final myId = Supabase.instance.client.auth.currentUser!.id;

                      await Supabase.instance.client.from('chores').insert({
                        'id_room': widget.roomId,
                        'id_child': selectedChildId,
                        'judul': title,
                        'deskripsi_tugas': descController.text.trim(),
                        'points': int.tryParse(pointsController.text) ?? 10,
                      });

                      await Supabase.instance.client.from('notifications').insert({
                        'id_room': widget.roomId,
                        'id_recipient': selectedChildId,
                        'id_sender': myId,
                        'type': 'chores',
                        'title': 'Tugas Baru',
                        'body': 'Kamu dapat tugas baru: $title',
                      });

                      if (context.mounted) Navigator.pop(context);
                      _loadData();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Gagal nambah tugas: $e')),
                        );
                      }
                    }
                  },
                  child: Text('Simpan', style: GoogleFonts.kanit(fontSize: 12, color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ============================================================
  // Edit tugas (khusus orang tua). Isi form otomatis kefill
  // dari data tugas yang lagi diedit.
  // ============================================================
  Future<void> _showEditChoreDialog(Map<String, dynamic> chore) async {
    final titleController = TextEditingController(text: chore['judul'] as String? ?? '');
    final descController = TextEditingController(text: chore['deskripsi_tugas'] as String? ?? '');
    final pointsController = TextEditingController(text: '${chore['points'] ?? 10}');
    final choreId = chore['id_tugas'] as String;

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
          title: Text(
            'Edit Tugas',
            style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleController,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'Judul tugas',
                    labelStyle: GoogleFonts.kanit(fontSize: 11),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descController,
                  style: GoogleFonts.kanit(fontSize: 11),
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Deskripsi (opsional)',
                    labelStyle: GoogleFonts.kanit(fontSize: 11),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: pointsController,
                  keyboardType: TextInputType.number,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'Poin',
                    labelStyle: GoogleFonts.kanit(fontSize: 11),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Batal', style: GoogleFonts.kanit(fontSize: 12)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: brown,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onPressed: () async {
                final title = titleController.text.trim();
                if (title.isEmpty) return;

                try {
                  await Supabase.instance.client.from('chores').update({
                    'judul': title,
                    'deskripsi_tugas': descController.text.trim(),
                    'points': int.tryParse(pointsController.text) ?? 10,
                  }).eq('id_tugas', choreId);

                  if (context.mounted) Navigator.pop(context);
                  _loadData();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Gagal update tugas: $e')),
                    );
                  }
                }
              },
              child: Text('Simpan', style: GoogleFonts.kanit(fontSize: 12, color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  // ============================================================
  // Hapus tugas (khusus orang tua), dengan konfirmasi dulu.
  // ============================================================
  Future<void> _deleteChore(String choreId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'Hapus Tugas',
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'Tugas ini akan dihapus permanen. Yakin?',
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Batal',
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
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

    try {
      await Supabase.instance.client.from('chores').delete().eq('id_tugas', choreId);

      if (!mounted) return;
      _loadData();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tugas berhasil dihapus', style: GoogleFonts.kanit(fontSize: 11)),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus tugas: $e')),
        );
      }
    }
  }

  // ============================================================
  // Anak kirim foto sebagai bukti tugas udah dikerjain.
  // Foto diupload ke bucket 'chore-proof', urlnya disimpen di
  // kolom 'bukti_foto', status otomatis jadi menunggu_verifikasi.
  // ============================================================
  Future<void> _submitProof(String choreId) async {
    try {
      final picker = ImagePicker();
      final XFile? picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );

      if (picked == null) return;

      setState(() => _uploadingChoreId = choreId);

      final Uint8List bytes = await picked.readAsBytes();
      final fileName = 'chore_${choreId}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      final supabase = Supabase.instance.client;

      await supabase.storage.from('chore-proof').uploadBinary(fileName, bytes);

      final url = supabase.storage.from('chore-proof').getPublicUrl(fileName);

      await supabase.from('chores').update({
        'status': 'menunggu_verifikasi',
        'bukti_foto': url,
      }).eq('id_tugas', choreId);

      if (!mounted) return;
      _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal kirim bukti: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingChoreId = null);
    }
  }

  Future<void> _verifyChore(String choreId) async {
    try {
      await Supabase.instance.client
          .from('chores')
          .update({'status': 'selesai'})
          .eq('id_tugas', choreId);
      _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal verifikasi: $e')),
        );
      }
    }
  }

  void _viewProofPhoto(String url) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.network(url, fit: BoxFit.contain),
            ),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded, color: Colors.white),
              style: IconButton.styleFrom(backgroundColor: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'menunggu_verifikasi':
        return 'Waiting for verification';
      case 'selesai':
        return 'Done';
      default:
        return 'Not done yet';
    }
  }

  Widget _buildChoreIcon() {
    if (_choreIconUrl != null) {
      return Image.network(
        _choreIconUrl!,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const Icon(Icons.checklist_rounded, color: Colors.black87, size: 18);
        },
      );
    }

    return Image.asset(
      'assets/images/chore_icon.png',
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        return const Icon(Icons.checklist_rounded, color: Colors.black87, size: 18);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: offWhite,
      body: Column(
        children: [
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
                        'Chores',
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
                const SizedBox(height: 12),
                if (_isParent)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      GestureDetector(
                        onTap: _showAddChoreDialog,
                        child: Text(
                          '+ Add More',
                          style: GoogleFonts.kanit(fontSize: 11, fontWeight: FontWeight.w600, color: brown),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Expanded(
            child: _chores.isEmpty
                ? Center(
                    child: Text(
                      _isParent ? 'Belum ada tugas.\nTap "+ Add More" buat bikin.' : 'Belum ada tugas buat kamu',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.kanit(fontSize: 11, color: Colors.black45),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: List.generate(_chores.length, (index) {
                        final chore = _chores[index];
                        final isEven = index.isEven;
                        final status = chore['status'] as String? ?? 'belum';
                        final choreId = chore['id_tugas'] as String;
                        final buktiFoto = chore['bukti_foto'] as String?;
                        final isUploadingThis = _uploadingChoreId == choreId;
                        final topOffset = index * 85.0; // Jarak tumpukan
                        final cardTextColor = isEven ? Colors.white : Colors.black87;
                        final cardTextColorSoft =
                            isEven ? Colors.white70 : Colors.black54;

                        return Positioned(
                          top: topOffset,
                          left: 0,
                          right: 0,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 130),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isEven ? brown : teal,
                              borderRadius: BorderRadius.circular(32),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(11),
                                      ),
                                      clipBehavior: Clip.antiAlias,
                                      child: _buildChoreIcon(),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _statusLabel(status),
                                            style: GoogleFonts.kanit(fontSize: 9, color: cardTextColorSoft),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            chore['judul'] as String? ?? '',
                                            style: GoogleFonts.kanit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: cardTextColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Tombol edit, khusus orang tua
                                    if (_isParent)
                                      GestureDetector(
                                        onTap: () => _showEditChoreDialog(chore),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: cardTextColor.withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(7),
                                          ),
                                          child: Icon(
                                            Icons.edit_rounded,
                                            size: 11,
                                            color: cardTextColor,
                                          ),
                                        ),
                                      ),
                                    // Tombol hapus, khusus orang tua
                                    if (_isParent) ...[
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: () => _deleteChore(choreId),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: Colors.red.withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(7),
                                          ),
                                          child: const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 11,
                                            color: Colors.redAccent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                if ((chore['deskripsi_tugas'] as String?)?.isNotEmpty == true) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    chore['deskripsi_tugas'] as String,
                                    style: GoogleFonts.kanit(fontSize: 10, color: cardTextColorSoft),
                                  ),
                                ],
                                // Thumbnail bukti foto, kalau anak udah kirim
                                if (buktiFoto != null) ...[
                                  const SizedBox(height: 8),
                                  GestureDetector(
                                    onTap: () => _viewProofPhoto(buktiFoto),
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: Image.network(
                                            buktiFoto,
                                            width: 36,
                                            height: 36,
                                            fit: BoxFit.cover,
                                            errorBuilder: (context, error, stackTrace) =>
                                                const SizedBox.shrink(),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Lihat bukti foto',
                                          style: GoogleFonts.kanit(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w600,
                                            color: cardTextColor,
                                            decoration: TextDecoration.underline,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    // Anak: kirim bukti (kalau belum dikerjain)
                                    if (!_isParent && status == 'belum')
                                      isUploadingThis
                                          ? SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 1.5,
                                                color: cardTextColor,
                                              ),
                                            )
                                          : ElevatedButton(
                                              onPressed: () => _submitProof(choreId),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Colors.white,
                                                minimumSize: const Size(0, 26),
                                                padding: const EdgeInsets.symmetric(horizontal: 10),
                                              ),
                                              child: Text(
                                                'Kirim Bukti',
                                                style: GoogleFonts.kanit(fontSize: 10, color: brown),
                                              ),
                                            ),
                                    // Orang tua: verifikasi kalau anak udah kirim bukti
                                    if (_isParent && status == 'menunggu_verifikasi')
                                      ElevatedButton(
                                        onPressed: () => _verifyChore(choreId),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.white,
                                          minimumSize: const Size(0, 26),
                                          padding: const EdgeInsets.symmetric(horizontal: 10),
                                        ),
                                        child: Text('Verify', style: GoogleFonts.kanit(fontSize: 10, color: brown)),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      })
                      ..add(SizedBox(
                        width: double.infinity,
                        height: _chores.length * 85 + 140,
                      )),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}