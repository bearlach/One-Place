import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// ============================================================
/// KONSTANTA NAMA TABEL — biar gampang diganti sekali dari sini
/// kalau suatu saat nama tabelnya berubah lagi.
/// ============================================================
class _RewardTables {
  static const rewards = 'rewards';
  static const child = 'child';
  static const chores = 'chores';
  static const study = 'study';
  static const rewardPoints = 'reward_points';
}

class RewardScreen extends StatefulWidget {
  const RewardScreen({super.key, required this.roomId});

  final dynamic roomId;

  @override
  State<RewardScreen> createState() => _RewardScreenState();
}

class _RewardScreenState extends State<RewardScreen> {
  static const Color brown = Color(0xFF694A47);
  static const Color teal = Color(0xFF96C1C5);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);

  bool _isLoading = true;
  bool _isParent = false;
  bool _isClaiming = false;
  String? _loadError;

  List<Map<String, dynamic>> _rewards = [];
  List<Map<String, dynamic>> _childrenInRoom = [];

  // Total poin per anak (id_user -> poin tersisa)
  Map<String, int> _childPoints = {};

  // Untuk parent: anak mana yang lagi dilihat total poinnya
  String? _selectedChildIdForView;

  String? _myUserId;

  final SupabaseClient _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    setState(() {
      _isLoading = true;
      _loadError = null;
    });

    _myUserId = user.id;
    final role = user.userMetadata?['role'] as String? ?? 'child';
    _isParent = role == 'parents';

    try {
      final rewardsData = await _supabase
          .from(_RewardTables.rewards)
          .select()
          .eq('id_room', widget.roomId)
          .order('points_required', ascending: true);

      final childrenData = await _supabase
          .from(_RewardTables.child)
          .select('id_user, nama')
          .eq('id_room', widget.roomId);

      _rewards = List<Map<String, dynamic>>.from(rewardsData);
      _childrenInRoom = List<Map<String, dynamic>>.from(childrenData);

      // Hitung total poin tiap anak: poin dari chores yang selesai
      // + poin dari study, dikurangi poin yang udah kepake buat klaim.
      final Map<String, int> points = {};
      for (final child in _childrenInRoom) {
        final childId = child['id_user'] as String;
        points[childId] = await _calculateChildPoints(childId);
      }

      if (!_isParent) {
        // Anak cuma perlu poin dirinya sendiri.
        _selectedChildIdForView = _myUserId;
      } else if (_childrenInRoom.isNotEmpty) {
        _selectedChildIdForView ??= _childrenInRoom.first['id_user'] as String;
      }

      if (mounted) {
        setState(() {
          _childPoints = points;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Gagal load reward: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = e.toString();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal load reward: $e')),
        );
      }
    }
  }

  Future<int> _calculateChildPoints(String childId) async {
    final choresRows = await _supabase
        .from(_RewardTables.chores)
        .select('points')
        .eq('id_child', childId)
        .eq('status', 'selesai');

    final studyRows = await _supabase
        .from(_RewardTables.study)
        .select('points')
        .eq('id_child', childId);

    final claimRows = await _supabase
        .from(_RewardTables.rewardPoints)
        .select('points')
        .eq('id_user', childId);

    final choresPoints = List<Map<String, dynamic>>.from(choresRows)
        .fold<int>(0, (sum, row) => sum + ((row['points'] as num?)?.toInt() ?? 0));

    final studyPoints = List<Map<String, dynamic>>.from(studyRows)
        .fold<int>(0, (sum, row) => sum + ((row['points'] as num?)?.toInt() ?? 0));

    final claimedPoints = List<Map<String, dynamic>>.from(claimRows)
        .fold<int>(0, (sum, row) => sum + ((row['points'] as num?)?.toInt() ?? 0));

    return choresPoints + studyPoints - claimedPoints;
  }

  String _childName(String? childId) {
    if (childId == null) return '-';
    final match = _childrenInRoom.where((c) => c['id_user'] == childId);
    if (match.isEmpty) return '-';
    return match.first['nama'] as String? ?? '-';
  }

  // ============================================================
  // Tambah reward baru (khusus orang tua).
  // ============================================================
  Future<void> _showAddRewardDialog() async {
    final nameController = TextEditingController();
    final descController = TextEditingController();
    final costController = TextEditingController(text: '50');

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
          title: Text(
            'Tambah Reward',
            style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'Nama reward',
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
                  controller: costController,
                  keyboardType: TextInputType.number,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'Poin dibutuhkan',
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
                final name = nameController.text.trim();
                if (name.isEmpty) return;

                try {
                  final currentUser = _supabase.auth.currentUser;
                  await _supabase.from(_RewardTables.rewards).insert({
                    'id_room': widget.roomId,
                    'id_parent': currentUser?.id,
                    'judul': name,
                    'deskripsi': descController.text.trim(),
                    'points_required': int.tryParse(costController.text) ?? 0,
                  });

                  if (context.mounted) Navigator.pop(context);
                  _loadData();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Gagal nambah reward: $e')),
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
  // Edit reward (khusus orang tua).
  // ============================================================
  Future<void> _showEditRewardDialog(Map<String, dynamic> reward) async {
    final nameController = TextEditingController(text: reward['judul'] as String? ?? '');
    final descController = TextEditingController(text: reward['deskripsi'] as String? ?? '');
    final costController = TextEditingController(text: '${reward['points_required'] ?? 0}');
    final rewardId = reward['id_reward'] as String;

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 16, 12),
          title: Text(
            'Edit Reward',
            style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameController,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'Nama reward',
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
                  controller: costController,
                  keyboardType: TextInputType.number,
                  style: GoogleFonts.kanit(fontSize: 11),
                  decoration: InputDecoration(
                    labelText: 'Poin dibutuhkan',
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
                final name = nameController.text.trim();
                if (name.isEmpty) return;

                try {
                  await _supabase.from(_RewardTables.rewards).update({
                    'judul': name,
                    'deskripsi': descController.text.trim(),
                    'points_required': int.tryParse(costController.text) ?? 0,
                  }).eq('id_reward', rewardId);

                  if (context.mounted) Navigator.pop(context);
                  _loadData();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Gagal update reward: $e')),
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
  // Hapus reward (khusus orang tua), dengan konfirmasi dulu.
  // ============================================================
  Future<void> _deleteReward(String rewardId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('Hapus Reward', style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600)),
        content: Text(
          'Reward ini akan dihapus permanen. Yakin?',
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Batal', style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Hapus',
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.red, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _supabase.from(_RewardTables.rewards).delete().eq('id_reward', rewardId);

      if (!mounted) return;
      _loadData();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reward berhasil dihapus', style: GoogleFonts.kanit(fontSize: 11))),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menghapus reward: $e')),
        );
      }
    }
  }

  // ============================================================
  // Klaim reward (anak). Poin langsung berkurang setelah klaim
  // dicatat lewat tabel reward_points.
  // ============================================================
  Future<void> _claimReward(Map<String, dynamic> reward) async {
    final cost = (reward['points_required'] as num?)?.toInt() ?? 0;
    final myPoints = _childPoints[_myUserId] ?? 0;

    if (myPoints < cost) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Poin kamu belum cukup buat reward ini', style: GoogleFonts.kanit(fontSize: 11))),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text('Klaim Reward', style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600)),
        content: Text(
          'Tukar $cost poin buat "${reward['judul']}"?',
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Batal', style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Klaim',
              style: GoogleFonts.kanit(fontSize: 11, color: brown, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isClaiming = true);

    try {
      await _supabase.from(_RewardTables.rewardPoints).insert({
        'id_reward': reward['id_reward'],
        'id_user': _myUserId,
        'deskripsi': 'Klaim reward: ${reward['judul']}',
        'points': cost,
      });

      if (!mounted) return;
      await _loadData();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Reward berhasil diklaim! 🎉',
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal klaim reward: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isClaiming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_loadError != null) {
      return Scaffold(
        backgroundColor: offWhite,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline_rounded, size: 40, color: Colors.redAccent),
                const SizedBox(height: 12),
                Text(
                  'Gagal memuat reward',
                  style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  _loadError!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: _loadData,
                  style: ElevatedButton.styleFrom(backgroundColor: brown),
                  child: Text('Coba Lagi', style: GoogleFonts.kanit(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final viewedChildId = _isParent ? _selectedChildIdForView : _myUserId;
    final viewedPoints = viewedChildId != null ? (_childPoints[viewedChildId] ?? 0) : 0;

    return Scaffold(
      backgroundColor: offWhite,
      body: Column(
        children: [
          // HEADER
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
                        'Reward',
                        style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.black87),
                      ),
                      if (_isParent)
                        GestureDetector(
                          onTap: _showAddRewardDialog,
                          child: Text(
                            '+ Add More',
                            style: GoogleFonts.kanit(fontSize: 11, fontWeight: FontWeight.w600, color: brown),
                          ),
                        )
                      else
                        const SizedBox(width: 30),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Dropdown pilih anak (khusus parent, kalau anak lebih dari 1)
                if (_isParent && _childrenInRoom.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: DropdownButton<String>(
                        value: _selectedChildIdForView,
                        underline: const SizedBox.shrink(),
                        isExpanded: true,
                        style: GoogleFonts.kanit(fontSize: 11, color: Colors.black87),
                        items: _childrenInRoom.map((c) {
                          return DropdownMenuItem<String>(
                            value: c['id_user'] as String,
                            child: Text(c['nama'] as String? ?? 'Anak'),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() => _selectedChildIdForView = value);
                        },
                      ),
                    ),
                  ),

                // Kartu total poin
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: brown,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.stars_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isParent ? _childName(viewedChildId) : 'Total Poin Kamu',
                            style: GoogleFonts.kanit(fontSize: 10, color: Colors.white70),
                          ),
                          Text(
                            '$viewedPoints Poin',
                            style: GoogleFonts.kanit(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // LIST REWARD
          Expanded(
            child: _rewards.isEmpty
                ? Center(
                    child: Text(
                      _isParent
                          ? 'Belum ada reward.\nTap "+ Add More" buat bikin.'
                          : 'Belum ada reward tersedia',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.kanit(fontSize: 11, color: Colors.black45),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    itemCount: _rewards.length,
                    itemBuilder: (context, index) {
                      final reward = _rewards[index];
                      final cost = (reward['points_required'] as num?)?.toInt() ?? 0;
                      final desc = reward['deskripsi'] as String?;
                      final progress = cost > 0 ? (viewedPoints / cost).clamp(0.0, 1.0) : 1.0;
                      final canClaim = viewedPoints >= cost;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 8, offset: const Offset(0, 3)),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: cream,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(Icons.card_giftcard_rounded, color: brown, size: 18),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        reward['judul'] as String? ?? '',
                                        style: GoogleFonts.kanit(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.black87,
                                        ),
                                      ),
                                      Text(
                                        '$cost Poin',
                                        style: GoogleFonts.kanit(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                          color: brown,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_isParent) ...[
                                  GestureDetector(
                                    onTap: () => _showEditRewardDialog(reward),
                                    child: Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: brown.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(Icons.edit_rounded, size: 13, color: brown),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  GestureDetector(
                                    onTap: () => _deleteReward(reward['id_reward'] as String),
                                    child: Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: Colors.red.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(Icons.delete_outline_rounded, size: 13, color: Colors.redAccent),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            if (desc != null && desc.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                desc,
                                style: GoogleFonts.kanit(fontSize: 10, color: Colors.black54),
                              ),
                            ],
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 6,
                                backgroundColor: Colors.grey.shade200,
                                color: canClaim ? Colors.green : teal,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$viewedPoints / $cost poin',
                              style: GoogleFonts.kanit(fontSize: 9, color: Colors.black45),
                            ),
                            if (!_isParent) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed: canClaim && !_isClaiming ? () => _claimReward(reward) : null,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: canClaim ? brown : Colors.grey.shade300,
                                    minimumSize: const Size(0, 36),
                                  ),
                                  child: Text(
                                    canClaim ? 'Klaim Reward' : 'Poin Belum Cukup',
                                    style: GoogleFonts.kanit(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: canClaim ? Colors.white : Colors.black45,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}