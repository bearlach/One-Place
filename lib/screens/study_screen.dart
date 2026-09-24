import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobile_dua/screens/note_detail_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'note_detail_screen.dart';
import 'package:easy_localization/easy_localization.dart';

class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, required this.roomId});

  final dynamic roomId;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  static const Color brown = Color(0xFF694A47);
  static const Color teal = Color(0xFF96C1C5);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);

  bool _isLoading = true;
  bool _isParent = false;
  List<Map<String, dynamic>> _studyList = [];
  List<Map<String, dynamic>> _childrenInRoom = [];
  String? _studyIconUrl;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    final role = user.userMetadata?['role'] as String? ?? 'child';
    _isParent = role == 'parents';

    try {
      final childrenData = await supabase
          .from('child')
          .select('id_user, nama')
          .eq('id_room', widget.roomId);

      if (mounted) {
        setState(() {
          _childrenInRoom = List<Map<String, dynamic>>.from(childrenData);
        });
      }
    } catch (e) {
      debugPrint('Gagal load children: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal load data anak: $e')),
        );
      }
    }

    try {
      final roomData = await supabase
          .from('family_room')
          .select('study_icon_url')
          .eq('id_room', widget.roomId)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _studyIconUrl = roomData?['study_icon_url'] as String?;
        });
      }
    } catch (e) {
      debugPrint('Gagal load study icon: $e');
    }

    try {
      final childIds = _childrenInRoom
        .map((c) => c['id_user'] as String)
        .toList();

      if (childIds.isEmpty) {
        if (mounted) {
          setState(() {
            _studyList = [];
          });
        }
      } else {
        final studyData = await supabase
          .from('study')
          .select()
          .inFilter('id_child', childIds)
          .order('created_at', ascending: false);

        if (mounted) {
          setState(() {
            _studyList = List<Map<String, dynamic>>.from(studyData);
          });
        }
      }
    } catch (e) {
      debugPrint('Gagal load study: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal load nilai: $e')),
        );
      }
    }

    if (mounted) setState(() => _isLoading = false);
  }

  String _childName(String? childId) {
    if (childId == null) return '-';
    final match = _childrenInRoom.where((c) => c['id_user'] == childId);
    if (match.isEmpty) return '-';
    return match.first['nama'] as String? ?? '-';
  }

  Widget _buildStudyIcon() {
    if (_studyIconUrl != null) {
      return Image.network(
        _studyIconUrl!,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const Icon(Icons.menu_book_rounded, size: 18, color: brown);
        },
      );
    }

    return const Icon(Icons.menu_book_rounded, size: 18, color: brown);
  }

  void _showStudyDetail(Map<String, dynamic> study) {
    final subject = study['judul'] as String? ?? '';
    final score = study['nilai']?.toString() ?? '-';
    final note = study['deskripsi'] as String?;
    final childName = _childName(study['id_child'] as String?);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: cream,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    child: _buildStudyIcon(),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          childName,
                          style: GoogleFonts.kanit(fontSize: 10, color: Colors.black45),
                        ),
                        Text(
                          subject,
                          style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Nilai', style: GoogleFonts.kanit(fontSize: 10, color: Colors.black45)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: brown.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  score,
                  style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700, color: brown),
                ),
              ),
              const SizedBox(height: 16),
              Text('Catatan', style: GoogleFonts.kanit(fontSize: 10, color: Colors.black45)),
              const SizedBox(height: 4),
              Text(
                (note == null || note.isEmpty) ? 'Tidak ada catatan' : note,
                style: GoogleFonts.kanit(fontSize: 12, color: Colors.black87, height: 1.4),
              ),
              if (_isParent) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          _showEditStudyDialog(study);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: brown,
                          side: const BorderSide(color: brown),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text('Edit', style: GoogleFonts.kanit(fontSize: 12)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          Navigator.pop(context);
                          _deleteStudy(study['id_study'] as String);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text('Hapus', style: GoogleFonts.kanit(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _showAddStudyDialog() async {
    if (_childrenInRoom.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Belum ada anak di room ini')),
      );
      return;
    }

    final subjectController = TextEditingController();
    final scoreController = TextEditingController();
    final noteController = TextEditingController();
    final poinController = TextEditingController(text: '5');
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
                'Tambah Nilai',
                style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('for_child'.tr(), style: GoogleFonts.kanit(fontSize: 10, color: Colors.grey)),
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
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: subjectController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      decoration: InputDecoration(
                        labelText: 'Mata pelajaran',
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: scoreController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      decoration: InputDecoration(
                        labelText: 'Nilai',
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: noteController,
                      style: GoogleFonts.kanit(fontSize: 11),
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Catatan (opsional)',
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 8),
                      TextField(
                        controller: poinController,
                        keyboardType: TextInputType.number,
                        style: GoogleFonts.kanit(fontSize: 11),
                        decoration: InputDecoration(
                          labelText: 'Poin Reward',
                          labelStyle: GoogleFonts.kanit(fontSize: 11),
                          border: const OutlineInputBorder(),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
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
                    final subject = subjectController.text.trim();
                    if (subject.isEmpty || selectedChildId == null) return;

                    try {
                      await Supabase.instance.client.from('study').insert({
                        'id_child': selectedChildId,
                        'id_parent': Supabase.instance.client.auth.currentUser?.id,
                        'judul': subject,
                        'nilai': scoreController.text.trim(),
                        'deskripsi': noteController.text.trim(),
                        'poin': int.tryParse(poinController.text) ?? 0,
                      });

                      if (context.mounted) Navigator.pop(context);
                      _loadData();
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Gagal nambah nilai: $e')),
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

  Future<void> _showEditStudyDialog(Map<String, dynamic> study) async {
    final subjectController = TextEditingController(text: study['judul'] as String? ?? '');
    final scoreController = TextEditingController(text: study['nilai']?.toString() ?? '');
    final noteController = TextEditingController(text: study['deskripsi'] as String? ?? '');
    final poinController = TextEditingController(text: study['poin']?.toString() ?? '0',);
    final studyId = study['id_study'] as String;

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
          title: Text(
            'Edit Nilai',
            style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: subjectController,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'subject'.tr(),
                    labelStyle: GoogleFonts.kanit(fontSize: 11),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: scoreController,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'score_label'.tr(),
                    labelStyle: GoogleFonts.kanit(fontSize: 11),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteController,
                  style: GoogleFonts.kanit(fontSize: 11),
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'notes_optional'.tr(),
                    labelStyle: GoogleFonts.kanit(fontSize: 11),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: poinController,
                  keyboardType: TextInputType.number,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'reward_points'.tr(),
                    labelStyle: GoogleFonts.kanit(fontSize: 11),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('cancel'.tr(), style: GoogleFonts.kanit(fontSize: 12)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: brown,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 16),
              ),
              onPressed: () async {
                final subject = subjectController.text.trim();
                if (subject.isEmpty) return;

                try {
                  await Supabase.instance.client.from('study').update({
                    'judul': subject,
                    'nilai': scoreController.text.trim(),
                    'deskripsi': noteController.text.trim(),
                    'poin': int.tryParse(poinController.text) ?? 0,
                  }).eq('id_study', studyId);

                  if (context.mounted) Navigator.pop(context);
                  _loadData();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Gagal update nilai: $e')),
                    );
                  }
                }
              },
              child: Text('save'.tr(), style: GoogleFonts.kanit(fontSize: 12, color: Colors.white)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _deleteStudy(String studyId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'delete_grade'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'confirm_delete_grade'.tr(),
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr(), style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'delete'.tr(),
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.red, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final removedIndex = _studyList.indexWhere((s) => s['id_study'] == studyId);
    final removedStudy = removedIndex != -1 ? _studyList[removedIndex] : null;

    if (removedStudy != null) {
      setState(() {
        _studyList.removeAt(removedIndex);
      });
    }

    try {
      final result = await Supabase.instance.client
          .from('study')
          .delete()
          .eq('id_study', studyId)
          .select();

      if (result.isEmpty) {
        throw Exception('Tidak ada data yang terhapus (kemungkinan diblokir RLS)');
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Nilai berhasil dihapus', style: GoogleFonts.kanit(fontSize: 11))),
      );
    } catch (e) {
      if (mounted) {
        if (removedStudy != null) {
          setState(() {
            _studyList.insert(removedIndex, removedStudy);
          });
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus nilai: $e')),
        );
      }
    }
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
                        'Study'.tr(),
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
                        onTap: _showAddStudyDialog,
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
            child: _studyList.isEmpty
                ? Center(
                    child: Text(
                      _isParent
                          ? 'Belum ada catatan nilai.\nTap "+ Add More" buat bikin.'
                          : 'Belum ada catatan nilai',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.kanit(fontSize: 11, color: Colors.black45),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: List.generate(_studyList.length, (index) {
                        final study = _studyList[index];
                        final isEven = index.isEven;
                        final studyId = study['id_study'] as String;
                        final subject = study['judul'] as String? ?? '';
                        final note = study['deskripsi'] as String?;
                        final childName = _childName(study['id_child'] as String?);
                        final topOffset = index * 85.0;
                        final cardTextColor = isEven ? Colors.white : Colors.black87;
                        final cardTextColorSoft = isEven ? Colors.white70 : Colors.black54;

                        return Positioned(
                          top: topOffset,
                          left: 0,
                          right: 0,
                          child: GestureDetector(
                            onTap: () async {
                              final result = await Navigator.push(
                                context, 
                                MaterialPageRoute(
                                  builder: (_) => NoteDetailScreen(
                                    note: {
                                      'source': 'study',
                                      'id': study['id_study'],
                                      'title': study['judul'],
                                      'subtitle': study['deskripsi'],
                                      'nilai': study['nilai'],
                                      'created_at': study['created_at'],
                                      'icon_url': _studyIconUrl,
                                    },
                                  ),
                                ),
                              );

                              if (result == true) _loadData();
                            },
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
                                      alignment: Alignment.center,
                                      child: _buildStudyIcon(),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            childName,
                                            style: GoogleFonts.kanit(fontSize: 9, color: cardTextColorSoft),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            subject,
                                            style: GoogleFonts.kanit(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: cardTextColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_isParent) ...[
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: () => _showEditStudyDialog(study),
                                        child: Container(
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: cardTextColor.withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(7),
                                          ),
                                          child: Icon(Icons.edit_rounded, size: 11, color: cardTextColor),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      GestureDetector(
                                        onTap: () => _deleteStudy(studyId),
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
                                if (note != null && note.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    note,
                                    style: GoogleFonts.kanit(fontSize: 10, color: cardTextColorSoft),
                                  ),
                                ],
                              ],
                            ),
                            ),
                          ),
                        );
                      })
                        ..add(SizedBox(
                          width: double.infinity,
                          height: _studyList.length * 85 + 140,
                        )),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}