import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'create_room_screen.dart';
import 'join_room_screen.dart';
import 'sign_in_screen.dart';
import 'chat_screen.dart';
import 'study_screen.dart';
import 'chores_screen.dart';
import 'location_screen.dart';
import 'emergency_screen.dart';
import 'family_room_screen.dart';
import 'group_chat_screen.dart';
import 'notification_screen.dart';
import 'reward_screen.dart';
import 'profile_screen.dart';
import 'note_detail_screen.dart';
import 'character_customization_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const Color primaryBrown = Color(0xFF694A47);
  static const Color lightCream = Color(0xFFFFF0D3);
  static const Color bgColor = Color(0xFFF9F7F7);

  dynamic _roomId;
  String _roomName = '';
  String? _roomCode;
  String? _roomPhotoUrl;

  int _memberCount = 1;
  List<String> _enabledFeatureIds = [];
  List<Map<String, dynamic>> _latestNotes = [];

  // Nama & foto tiap anggota room (id_user -> nama / foto),
  // dipakai buat ditampilkan di GroupChatScreen
  Map<String, String> _memberNames = {};
  Map<String, String?> _memberPhotos = {};

  // URL icon custom tiap fitur (diisi kalau orang tua sudah upload icon-nya)
  Map<String, String?> _featureIconUrls = {};

  bool _loadingRoom = true;
  bool _isPremium = false;
  String? _selectedFeatureId = 'group_chat';

  @override
  void initState() {
    super.initState();
    _fetchRoomId();
  }

  String get _userName {
    final user = Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['name'] as String?;
    return (name != null && name.isNotEmpty) ? name : '';
  }

  String? get _userPhotoUrl {
    final user = Supabase.instance.client.auth.currentUser;
    return user?.userMetadata?['photo_url'] as String?;
  }

  bool get _isParent {
    final user = Supabase.instance.client.auth.currentUser;
    final role = user?.userMetadata?['role'] as String? ?? 'child';
    return role == 'parents';
  }

  Future<void> _fetchRoomId() async {
    final user = Supabase.instance.client.auth.currentUser;

    if (user == null) {
      if (mounted) {
        setState(() {
          _loadingRoom = false;
        });
      }
      return;
    }

    try {
      final table = _isParent ? 'parents' : 'child';

      final data = await Supabase.instance.client
          .from(table)
          .select('id_room')
          .eq('id_user', user.id)
          .maybeSingle();

      final roomId = data?['id_room'];

      List<String> features = [];
      String roomName = '';
      String? roomCode;
      String? roomPhotoUrl;
      int memberCount = 1;
      Map<String, String?> featureIconUrls = {};
      Map<String, String> memberNames = {};
      Map<String, String?> memberPhotos = {};
      Map<String, dynamic>? roomData;

      if (roomId != null) {
        roomData = await Supabase.instance.client
            .from('family_room')
            .select(
              'features, nama_room, kode, photo_url, anggota, '
              'study_icon_url, chore_icon_url, location_icon_url, emergency_icon_url, '
              'is_premium, premium_expires_at',
            )
            .eq('id_room', roomId)
            .maybeSingle();

        final rawFeatures = roomData?['features'];

        if (rawFeatures is List) {
          features = rawFeatures.map((e) => e.toString()).toList();
        }

        roomName = (roomData?['nama_room'] as String?) ?? '';
        roomCode = roomData?['kode'] as String?;
        roomPhotoUrl = roomData?['photo_url'] as String?;
        memberCount = (roomData?['anggota'] as int?) ?? 1;

        final parentsCountRows = await Supabase.instance.client.from('parents').select('id_user').eq('id_room', roomId);
        final childCountRows = await Supabase.instance.client.from('child').select('id_user').eq('id_room', roomId);
        memberCount = parentsCountRows.length + childCountRows.length;

        featureIconUrls = {
          'study': roomData?['study_icon_url'] as String?,
          'chores': roomData?['chore_icon_url'] as String?,
          'location': roomData?['location_icon_url'] as String?,
          'emergency': roomData?['emergency_icon_url'] as String?,
        };

        // Ambil semua anggota room (parents + child) buat GroupChatScreen
        try {
          final parentsRows = await Supabase.instance.client
              .from('parents')
              .select('id_user, nama')
              .eq('id_room', roomId);

          final childRows = await Supabase.instance.client
              .from('child')
              .select('id_user, nama')
              .eq('id_room', roomId);

          for (final row in [
            ...List<Map<String, dynamic>>.from(parentsRows),
            ...List<Map<String, dynamic>>.from(childRows),
          ]) {
            final id = row['id_user']?.toString();
            if (id == null) continue;
            memberNames[id] = (row['nama'] as String?) ?? 'User';
            memberPhotos[id] = null; 
          }
        } catch (_) {
        }
      }

      if (!mounted) return;

      bool isPremium = roomData?['is_premium'] == true;
      final expiresAtRaw = roomData?['premium_expires_at'] as String?;
      final expiresAt = expiresAtRaw != null ? DateTime.tryParse(expiresAtRaw) : null;
      if (isPremium && expiresAt != null && expiresAt.isBefore(DateTime.now())) {
        isPremium = false;
      }

      setState(() {
        _roomId = roomId;
        _enabledFeatureIds = features;
        _roomName = roomName;
        _roomCode = roomCode;
        _roomPhotoUrl = roomPhotoUrl;
        _memberCount = memberCount;
        _featureIconUrls = featureIconUrls;
        _memberNames = memberNames;
        _memberPhotos = memberPhotos;
        _loadingRoom = false;
        _isPremium = isPremium;
      });

      if (roomId != null) {
        _fetchLatestNotes(roomId);
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loadingRoom = false;
      });
    }
  }

  Future<void> _fetchLatestNotes(dynamic roomId) async {
    try {
      final supabase = Supabase.instance.client;

      final childRows = await supabase
          .from('child')
          .select('id_user')
          .eq('id_room', roomId);

      final childIds = (childRows as List)
          .map((e) => e['id_user'].toString())
          .toList();

      if (childIds.isEmpty) {
        if (mounted) {
          setState(() {
            _latestNotes = [];
          });
        }
        return;
      }

      final studyRows = await supabase
          .from('study')
          .select('id_study, judul, deskripsi, nilai, created_at')
          .inFilter('id_child', childIds)
          .order('created_at', ascending: false)
          .limit(5);

      final choresRows = await supabase
          .from('chores')
          .select('id_tugas, judul, deskripsi_tugas, points, status, created_at')
          .inFilter('id_child', childIds)
          .order('created_at', ascending: false)
          .limit(5);

      final notes = <Map<String, dynamic>>[
        ...List<Map<String, dynamic>>.from(studyRows).map(
          (row) => {
            'source': 'study',
            'id': row['id_study'],
            'title': row['judul'] ?? 'Study',
            'subtitle': row['deskripsi'] ?? '',
            'nilai': row['nilai'],
            'created_at': row['created_at'],
          },
        ),
        ...List<Map<String, dynamic>>.from(choresRows).map(
          (row) => {
            'source': 'chores',
            'id': row['id_tugas'],
            'title': row['judul'] ?? 'Chores',
            'subtitle': row['deskripsi_tugas'] ?? '',
            'points': row['points'],
            'status': row['status'],
            'bukti_foto': row['bukti_foto'],
            'created_at': row['created_at'],
          },
        ),
      ];

      notes.sort(
        (a, b) => (b['created_at'] ?? '').compareTo(a['created_at'] ?? ''),
      );

      if (!mounted) return;

      setState(() {
        _latestNotes = notes.take(10).toList();
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _latestNotes = [];
        });
      }
    }
  }

  void _handleRoomAction(BuildContext context) async {
    final user = Supabase.instance.client.auth.currentUser;

    if (user == null) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SignInScreen()),
      );

      _fetchRoomId();
      return;
    }

    if (_roomId != null) {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => FamilyRoomScreen(
            roomId: _roomId,
            roomName: _roomName,
            enabledFeatureIds: _enabledFeatureIds,
            roomCode: _roomCode,
            memberCount: _memberCount,
            photoUrl: _roomPhotoUrl,
          ),
        ),
      );

      _fetchRoomId();
      return;
    }

    if (_isParent) {
      final choice = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 35,
                height: 3,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 15),
              ListTile(
                dense: true,
                leading: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: lightCream,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.add_home_rounded,
                    color: primaryBrown,
                    size: 20,
                  ),
                ),
                title: Text(
                  'Buat Room Baru',
                  style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Mulai ruang keluarga baru',
                  style: GoogleFonts.kanit(fontSize: 11, color: Colors.grey),
                ),
                onTap: () => Navigator.pop(context, 'create'),
              ),
              ListTile(
                dense: true,
                leading: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.group_add_rounded, color: Colors.blue, size: 20),
                ),
                title: Text(
                  'Join Room yang Sudah Ada',
                  style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  'Misal room yang sudah dibuat pasangan',
                  style: GoogleFonts.kanit(fontSize: 11, color: Colors.grey),
                ),
                onTap: () => Navigator.pop(context, 'join'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );

      if (choice == 'create') {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreateRoomScreen()),
        );
      } else if (choice == 'join') {
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const JoinRoomScreen()),
        );
      }
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const JoinRoomScreen()),
      );
    }

    _fetchRoomId();
  }

  void _handleFeatureTap(BuildContext context, String featureId) {
    if (_selectedFeatureId != featureId) {
      setState(() {
        _selectedFeatureId = featureId;
      });
      return;
    }

    if (_roomId == null) {
      _handleRoomAction(context);
      return;
    }

    switch (featureId) {
      case 'group_chat':
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GroupChatScreen(
              roomId: _roomId,
              roomName: _roomName,
              roomPhotoUrl: _roomPhotoUrl,
              memberNames: _memberNames,
              memberPhotos: _memberPhotos,
            ),
          ),
        );
        break;

      case 'study':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => StudyScreen(roomId: _roomId)),
        );
        break;

      case 'chores':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChoresScreen(roomId: _roomId)),
        );
        break;

      case 'location':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => LocationScreen(roomId: _roomId)),
        );
        break;

      case 'emergency':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EmergencyScreen(roomId: _roomId)),
        );
        break;

      case 'reward':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => RewardScreen(roomId: _roomId)),
        );
        break;

      case 'character':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => CharacterCustomizationScreen(roomId: _roomId)),
        );
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: _loadingRoom
            ? const Center(
                child: CircularProgressIndicator(color: primaryBrown, strokeWidth: 2.5),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 70,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _userName.isEmpty ? 'hi'.tr() : '${'hi'.tr()}, $_userName',
                                    style: GoogleFonts.kanit(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    'how_was_your_day'.tr(),
                                    style: GoogleFonts.kanit(fontSize: 11, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                              Row(
                                children: [
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const NotificationScreen(),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withOpacity(0.04),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: const Icon(
                                        Icons.notifications_outlined,
                                        color: primaryBrown,
                                        size: 19,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(builder: (_) => const ProfileScreen()),
                                      );
                                    },
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: primaryBrown, width: 1.5),
                                      ),
                                      child: ClipOval(
                                        child: _userPhotoUrl != null
                                            ? Image.network(
                                                _userPhotoUrl!,
                                                fit: BoxFit.cover,
                                                errorBuilder: (context, error, stackTrace) {
                                                  return Container(
                                                    color: lightCream,
                                                    child: const Icon(
                                                      Icons.person,
                                                      color: primaryBrown,
                                                      size: 20,
                                                    ),
                                                  );
                                                },
                                              )
                                            : Container(
                                                color: lightCream,
                                                child: const Icon(
                                                  Icons.person,
                                                  color: primaryBrown,
                                                  size: 20,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: () => _handleRoomAction(context),
                          child: Container(
                            height: 105,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(18),
                              image: const DecorationImage(
                                image: AssetImage('assets/images/banner_bg.jpg'),
                                fit: BoxFit.cover,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryBrown.withOpacity(0.12),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.black.withOpacity(0.65),
                                            Colors.black.withOpacity(0.08),
                                          ],
                                          begin: Alignment.bottomLeft,
                                          end: Alignment.topRight,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 18,
                                    bottom: 30,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'make_your_living'.tr(),
                                          style: GoogleFonts.darumadropOne(
                                            fontSize: 14,
                                            color: Colors.white,
                                          ),
                                        ),
                                        Text(
                                          'room_more_fun'.tr(),
                                          style: GoogleFonts.darumadropOne(
                                            fontSize: 14,
                                            color: lightCream,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        Text(
                          'features'.tr(),
                          style: GoogleFonts.kanit(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 78,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.only(left: 2),
                            children: _roomId == null
                                ? [
                                    _featureItem(
                                      icon: Icons.add_home_rounded,
                                      title: _isParent
                                          ? 'create_room_multiline'.tr()
                                          : 'join_room_multiline'.tr(),
                                      isSelected: true,
                                      onTap: () {
                                        setState(() {
                                          _selectedFeatureId = 'create_join_room';
                                        });
                                        _handleRoomAction(context);
                                      },
                                    ),
                                  ]
                                : [
                                    _featureItem(
                                      icon: Icons.chat_bubble_rounded,
                                      title: 'group_chat_multiline'.tr(),
                                      isSelected: _selectedFeatureId == 'group_chat',
                                      onTap: () => _handleFeatureTap(context, 'group_chat'),
                                    ),
                                    if (_enabledFeatureIds.contains('study'))
                                      _featureItem(
                                        icon: Icons.menu_book_rounded,
                                        title: 'study'.tr(),
                                        isSelected: _selectedFeatureId == 'study',
                                        customIconUrl: _featureIconUrls['study'],
                                        onTap: () => _handleFeatureTap(context, 'study'),
                                      ),
                                    if (_enabledFeatureIds.contains('chores'))
                                      _featureItem(
                                        icon: Icons.checklist_rounded,
                                        title: 'chores'.tr(),
                                        isSelected: _selectedFeatureId == 'chores',
                                        customIconUrl: _featureIconUrls['chores'],
                                        onTap: () => _handleFeatureTap(context, 'chores'),
                                      ),
                                    if (_enabledFeatureIds.contains('location'))
                                      _featureItem(
                                        icon: Icons.location_on_rounded,
                                        title: 'location'.tr(),
                                        isSelected: _selectedFeatureId == 'location',
                                        customIconUrl: _featureIconUrls['location'],
                                        onTap: () => _handleFeatureTap(context, 'location'),
                                      ),
                                    if (_enabledFeatureIds.contains('emergency'))
                                      _featureItem(
                                        icon: Icons.warning_amber_rounded,
                                        title: 'emergency'.tr(),
                                        isSelected: _selectedFeatureId == 'emergency',
                                        customIconUrl: _featureIconUrls['emergency'],
                                        onTap: () => _handleFeatureTap(context, 'emergency'),
                                      ),
                                    if (_enabledFeatureIds.contains('reward'))
                                      _featureItem(
                                        icon: Icons.emoji_events_rounded,
                                        title: 'Reward',
                                        isSelected: _selectedFeatureId == 'reward',
                                        customIconUrl: _featureIconUrls['reward'],
                                        onTap: () => _handleFeatureTap(context, 'reward'),
                                      ),
                                    if (_enabledFeatureIds.contains('character') && _isPremium)
                                      _featureItem(
                                        icon: Icons.face_retouching_natural_rounded,
                                        title: 'Karakter',
                                        isSelected: _selectedFeatureId == 'character',
                                        onTap: () => _handleFeatureTap(context, 'character'),
                                      ),
                                  ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'latest_notes'.tr(),
                          style: GoogleFonts.kanit(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: _latestNotes.isEmpty
                              ? _buildEmptyNoteCard()
                              : ListView.builder(
                                  padding: EdgeInsets.zero,
                                  itemCount: _latestNotes.length,
                                  itemBuilder: (context, index) {
                                    final note = _latestNotes[index];
                                    return _buildNoteCard(note, index);
                                  },
                                ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }

  // ============================================================
  // FEATURE ITEM
  // ============================================================

  Widget _featureItem({
    required IconData icon,
    required String title,
    required bool isSelected,
    String? customIconUrl,
    VoidCallback? onTap,
  }) {
    final circleColor = isSelected ? primaryBrown : Colors.white;
    final iconColor = isSelected ? Colors.white : primaryBrown;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 62,
        margin: const EdgeInsets.only(right: 9),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: circleColor,
                shape: BoxShape.circle,
                border: isSelected ? null : Border.all(color: lightCream, width: 1.5),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: primaryBrown.withOpacity(0.22),
                          blurRadius: 7,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : [],
                image: customIconUrl != null
                    ? DecorationImage(
                        image: NetworkImage(customIconUrl),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              child: customIconUrl != null
                  ? null
                  : Icon(icon, size: 21, color: iconColor),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: GoogleFonts.kanit(
                fontSize: 9,
                height: 1.05,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected ? Colors.black87 : Colors.grey.shade600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // NOTE CARD
  // ============================================================

  Widget _buildNoteCard(Map<String, dynamic> note, int index) {
    final isStudy = note['source'] == 'study';
    final featureId = isStudy ? 'study' : 'chores';
    final customIconUrl = _featureIconUrls[featureId];

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context, 
          MaterialPageRoute(
            builder: (_) => NoteDetailScreen(
              note: {
                ...note,
                'icon_url': customIconUrl,
              },
            ),
          ),
        );
      },
    child: Container(
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.025),
            blurRadius: 7,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: customIconUrl == null
                  ? (isStudy ? lightCream : Colors.blue.shade50)
                  : null,
              borderRadius: BorderRadius.circular(10),
              image: customIconUrl != null
                  ? DecorationImage(
                      image: NetworkImage(customIconUrl),
                      fit: BoxFit.cover,
                    )
                  : null,
            ),
            child: customIconUrl != null
                ? null
                : Icon(
                    isStudy ? Icons.menu_book_rounded : Icons.checklist_rounded,
                    color: isStudy ? primaryBrown : Colors.blue.shade700,
                    size: 19,
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  note['title'] ?? 'Tanpa Judul',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.kanit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  note['subtitle'] ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.kanit(fontSize: 9.5, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 7),
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.chevron_right_rounded, color: primaryBrown, size: 16),
          ),
        ],
      ),
    ),
  );
}

  // ============================================================
  // EMPTY NOTE
  // ============================================================

  Widget _buildEmptyNoteCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(color: lightCream, shape: BoxShape.circle),
            child: const Icon(Icons.sticky_note_2_rounded, color: primaryBrown, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'notes_here'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                Text(
                  'dont_forget_notes'.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.kanit(fontSize: 9.5, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}