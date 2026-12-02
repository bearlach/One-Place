import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/character_avatar_resolver.dart';
import '../services/character_catalog.dart';
import '../services/character_service.dart';
import '../theme/app_theme.dart';
import '../widgets/character_avatar.dart';
import '../widgets/feature_locked_screen.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'create_room_screen.dart';
import 'join_room_screen.dart';
import 'sign_in_screen.dart';
import 'todo_screen.dart';
import 'location_screen.dart';
import 'emergency_screen.dart';
import 'family_room_screen.dart';
import 'group_chat_screen.dart';
import 'notification_screen.dart';
import 'activity_report_screnn.dart';
import 'calender_screen.dart';
import 'gallery_screen.dart';
import 'profile_screen.dart';
import 'note_detail_screen.dart';
import 'character_customization_screen.dart';
import 'recipes_screen.dart';
import 'meal_planner_screen.dart';
import '../services/oneplace_session.dart';
import '../services/premium_gate.dart';
import '../services/room_feature_catalog.dart';
import '../services/room_feature_service.dart';
import '../services/room_refresh_notifier.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static Color get primaryBrown => AppColors.brown;
  static Color get lightCream => AppColors.cream;
  static Color get bgColor => AppColors.offWhite;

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
  bool _freshRoomLoaded = false;
  bool _freshNotesLoaded = false;
  bool _roomFetchInFlight = false;
  bool _roomRefreshQueued = false;
  DateTime? _lastRoomFetchAt;
  bool _parentInRoom = false;
  Set<String> _openFeatureKeys = <String>{};
  String? _selectedFeatureId = RoomFeatureCatalog.groupChatId;
  CharacterCatalog? _characterCatalog;
  CharacterAvatarSource? _avatarSource;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    RoomRefreshNotifier.instance.addListener(_onRoomChanged);
    unawaited(_restoreCachedRoom());
    _fetchRoomId();
    unawaited(_loadMyAvatar());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    RoomRefreshNotifier.instance.removeListener(_onRoomChanged);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _fetchRoomId(force: true);
    }
  }

  void _onRoomChanged() {
    if (mounted) _fetchRoomId(force: true);
  }

  Future<void> _loadMyAvatar() async {
    try {
      final catalog = await CharacterCatalog.load();
      final source = await CharacterService.instance.loadAvatarSource(
        photoUrl: _userPhotoUrl,
        catalog: catalog,
      );
      if (!mounted) return;
      setState(() {
        _characterCatalog = catalog;
        _avatarSource = source;
      });
    } catch (error) {
      debugPrint('Gagal memuat avatar karakter Home: $error');
    }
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

  Widget _myAvatarWidget() {
    final source = _avatarSource;
    final catalog = _characterCatalog;
    final look = source?.look;
    if (look != null && catalog != null) {
      return CharacterAvatar(
        baseId: look.base,
        equippedItems: look.items,
        catalog: catalog,
        size: 40,
      );
    }

    final url = source?.url ?? _userPhotoUrl;
    return url != null
        ? Image.network(
            url,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              color: lightCream,
              child: Icon(Icons.person, color: primaryBrown, size: 20),
            ),
          )
        : Container(
            color: lightCream,
            child: Icon(Icons.person, color: primaryBrown, size: 20),
          );
  }

  bool get _isParent => _parentInRoom;

  String _featureTitle(String id) {
    switch (id) {
      case RoomFeatureCatalog.groupChatId:
        return 'group_chat_multiline'.tr();
      case RoomFeatureCatalog.choresId:
        return 'chores'.tr();
      case RoomFeatureCatalog.recipesId:
        return 'home.feature_recipes'.tr();
      case RoomFeatureCatalog.mealPlannerId:
        return 'home.feature_meal_planner'.tr();
      case RoomFeatureCatalog.locationId:
        return 'location'.tr();
      case RoomFeatureCatalog.emergencyId:
        return 'emergency'.tr();
      case RoomFeatureCatalog.activityReportId:
        return 'home.feature_activity_report'.tr();
      case RoomFeatureCatalog.calendarId:
        return 'calendar'.tr();
      case RoomFeatureCatalog.galleryId:
        return 'gallery_family'.tr();
      case RoomFeatureCatalog.characterId:
        return 'home.feature_character'.tr();
      default:
        return RoomFeatureCatalog.labelOf(id);
    }
  }

  void _clearRoomState() {
    final previousRoomId = _roomId;
    _roomId = null;
    _roomName = '';
    _roomCode = null;
    _roomPhotoUrl = null;
    _memberCount = 1;
    _enabledFeatureIds = [];
    _featureIconUrls = {};
    _memberNames = {};
    _memberPhotos = {};
    _latestNotes = [];
    _openFeatureKeys = <String>{};
    _parentInRoom = false;
    _loadingRoom = false;
    _freshRoomLoaded = false;
    _freshNotesLoaded = false;
    if (previousRoomId != null) unawaited(_clearNotesCache(previousRoomId));
    unawaited(_clearRoomCache());
  }

  static const String _roomCacheKey = 'oneplace_room_cache';
  static const String _notesCachePrefix = 'oneplace_notes_cache_';
  static const Duration _recentFetchGuard = Duration(milliseconds: 600);
  static const Duration _roomQueryTimeout = Duration(seconds: 6);

  String _notesCacheKey(dynamic roomId) => '$_notesCachePrefix$roomId';

  Future<void> _restoreCachedRoom() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_roomCacheKey);
      if (raw == null || !mounted || _freshRoomLoaded) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final id = data['id_room'];
      if (id == null) return;
      final features = data['features'];
      final namesRaw = data['member_names'];
      final photosRaw = data['member_photos'];
      final openRaw = data['open_feature_keys'];
      if (!mounted || _freshRoomLoaded) return;
      setState(() {
        _roomId = id.toString();
        _roomName = data['nama_room'] as String? ?? '';
        _roomCode = data['kode'] as String?;
        _roomPhotoUrl = data['photo_url'] as String?;
        _enabledFeatureIds = features is List
            ? features.map((e) => e.toString()).toList()
            : <String>[];
        final cachedCount = data['member_count'];
        _memberCount = cachedCount is num ? cachedCount.round() : 1;
        _memberNames = namesRaw is Map
            ? Map<String, String>.from(
                namesRaw.map((k, v) => MapEntry(k.toString(), v.toString())),
              )
            : <String, String>{};
        _memberPhotos = photosRaw is Map
            ? Map<String, String?>.from(
                photosRaw.map((k, v) => MapEntry(k.toString(), v?.toString())),
              )
            : <String, String?>{};
        _openFeatureKeys = openRaw is List
            ? openRaw.map((e) => e.toString()).toSet()
            : <String>{};
        _parentInRoom = data['is_parent'] == true;
        _loadingRoom = false;
      });
      unawaited(_restoreCachedNotes(id));
    } catch (e) {
      debugPrint('Gagal memulihkan cache room Home: $e');
    }
  }

  Future<void> _restoreCachedNotes(dynamic roomId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_notesCacheKey(roomId));
      if (raw == null || _freshNotesLoaded || !mounted) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List || _freshNotesLoaded || !mounted) return;
      setState(() {
        _latestNotes = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      });
    } catch (e) {
      debugPrint('Gagal memulihkan cache catatan Home: $e');
    }
  }

  Future<void> _cacheNotes(
    dynamic roomId,
    List<Map<String, dynamic>> notes,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_notesCacheKey(roomId), jsonEncode(notes));
    } catch (e) {
      debugPrint('Gagal simpan cache catatan Home: $e');
    }
  }

  Future<void> _clearNotesCache(dynamic roomId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_notesCacheKey(roomId));
    } catch (e) {
      debugPrint('Gagal hapus cache catatan Home: $e');
    }
  }

  Future<void> _cacheRoom(
    dynamic roomId,
    Map<String, dynamic> room,
    bool parentInRoom, {
    int? memberCount,
    Map<String, String>? memberNames,
    Map<String, String?>? memberPhotos,
    Set<String>? openFeatureKeys,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _roomCacheKey,
        jsonEncode({
          'id_room': roomId.toString(),
          'nama_room': room['nama_room'],
          'kode': room['kode'],
          'photo_url': room['photo_url'],
          'features': RoomFeatureCatalog.normalizeIds(room['features']),
          'is_parent': parentInRoom,
          'member_count': memberCount ?? _memberCount,
          'member_names': memberNames ?? _memberNames,
          'member_photos': memberPhotos ?? _memberPhotos,
          'open_feature_keys': (openFeatureKeys ?? _openFeatureKeys).toList(),
        }),
      );
    } catch (e) {
      debugPrint('Gagal simpan cache room Home: $e');
    }
  }

  Future<void> _clearRoomCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_roomCacheKey);
    } catch (e) {
      debugPrint('Gagal hapus cache room Home: $e');
    }
  }

  Future<T> _timedQuery<T>(String label, Future<T> future) async {
    final sw = Stopwatch()..start();
    try {
      final result = await future.timeout(_roomQueryTimeout);
      debugPrint('TIMING _fetchRoomId [$label]: ${sw.elapsedMilliseconds} ms');
      return result;
    } catch (e) {
      debugPrint(
        'TIMING _fetchRoomId [$label] gagal (${sw.elapsedMilliseconds} ms): $e',
      );
      rethrow;
    }
  }

  bool _isTimeoutError(Object error) {
    if (error is TimeoutException) return true;
    if (error is ParallelWaitError) {
      return error.errors.toString().contains('TimeoutException');
    }
    return false;
  }

  void _showRoomLoadError(String message) {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            duration: const Duration(seconds: 6),
            action: SnackBarAction(
              label: 'home.retry'.tr(),
              onPressed: _fetchRoomId,
            ),
          ),
        );
    });
  }

  /// Query pendukung (anggota, fitur, daftar anggota) tidak boleh menggagalkan
  /// seluruh beranda. Kalau gagal/timeout, pakai nilai kosong dan tetap tampilkan
  /// room yang sudah ditemukan.
  Future<T> _bestEffort<T>(String label, Future<T> future, T fallback) async {
    final sw = Stopwatch()..start();
    try {
      final result = await future.timeout(_roomQueryTimeout);
      debugPrint('TIMING $label OK: ${sw.elapsedMilliseconds} ms');
      return result;
    } catch (e) {
      debugPrint(
        'TIMING $label gagal (${sw.elapsedMilliseconds} ms), pakai fallback: $e',
      );
      return fallback;
    }
  }

  Future<dynamic> _findRoomIdForUser(SupabaseClient supabase, User user) async {
    final role = user.userMetadata?['role'] as String? ?? 'child';
    final preferredTable = role == 'child' ? 'child' : 'parents';
    final otherTable = preferredTable == 'child' ? 'parents' : 'child';

    // Dua lookup yang paling mungkin langsung paralel. Tabel lawan hanya
    // dipanggil kalau keduanya kosong (misal metadata role basi setelah OAuth).
    final (preferredRows, adminRows) = await (
      _bestEffort<List<Map<String, dynamic>>>(
        'cari_room_$preferredTable',
        supabase
            .from(preferredTable)
            .select('id_room')
            .eq('id_user', user.id)
            .limit(1),
        const <Map<String, dynamic>>[],
      ),
      // Fallback: room sudah dibuat tetapi id_room tidak tersimpan di tabel peran.
      _bestEffort<List<Map<String, dynamic>>>(
        'cari_room_fallback_id_admin',
        supabase
            .from('family_room')
            .select('id_room')
            .eq('id_admin', user.id)
            .limit(1),
        const <Map<String, dynamic>>[],
      ),
    ).wait;

    for (final rows in [preferredRows, adminRows]) {
      for (final row in rows) {
        final id = row['id_room'];
        if (id != null) return id;
      }
    }

    final otherRows = await _bestEffort<List<Map<String, dynamic>>>(
      'cari_room_$otherTable',
      supabase
          .from(otherTable)
          .select('id_room')
          .eq('id_user', user.id)
          .limit(1),
      const <Map<String, dynamic>>[],
    );
    for (final row in otherRows) {
      final id = row['id_room'];
      if (id != null) return id;
    }
    return null;
  }

  /// Guard supaya notifier, lifecycle, dan tap berturut-turu tidak menjalankan
  /// 8+ query yang sama bersamaan. Force dipakai saat room benar-benar berubah.
  Future<void> _fetchRoomId({bool force = false}) async {
    if (_roomFetchInFlight) {
      if (force) _roomRefreshQueued = true;
      return;
    }
    final now = DateTime.now();
    if (!force &&
        _lastRoomFetchAt != null &&
        now.difference(_lastRoomFetchAt!) < _recentFetchGuard) {
      return;
    }

    _roomFetchInFlight = true;
    _lastRoomFetchAt = now;
    try {
      await _fetchRoomIdNow();
    } finally {
      _roomFetchInFlight = false;
      if (_roomRefreshQueued) {
        _roomRefreshQueued = false;
        unawaited(_fetchRoomId(force: true));
      }
    }
  }

  Future<void> _fetchRoomIdNow() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;

    if (user == null) {
      if (mounted) setState(_clearRoomState);
      return;
    }

    final totalSw = Stopwatch()..start();

    try {
      final dynamic roomId = await _findRoomIdForUser(supabase, user);

      if (roomId == null) {
        if (mounted) setState(_clearRoomState);
        return;
      }

      // Satu-satunya query wajib: room itu sendiri. Query pendukung di bawah
      // tidak boleh membuat room yang sudah ada dianggap gagal dimuat.
      final dynamic room = await _timedQuery(
        'family_room',
        supabase
            .from('family_room')
            .select()
            .eq('id_room', roomId)
            .maybeSingle(),
      );

      if (room == null) {
        if (mounted) setState(_clearRoomState);
        return;
      }

      final isAdmin = room['id_admin']?.toString() == user.id;
      final features = RoomFeatureCatalog.normalizeIds(room['features']);

      // Tampilkan room SEGERA setelah data utama didapat. Jumlah anggota,
      // daftar anggota, dan fitur premium menyusul di background.
      if (!mounted) return;
      final roomChanged = _roomId?.toString() != roomId.toString();
      setState(() {
        if (roomChanged) {
          _latestNotes = [];
          _freshNotesLoaded = false;
        }
        _roomId = roomId;
        _roomName = (room['nama_room'] as String?) ?? '';
        _roomCode = room['kode'] as String?;
        _roomPhotoUrl = room['photo_url'] as String?;
        _enabledFeatureIds = features;
        _featureIconUrls = {
          for (final entry in RoomFeatureCatalog.customIconColumns.entries)
            entry.key: room[entry.value] as String?,
        };
        _parentInRoom = isAdmin;
        _loadingRoom = false;
      });
      _freshRoomLoaded = true;
      unawaited(_cacheRoom(roomId, room, isAdmin));

      // Siapkan fitur premium dari paket room lebih dulu. RPC tetap dipanggil
      // di bawah, tapi kalau lambat/gagal fitur yang sudah dibayar tetap terbuka.
      final roomPremium = OnePlaceSession.premiumAktifFromRow(room);
      await RoomFeatureService.setFallback(
        roomId,
        roomPremium
            ? RoomFeatureCatalog.featureKeysForPlan(
                room['plan_code']?.toString(),
              )
            : const <String>[],
      );

      final (
        parentInRoomFromTable,
        memberCount,
        parentsInRoom,
        childInRoom,
        openFeatureKeys,
      ) = await (
        _bestEffort<bool>(
          'isParent',
          OnePlaceSession.isParent(roomId, user.id),
          false,
        ),
        _bestEffort<int>('memberCount', OnePlaceSession.memberCount(roomId), 1),
        _bestEffort<List<Map<String, dynamic>>>(
          'parents',
          supabase
              .from('parents')
              .select('id_user, nama, photo_url')
              .eq('id_room', roomId),
          const <Map<String, dynamic>>[],
        ),
        _bestEffort<List<Map<String, dynamic>>>(
          'child',
          supabase
              .from('child')
              .select('id_user, nama, photo_url')
              .eq('id_room', roomId),
          const <Map<String, dynamic>>[],
        ),
        _bestEffort<Set<String>>(
          'RoomFeatureService.refresh',
          RoomFeatureService.refresh(roomId),
          const <String>{},
        ),
      ).wait;

      if (!mounted) return;
      final memberNames = <String, String>{};
      final memberPhotos = <String, String?>{};

      // RPC fitur bisa timeout. Pakai cache/fallback paket supaya fitur yang
      // sudah dibayar tidak ikut terkunci.
      final effectiveOpenKeys = openFeatureKeys.isEmpty
          ? RoomFeatureService.cached(roomId)
          : openFeatureKeys;

      for (final member in [
        ...List<Map<String, dynamic>>.from(parentsInRoom),
        ...List<Map<String, dynamic>>.from(childInRoom),
      ]) {
        final id = member['id_user']?.toString();
        if (id == null) continue;
        memberNames[id] =
            member['nama'] as String? ?? 'profile.default_name'.tr();
        memberPhotos[id] = member['photo_url'] as String?;
      }

      // Admin room pasti orang tua, walau tabel parents tidak terbaca.
      final parentInRoom = parentInRoomFromTable || isAdmin;
      setState(() {
        _memberCount = memberCount;
        _memberNames = memberNames;
        _memberPhotos = memberPhotos;
        _parentInRoom = parentInRoom;
        _openFeatureKeys = effectiveOpenKeys;
      });
      unawaited(
        _cacheRoom(
          roomId,
          room,
          parentInRoom,
          memberCount: memberCount,
          memberNames: memberNames,
          memberPhotos: memberPhotos,
          openFeatureKeys: effectiveOpenKeys,
        ),
      );
      // Catatan diambil di background setelah data utama tampil.
      unawaited(_fetchLatestNotes(roomId));

      totalSw.stop();
      debugPrint(
        'TIMING _fetchRoomId total selesai: ${totalSw.elapsedMilliseconds} ms',
      );
    } catch (e) {
      totalSw.stop();
      debugPrint(
        'Gagal load data room Home (${totalSw.elapsedMilliseconds} ms): $e',
      );
      if (!mounted) return;
      setState(() {
        _loadingRoom = false;
      });
      final message = _isTimeoutError(e)
          ? 'home.room_load_timeout'.tr()
          : 'home.room_load_failed'.tr();
      _showRoomLoadError(message);
    }
  }

  Future<void> _fetchLatestNotes(dynamic roomId) async {
    try {
      // `todos` sudah punya id_room, jadi tidak perlu query `child` dulu.
      final rows = await Supabase.instance.client
          .from('todos')
          .select(
            'id_tugas, id_child, judul, deskripsi_tugas, status, bukti_foto, created_at',
          )
          .eq('id_room', roomId)
          .order('created_at', ascending: false)
          .limit(10)
          .timeout(_roomQueryTimeout);

      final notes = List<Map<String, dynamic>>.from(rows)
          .map(
            (row) => {
              'source': 'chores',
              'id': row['id_tugas'],
              'id_room': roomId,
              'id_child': row['id_child'],
              'title': row['judul'] ?? 'chores'.tr(),
              'subtitle': row['deskripsi_tugas'] ?? '',
              'status': row['status'],
              'bukti_foto': row['bukti_foto'],
              'created_at': row['created_at'],
            },
          )
          .toList();

      notes.sort(
        (a, b) => (b['created_at'] ?? '').toString().compareTo(
          (a['created_at'] ?? '').toString(),
        ),
      );

      if (!mounted || _roomId?.toString() != roomId.toString()) return;
      _freshNotesLoaded = true;
      unawaited(_cacheNotes(roomId, notes));
      setState(() {
        _latestNotes = notes.take(10).toList();
      });
    } catch (e) {
      // Jangan hapus cache saat jaringan gagal: tetap tampilkan catatan terakhir.
      debugPrint('Gagal muat catatan terbaru: $e');
    }
  }

  void _handleRoomAction(BuildContext context) async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;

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

      // create/join/keluar sudah memicu RoomRefreshNotifier; tidak perlu
      // mengulang seluruh query di sini.
      return;
    }

    if (_roomId == null) {
      final parentRows = await supabase
          .from('parents')
          .select('id_user')
          .eq('id_user', user.id)
          .limit(1);
      _parentInRoom = parentRows.isNotEmpty;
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
                  child: Icon(
                    Icons.add_home_rounded,
                    color: primaryBrown,
                    size: 20,
                  ),
                ),
                title: Text(
                  'home.create_new_room'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'home.create_new_room_subtitle'.tr(),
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
                  child: Icon(
                    Icons.group_add_rounded,
                    color: Colors.blue,
                    size: 20,
                  ),
                ),
                title: Text(
                  'home.join_existing_room'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'home.join_existing_room_subtitle'.tr(),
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

    // RoomRefreshNotifier sudah dipanggil create/join saat berhasil.
  }

  Future<void> _showLockedFeature(
    BuildContext context,
    String featureId,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FeatureLockedScreen(
          featureLabel: _featureTitle(featureId),
          roomId: _roomId,
          roomName: _roomName,
          isParent: _isParent,
          onUnlocked: () => unawaited(_fetchRoomId(force: true)),
        ),
      ),
    );
  }

  Future<void> _handleFeatureTap(BuildContext context, String featureId) async {
    if (!RoomFeatureCatalog.canView(featureId, isParent: _isParent) ||
        !RoomFeatureCatalog.canUse(featureId, isParent: _isParent)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('home.feature_unavailable'.tr())));
      return;
    }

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
      case RoomFeatureCatalog.groupChatId:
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

      case RoomFeatureCatalog.choresId:
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => TodoScreen(roomId: _roomId)),
        );
        _fetchLatestNotes(_roomId);
        break;

      case RoomFeatureCatalog.locationId:
        final premium = await RoomFeatureService.isOpen(
          _roomId,
          RoomFeatureCatalog.locationId,
        );
        if (!context.mounted) return;
        if (!premium) {
          final unlocked = await showPremiumRequiredDialog(
            context,
            roomId: _roomId,
            roomName: _roomName,
            isParent: _isParent,
            message: 'home.location_premium_required'.tr(),
          );
          if (unlocked && mounted) await _fetchRoomId(force: true);
          break;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => LocationScreen(roomId: _roomId)),
        );
        break;

      case RoomFeatureCatalog.recipesId:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                RecipesScreen(roomId: _roomId.toString(), roomName: _roomName),
          ),
        );
        break;

      case RoomFeatureCatalog.mealPlannerId:
        final mealOpen = await RoomFeatureService.isOpen(
          _roomId,
          RoomFeatureCatalog.mealPlannerId,
        );
        if (!context.mounted) return;
        if (!mealOpen) {
          await _showLockedFeature(context, featureId);
          break;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MealPlannerScreen(
              roomId: _roomId.toString(),
              roomName: _roomName,
            ),
          ),
        );
        break;

      case RoomFeatureCatalog.emergencyId:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EmergencyScreen(roomId: _roomId)),
        );
        break;

      case RoomFeatureCatalog.activityReportId:
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ActivityReportScreen(roomId: _roomId, roomName: _roomName),
          ),
        );
        break;

      case RoomFeatureCatalog.calendarId:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => CalenderScreen(roomId: _roomId)),
        );
        break;

      case RoomFeatureCatalog.galleryId:
        final galleryOpen = await RoomFeatureService.isOpen(
          _roomId,
          RoomFeatureCatalog.galleryId,
        );
        if (!context.mounted) return;
        if (!galleryOpen) {
          await _showLockedFeature(context, featureId);
          break;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GalleryScreen(roomId: _roomId, roomName: _roomName),
          ),
        );
        break;

      case RoomFeatureCatalog.characterId:
        final characterOpen = await RoomFeatureService.isOpen(
          _roomId,
          RoomFeatureCatalog.characterId,
        );
        if (!context.mounted) return;
        if (!characterOpen) {
          final unlocked = await showPremiumRequiredDialog(
            context,
            roomId: _roomId,
            roomName: _roomName,
            isParent: _isParent,
          );
          if (unlocked && mounted) await _fetchRoomId(force: true);
          break;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CharacterCustomizationScreen(roomId: _roomId),
          ),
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
            ? Center(
                child: CircularProgressIndicator(
                  color: primaryBrown,
                  strokeWidth: 2.5,
                ),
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
                                    _userName.isEmpty
                                        ? 'hi'.tr()
                                        : '${'hi'.tr()}, $_userName',
                                    style: GoogleFonts.kanit(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    'how_was_your_day'.tr(),
                                    style: GoogleFonts.kanit(
                                      fontSize: 11,
                                      color: Colors.grey.shade600,
                                    ),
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
                                          builder: (_) =>
                                              const NotificationScreen(),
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
                                            color: Colors.black.withValues(
                                              alpha: 0.04,
                                            ),
                                            blurRadius: 6,
                                            offset: const Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Icon(
                                        Icons.notifications_outlined,
                                        color: primaryBrown,
                                        size: 19,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () async {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => const ProfileScreen(),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: primaryBrown,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: ClipOval(child: _myAvatarWidget()),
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
                                image: AssetImage(
                                  'assets/images/banner_bg.jpg',
                                ),
                                fit: BoxFit.cover,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: primaryBrown.withValues(alpha: 0.12),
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
                                            Colors.black.withValues(alpha: 0.65),
                                            Colors.black.withValues(alpha: 0.08),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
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
                                          _selectedFeatureId =
                                              'create_join_room';
                                        });
                                        _handleRoomAction(context);
                                      },
                                    ),
                                  ]
                                : RoomFeatureCatalog.all
                                      .where(
                                        (feature) =>
                                            RoomFeatureCatalog.isAlwaysOn(
                                              feature.id,
                                            ) ||
                                            _enabledFeatureIds.contains(
                                              feature.id,
                                            ),
                                      )
                                      .where(
                                        (feature) => RoomFeatureCatalog.canView(
                                          feature.id,
                                          isParent: _isParent,
                                        ),
                                      )
                                      .where(
                                        (feature) =>
                                            RoomFeatureCatalog.isFeatureOpen(
                                              feature,
                                              _openFeatureKeys,
                                            ),
                                      )
                                      .map(
                                        (feature) => _featureItem(
                                          icon: feature.icon,
                                          title: _featureTitle(feature.id),
                                          isSelected:
                                              _selectedFeatureId == feature.id,
                                          customIconUrl:
                                              _featureIconUrls[feature.id],
                                          onTap: () => _handleFeatureTap(
                                            context,
                                            feature.id,
                                          ),
                                        ),
                                      )
                                      .toList(),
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
                border: isSelected
                    ? null
                    : Border.all(color: lightCream, width: 1.5),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: primaryBrown.withValues(alpha: 0.22),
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
    final featureId = RoomFeatureCatalog.choresId;
    final customIconUrl = _featureIconUrls[featureId];

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NoteDetailScreen(
              roomId: _roomId,
              note: {...note, 'icon_url': customIconUrl},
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
              color: Colors.black.withValues(alpha: 0.025),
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
                color: customIconUrl == null ? Colors.blue.shade50 : null,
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
                      Icons.checklist_rounded,
                      color: Colors.blue.shade700,
                      size: 19,
                    ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    note['title'] ?? 'home.untitled'.tr(),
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
                    style: GoogleFonts.kanit(
                      fontSize: 9.5,
                      color: Colors.grey.shade600,
                    ),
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
              child: Icon(
                Icons.chevron_right_rounded,
                color: primaryBrown,
                size: 16,
              ),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: lightCream,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.sticky_note_2_rounded,
              color: primaryBrown,
              size: 22,
            ),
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
                  style: GoogleFonts.kanit(
                    fontSize: 9.5,
                    color: Colors.grey.shade500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
