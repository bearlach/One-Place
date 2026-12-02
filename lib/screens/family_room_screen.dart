import '../theme/app_theme.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'main_navigation_screen.dart';
import 'todo_screen.dart';
import 'location_screen.dart';
import 'emergency_screen.dart';
import 'group_chat_screen.dart';
import 'activity_report_screnn.dart';
import 'calender_screen.dart';
import 'gallery_screen.dart';
import 'premium_screen.dart';
import 'character_customization_screen.dart';
import 'recipes_screen.dart';
import 'meal_planner_screen.dart';
import '../services/oneplace_session.dart';
import '../services/premium_gate.dart';
import '../services/room_feature_catalog.dart';
import '../services/room_feature_service.dart';
import '../services/room_refresh_notifier.dart';
import '../services/family_room_service.dart';
import '../widgets/feature_locked_screen.dart';
import '../services/payment_service.dart';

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
  static Color get brown => AppColors.brown;
  static Color get teal => AppColors.teal;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;
  static Color get gold => AppColors.accent;

  late String _roomName;
  String? _photoUrl;
  bool _isUploadingPhoto = false;

  late List<String> _enabledFeatureIds;
  bool _isAddingFeature = false;

  bool _parentInRoom = false;
  bool _isRoomOwner = false;
  bool _isLeavingRoom = false;
  bool _isPremium = false;
  Set<String> _openFeatureKeys = <String>{};
  DateTime? _premiumExpiresAt;
  String? _planName;
  bool _isLoadingPremium = true;

  Map<String, String> get _iconColumns => RoomFeatureCatalog.customIconColumns;

  Map<String, String?> _featureIconUrls = {};
  String? _uploadingFeatureId;

  bool _isLoadingTodos = true;
  List<Map<String, dynamic>> _familyTodos = [];
  Map<String, String> _memberNames = {};
  Map<String, String?> _memberPhotos = {};
  late int _memberCount;
  int _memberCountRequest = 0;
  RealtimeChannel? _todosChannel;

  @override
  void initState() {
    super.initState();

    _roomName = widget.roomName;
    _photoUrl = widget.photoUrl;
    _enabledFeatureIds = RoomFeatureCatalog.normalizeIds(
      widget.enabledFeatureIds,
    );
    _memberCount = widget.memberCount;

    _loadFeatureIcons();
    _loadPremiumStatus();
    _loadRole();
    _loadMemberCount();
    _subscribeTodos();
  }

  @override
  void dispose() {
    final channel = _todosChannel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    super.dispose();
  }

  bool get _isParent => _parentInRoom;

  Future<void> _loadRole() async {
    final parent = await OnePlaceSession.isParent(widget.roomId);
    if (!mounted) return;
    setState(() => _parentInRoom = parent);

    try {
      final owner = await FamilyRoomService.isRoomOwner(widget.roomId);
      if (!mounted) return;
      setState(() => _isRoomOwner = owner);
    } catch (e) {
      debugPrint('Gagal cek pemilik room: $e');
    }

    await _loadFamilyTodos();
  }

  Future<void> _loadMemberCount() async {
    final request = ++_memberCountRequest;
    final count = await FamilyRoomService.memberCount(widget.roomId);
    if (!mounted || request != _memberCountRequest) return;
    if (_memberCount != count) setState(() => _memberCount = count);
  }

  void _subscribeTodos() {
    _todosChannel =
        Supabase.instance.client
            .channel('family-room-todos-${widget.roomId}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'todos',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'id_room',
                value: widget.roomId.toString(),
              ),
              callback: (_) => _loadFamilyTodos(),
            )
          ..subscribe();
  }

  Future<void> _loadFamilyTodos() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    try {
      final todosQuery = supabase
          .from('todos')
          .select()
          .eq('id_room', widget.roomId);

      final todosData = _isParent
          ? await todosQuery.order('created_at', ascending: false)
          : await todosQuery
                .eq('id_child', user.id)
                .order('created_at', ascending: false);

      final parentsData = await supabase
          .from('parents')
          .select('id_user, nama, photo_url')
          .eq('id_room', widget.roomId);
      final childrenData = await supabase
          .from('child')
          .select('id_user, nama, photo_url')
          .eq('id_room', widget.roomId);

      final names = <String, String>{};
      final photos = <String, String?>{};
      for (final member in [
        ...List<Map<String, dynamic>>.from(parentsData),
        ...List<Map<String, dynamic>>.from(childrenData),
      ]) {
        final id = member['id_user']?.toString();
        if (id == null) continue;
        names[id] = member['nama'] as String? ?? 'family.member'.tr();
        photos[id] = member['photo_url'] as String?;
      }

      if (!mounted) return;
      setState(() {
        _familyTodos = List<Map<String, dynamic>>.from(todosData);
        _memberNames = names;
        _memberPhotos = photos;
        _isLoadingTodos = false;
      });
    } catch (e) {
      debugPrint('Gagal load todo family room: $e');
      if (mounted) setState(() => _isLoadingTodos = false);
    }
  }

  String _creatorName(Map<String, dynamic> todo) {
    final id = todo['id_parent']?.toString();
    if (id != null && _memberNames.containsKey(id)) {
      return _memberNames[id]!;
    }
    return 'profile.role_parent'.tr();
  }

  String _assignedName(Map<String, dynamic> todo) {
    final id = todo['id_child']?.toString();
    if (id != null && _memberNames.containsKey(id)) {
      return _memberNames[id]!;
    }
    return 'gallery_unknown_uploader'.tr();
  }

  String _formattedDate(dynamic createdAt) {
    if (createdAt == null) return 'family.todo.date_unknown'.tr();
    final dt = DateTime.tryParse(createdAt.toString())?.toLocal();
    if (dt == null) return 'family.todo.date_unknown'.tr();
    return DateFormat('d MMM yyyy', context.locale.languageCode).format(dt);
  }

  String _todoStatusKey(String? status) {
    switch (status) {
      case 'menunggu_verifikasi':
        return 'family.todo.status.waiting';
      case 'selesai':
        return 'family.todo.status.done';
      default:
        return 'family.todo.status.pending';
    }
  }

  String _todoStatusLabel(String? status) => _todoStatusKey(status).tr();

  Color _todoStatusColor(String? status) {
    switch (status) {
      case 'selesai':
        return const Color(0xFF4CAF50);
      case 'menunggu_verifikasi':
        return gold;
      default:
        return teal;
    }
  }

  Future<void> _openTodoScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TodoScreen(roomId: widget.roomId)),
    );
    _loadFamilyTodos();
  }

  Future<void> _loadPremiumStatus() async {
    try {
      final result = await Supabase.instance.client
          .from('family_room')
          .select('is_premium, premium_expires_at, plan_code, max_members, features')
          .eq('id_room', widget.roomId)
          .maybeSingle();

      final row = result == null
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(result as Map);
      final premium = OnePlaceSession.premiumAktifFromRow(row);

      // Pakai paket room sebagai cadangan sumber fitur premium.
      await RoomFeatureService.setFallback(
        widget.roomId,
        premium
            ? RoomFeatureCatalog.featureKeysForPlan(
                row['plan_code']?.toString(),
              )
            : const <String>[],
      );

      final openFeatureKeys = await RoomFeatureService.refresh(
        widget.roomId,
      ).timeout(
        const Duration(seconds: 8),
        onTimeout: () => RoomFeatureService.cached(widget.roomId),
      );

      if (!mounted) return;

      final expiresAt = OnePlaceSession.premiumExpiresAtFromRow(row);

      String? planName;
      if (premium) {
        final code = row['plan_code']?.toString().trim();
        if (code != null && code.isNotEmpty) {
          planName = await ambilNamaPaketPremium(code);
          if (!mounted) return;
        }
      }

      setState(() {
        _isPremium = premium;
        _openFeatureKeys = openFeatureKeys;
        _premiumExpiresAt = premium ? expiresAt : null;
        _planName = premium ? planName : null;
        _isLoadingPremium = false;
        // Setelah pembayaran/upgrade, fitur paket ditambahkan ke room oleh
        // server. Muat ulang daftar fitur supaya Meal Planner & Galeri (Family)
        // langsung tampil tanpa perlu keluar-masuk room.
        final features = row['features'];
        if (features is List) {
          _enabledFeatureIds = RoomFeatureCatalog.normalizeIds(
            features.map((item) => item.toString()),
          );
        }
      });
    } catch (e) {
      debugPrint('Gagal load status premium: $e');
      if (mounted) setState(() => _isLoadingPremium = false);
    }
  }

  Future<void> _goToPremiumScreen() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PremiumScreen(
          roomId: widget.roomId,
          roomName: _roomName,
          isParent: _isParent,
        ),
      ),
    );

    if (!mounted) return;
    await _loadPremiumStatus();
  }

  Future<void> _showLockedFeature(
    BuildContext context,
    String featureId,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FeatureLockedScreen(
          featureLabel: RoomFeatureCatalog.labelOf(featureId),
          roomId: widget.roomId,
          roomName: _roomName,
          isParent: _isParent,
          onUnlocked: () => _loadPremiumStatus(),
        ),
      ),
    );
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

      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser!.id;
      final fileName =
          'gallery/${widget.roomId}/$userId/${featureId}_icon_${DateTime.now().millisecondsSinceEpoch}.jpg';

      await supabase.storage.from('room-photos').uploadBinary(fileName, bytes);

      final newUrl = supabase.storage
          .from('room-photos')
          .getPublicUrl(fileName);

      await supabase
          .from('family_room')
          .update({columnName: newUrl})
          .eq('id_room', widget.roomId);

      if (!mounted) return;

      setState(() {
        _featureIconUrls = {..._featureIconUrls, featureId: newUrl};
      });
    } catch (e) {
      debugPrint('Gagal ganti icon feature: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'family.feature.icon_update_failed'.tr(),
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
            'family.feature.added'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    } catch (e) {
      debugPrint('Gagal menambah fitur: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'family.feature.add_failed'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isAddingFeature = false);
    }
  }

  void _tampilkanPesan(String pesan, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan, style: GoogleFonts.kanit(fontSize: 11)),
        backgroundColor: error ? Colors.red.shade700 : null,
      ),
    );
  }

  Future<void> _konfirmasiKeluarRoom() async {
    if (_isLeavingRoom) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'family.leave.title'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'family.leave.confirm'.tr(),
          style: GoogleFonts.kanit(fontSize: 12, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'cancel'.tr(),
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'family.leave.confirm_button'.tr(),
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

    if (confirm != true || !mounted) return;
    await _prosesKeluarRoom();
  }

  Future<void> _prosesKeluarRoom() async {
    setState(() => _isLeavingRoom = true);

    try {
      final status = await FamilyRoomService.keluarDariRuang(
        roomId: widget.roomId,
      );

      if (!mounted) return;

      await _loadMemberCount();
      if (!mounted) return;

      if (status == LeaveRoomStatus.notMember) {
        _kembaliKeBeranda('family.leave.not_member'.tr(), error: true);
        return;
      }

      _kembaliKeBeranda('family.leave.success'.tr());
    } on LeaveRoomException catch (e) {
      if (!mounted) return;
      if (e.message == FamilyRoomService.ownerTransferMessage) {
        await _tampilkanDialogAlihkanPemilik();
        return;
      }
      debugPrint('Error proses keluar room: ${e.message}');
      _tampilkanPesan('family.leave.failed'.tr(), error: true);
    } catch (e) {
      debugPrint('Error proses keluar room: $e');
      _tampilkanPesan('family.leave.retry'.tr(), error: true);
    } finally {
      if (mounted) setState(() => _isLeavingRoom = false);
    }
  }

  void _kembaliKeBeranda(String pesan, {bool error = false}) {
    RoomRefreshNotifier.bump();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const MainNavigationScreen()),
      (route) => false,
    );
    messenger.showSnackBar(
      SnackBar(
        content: Text(pesan, style: GoogleFonts.kanit(fontSize: 11)),
        backgroundColor: error ? Colors.orange.shade700 : null,
      ),
    );
  }

  Future<void> _tampilkanDialogAlihkanPemilik() async {
    setState(() => _isLeavingRoom = true);

    late final List<Map<String, dynamic>> candidates;
    try {
      candidates = await FamilyRoomService.calonPemilikBaru(widget.roomId);
    } catch (e) {
      debugPrint('Gagal memuat calon pemilik room: $e');
      if (mounted) {
        setState(() => _isLeavingRoom = false);
        _tampilkanPesan(
          'family.owner.candidates_load_failed'.tr(),
          error: true,
        );
      }
      return;
    }

    if (!mounted) return;
    if (candidates.isEmpty) {
      setState(() => _isLeavingRoom = false);
      _tampilkanPesan('family.owner.no_other_parent'.tr(), error: true);
      return;
    }

    final newOwnerId = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'family.owner.transfer_title'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'family.owner.transfer_body'.tr(),
                style: GoogleFonts.kanit(fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 8),
              ...candidates.map((candidate) {
                final id = candidate['id_user']?.toString() ?? '';
                final name =
                    candidate['nama']?.toString() ?? 'profile.role_parent'.tr();
                final photo = candidate['photo_url'] as String?;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundImage: photo != null && photo.isNotEmpty
                        ? NetworkImage(photo)
                        : null,
                    child: photo == null || photo.isEmpty
                        ? const Icon(Icons.person_outline_rounded, size: 18)
                        : null,
                  ),
                  title: Text(name, style: GoogleFonts.kanit(fontSize: 12)),
                  onTap: () => Navigator.pop(dialogContext, id),
                );
              }),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              'cancel'.tr(),
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
            ),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (newOwnerId == null) {
      setState(() => _isLeavingRoom = false);
      return;
    }

    setState(() => _isLeavingRoom = true);
    try {
      await FamilyRoomService.alihkanKepemilikan(
        roomId: widget.roomId,
        newOwnerId: newOwnerId,
      );
      if (!mounted) return;
      setState(() => _isRoomOwner = false);
      await _prosesKeluarRoom();
    } on LeaveRoomException catch (e) {
      if (!mounted) return;
      debugPrint('Error alihkan lalu keluar room: ${e.message}');
      _tampilkanPesan('family.leave.failed'.tr(), error: true);
    } catch (e) {
      debugPrint('Error alihkan lalu keluar room: $e');
      _tampilkanPesan('family.leave.retry'.tr(), error: true);
    } finally {
      if (mounted) setState(() => _isLeavingRoom = false);
    }
  }

  Future<void> _removeFeature(String featureId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'family.feature.remove_title'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'family.feature.remove_confirm'.tr(),
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'cancel'.tr(),
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'delete'.tr(),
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
      final updated = _enabledFeatureIds
          .where((id) => id != featureId)
          .toList();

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
            'family.feature.removed'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    } catch (e) {
      debugPrint('Gagal menghapus fitur: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'family.feature.remove_failed'.tr(),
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

      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser!.id;
      final fileName =
          'gallery/${widget.roomId}/$userId/room_${DateTime.now().millisecondsSinceEpoch}.jpg';

      await supabase.storage.from('room-photos').uploadBinary(fileName, bytes);

      final newUrl = supabase.storage
          .from('room-photos')
          .getPublicUrl(fileName);

      await supabase
          .from('family_room')
          .update({'photo_url': newUrl})
          .eq('id_room', widget.roomId);

      if (!mounted) return;

      setState(() {
        _photoUrl = newUrl;
      });
    } catch (e) {
      debugPrint('Gagal ganti foto room: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'family.photo.update_failed'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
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
    final controller = TextEditingController(text: _roomName);

    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'family.room.edit_name_title'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: GoogleFonts.kanit(fontSize: 12),
          decoration: InputDecoration(
            hintText: 'room.name_label'.tr(),
            hintStyle: GoogleFonts.kanit(fontSize: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'cancel'.tr(),
              style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context, controller.text.trim());
            },
            child: Text(
              'save'.tr(),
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

    if (newName == null || newName.isEmpty || newName == _roomName) {
      return;
    }

    try {
      await Supabase.instance.client
          .from('family_room')
          .update({'nama_room': newName})
          .eq('id_room', widget.roomId);

      if (!mounted) return;

      setState(() {
        _roomName = newName;
      });
    } catch (e) {
      debugPrint('Gagal update nama room: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'family.room.name_update_failed'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    }
  }

  void _copyRoomCode() {
    if (widget.roomCode == null) return;

    Clipboard.setData(ClipboardData(text: widget.roomCode!));

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'family.room.code_copied'.tr(),
          style: GoogleFonts.kanit(fontSize: 11),
        ),
      ),
    );
  }

  List<RoomFeature> _allFeatures(BuildContext context) {
    final taps = <String, VoidCallback>{
      RoomFeatureCatalog.groupChatId: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GroupChatScreen(
              roomId: widget.roomId,
              roomName: _roomName,
              roomPhotoUrl: _photoUrl,
              memberNames: _memberNames,
              memberPhotos: _memberPhotos,
            ),
          ),
        );
      },
      RoomFeatureCatalog.choresId: _openTodoScreen,
      RoomFeatureCatalog.recipesId: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => RecipesScreen(
              roomId: widget.roomId.toString(),
              roomName: _roomName,
            ),
          ),
        );
      },
      RoomFeatureCatalog.mealPlannerId: () async {
        final open = await RoomFeatureService.isOpen(
          widget.roomId,
          RoomFeatureCatalog.mealPlannerId,
        );
        if (!context.mounted) return;
        if (!open) {
          await _showLockedFeature(context, RoomFeatureCatalog.mealPlannerId);
          return;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => MealPlannerScreen(
              roomId: widget.roomId.toString(),
              roomName: _roomName,
            ),
          ),
        );
        if (mounted) await _loadPremiumStatus();
      },
      RoomFeatureCatalog.locationId: () async {
        final premium = await RoomFeatureService.isOpen(
          widget.roomId,
          RoomFeatureCatalog.locationId,
        );
        if (!premium && context.mounted) {
          await showPremiumRequiredDialog(
            context,
            roomId: widget.roomId,
            roomName: _roomName,
            isParent: _isParent,
            message: 'home.location_premium_required'.tr(),
          );
          if (context.mounted) _loadPremiumStatus();
          return;
        }
        if (!context.mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LocationScreen(roomId: widget.roomId),
          ),
        );
        if (mounted) await _loadPremiumStatus();
      },
      RoomFeatureCatalog.emergencyId: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => EmergencyScreen(roomId: widget.roomId),
          ),
        );
      },
      RoomFeatureCatalog.activityReportId: () async {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                ActivityReportScreen(roomId: widget.roomId, roomName: _roomName),
          ),
        );
        if (mounted) await _loadPremiumStatus();
      },
      RoomFeatureCatalog.calendarId: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CalenderScreen(roomId: widget.roomId),
          ),
        );
      },
      RoomFeatureCatalog.galleryId: () async {
        final open = await RoomFeatureService.isOpen(
          widget.roomId,
          RoomFeatureCatalog.galleryId,
        );
        if (!context.mounted) return;
        if (!open) {
          await _showLockedFeature(context, RoomFeatureCatalog.galleryId);
          return;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                GalleryScreen(roomId: widget.roomId, roomName: _roomName),
          ),
        );
        if (mounted) await _loadPremiumStatus();
      },
      RoomFeatureCatalog.characterId: () async {
        final open = await RoomFeatureService.isOpen(
          widget.roomId,
          RoomFeatureCatalog.characterId,
        );
        if (!context.mounted) return;
        if (!open) {
          await showPremiumRequiredDialog(
            context,
            roomId: widget.roomId,
            roomName: _roomName,
            isParent: _isParent,
          );
          if (context.mounted) await _loadPremiumStatus();
          return;
        }
        if (!context.mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CharacterCustomizationScreen(roomId: widget.roomId),
          ),
        );
      },
    };

    return RoomFeatureCatalog.all
        .map(
          (definition) => RoomFeature(
            id: definition.id,
            label: definition.label,
            icon: definition.icon,
            iconColor: definition.iconColor,
            onTap: taps[definition.id] ?? () {},
          ),
        )
        .toList();
  }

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
        color: feature.iconColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(feature.icon, size: 18, color: feature.iconColor),
    );
  }

  // ============================================================
  // Banner upgrade Premium.
  // Cuma muncul buat admin ruang, selama room belum premium.
  // ============================================================
  Widget _buildPremiumBanner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: _isRoomOwner ? _goToPremiumScreen : null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [gold, brown],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: gold.withValues(alpha: 0.25),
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
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.workspace_premium_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'premium.upgrade'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'family.premium.banner_subtitle'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 9.5,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFamilyTodoSection() {
    final todos = _familyTodos.take(5).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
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
              Icon(Icons.checklist_rounded, size: 15, color: brown),
              SizedBox(width: 6),
              Text(
                'chores'.tr(),
                style: GoogleFonts.kanit(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: Colors.black45,
                  letterSpacing: 1,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _openTodoScreen,
                child: Text(
                  'see_all'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: brown,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 10),
          if (_isLoadingTodos)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: brown,
                  ),
                ),
              ),
            )
          else if (todos.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: offWhite,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.checklist_rounded,
                    size: 20,
                    color: Colors.black26,
                  ),
                  SizedBox(height: 5),
                  Text(
                    _isParent
                        ? 'family.todo.empty_parent'.tr()
                        : 'family.todo.empty_child'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 10,
                      color: Colors.black45,
                    ),
                  ),
                ],
              ),
            )
          else
            ...todos.map(
              (todo) => GestureDetector(
                onTap: _openTodoScreen,
                child: Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: offWhite,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade100),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            (todo['status'] as String?) == 'selesai'
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 15,
                            color: _todoStatusColor(todo['status'] as String?),
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              todo['judul'] as String? ?? 'home.untitled'.tr(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.kanit(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                          SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _todoStatusColor(
                                todo['status'] as String?,
                              ).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _todoStatusLabel(todo['status'] as String?),
                              style: GoogleFonts.kanit(
                                fontSize: 8,
                                fontWeight: FontWeight.w600,
                                color: _todoStatusColor(
                                  todo['status'] as String?,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if ((todo['deskripsi_tugas'] as String?)?.isNotEmpty ==
                          true) ...[
                        SizedBox(height: 5),
                        Text(
                          todo['deskripsi_tugas'] as String,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.kanit(
                            fontSize: 9.5,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                      SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.person_outline_rounded,
                            size: 10,
                            color: Colors.black38,
                          ),
                          SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              'family.todo.created_by'.tr(
                                namedArgs: {'name': _creatorName(todo)},
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.kanit(
                                fontSize: 8.5,
                                color: Colors.black45,
                              ),
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 10,
                            color: Colors.black38,
                          ),
                          SizedBox(width: 3),
                          Text(
                            _formattedDate(todo['created_at']),
                            style: GoogleFonts.kanit(
                              fontSize: 8.5,
                              color: Colors.black45,
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 3),
                      Text(
                        'family.todo.assigned_to'.tr(
                          namedArgs: {'name': _assignedName(todo)},
                        ),
                        style: GoogleFonts.kanit(
                          fontSize: 8.5,
                          color: Colors.black38,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allFeatures = _allFeatures(context);

    final features = allFeatures
        .where(
          (f) =>
              (RoomFeatureCatalog.isAlwaysOn(f.id) ||
                  _enabledFeatureIds.contains(f.id)) &&
              RoomFeatureCatalog.canView(f.id, isParent: _isParent) &&
              RoomFeatureCatalog.isFeatureOpenById(f.id, _openFeatureKeys),
        )
        .toList();

    final availableToAdd = allFeatures
        .where(
          (f) =>
              !RoomFeatureCatalog.isAlwaysOn(f.id) &&
              !_enabledFeatureIds.contains(f.id) &&
              RoomFeatureCatalog.canView(f.id, isParent: _isParent) &&
              RoomFeatureCatalog.isFeatureOpenById(f.id, _openFeatureKeys),
        )
        .toList();

    final showAddSection = _isParent && availableToAdd.isNotEmpty;
    final showPremiumBanner = _isRoomOwner && !_isLoadingPremium && !_isPremium;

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
                  decoration: BoxDecoration(
                    color: cream,
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(24),
                      bottomRight: Radius.circular(24),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.chevron_left_rounded,
                              size: 20,
                              color: brown,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (_isPremium)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              color: gold.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.workspace_premium_rounded,
                                  size: 13,
                                  color: gold,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'family.premium.badge'.tr(),
                                  style: GoogleFonts.kanit(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: gold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Icon(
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
                                  decoration: BoxDecoration(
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
                      onTap: _isUploadingPhoto ? null : _pickAndUploadPhoto,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 64,
                            height: 64,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.08),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: _photoUrl != null
                                  ? Image.network(_photoUrl!, fit: BoxFit.cover)
                                  : Container(
                                      color: AppColors.header,
                                      child: Icon(
                                        Icons.house_rounded,
                                        size: 28,
                                        color: brown,
                                      ),
                                    ),
                            ),
                          ),
                          if (_isUploadingPhoto)
                            Positioned.fill(
                              child: Center(
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: brown,
                                ),
                              ),
                            ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: brown,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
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
            SizedBox(height: 45),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GestureDetector(
                onTap: _editRoomName,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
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
                          Expanded(
                            child: Text(
                              _roomName,
                              style: GoogleFonts.kanit(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.black87,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.edit_rounded,
                            size: 14,
                            color: Colors.black38,
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: cream,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.people_outline_rounded,
                                  size: 14,
                                  color: brown,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'group_members_count'.tr(
                                    namedArgs: {
                                      'count': _memberCount.toString(),
                                    },
                                  ),
                                  style: GoogleFonts.kanit(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: brown,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(width: 8),
                          if (widget.roomCode != null)
                            GestureDetector(
                              onTap: _copyRoomCode,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: offWhite,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: Colors.grey.shade200,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.vpn_key_rounded,
                                      size: 14,
                                      color: Colors.black54,
                                    ),
                                    SizedBox(width: 4),
                                    Text(
                                      widget.roomCode!,
                                      style: GoogleFonts.kanit(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    SizedBox(width: 3),
                                    Icon(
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
                      if (_isPremium) ...[
                        SizedBox(height: 8),
                        if (_planName != null) ...[
                          Text(
                            'family.premium.plan_badge'.tr(
                              namedArgs: {'plan': _planName!},
                            ),
                            style: GoogleFonts.kanit(
                              fontSize: 9.5,
                              color: Colors.black45,
                            ),
                          ),
                          const SizedBox(height: 2),
                        ],
                        if (_premiumExpiresAt != null)
                          Text(
                            'family.premium.active_until'.tr(
                              namedArgs: {
                                'date': DateFormat(
                                  'd MMMM yyyy',
                                  context.locale.languageCode,
                                ).format(_premiumExpiresAt!.toLocal()),
                              },
                            ),
                            style: GoogleFonts.kanit(
                              fontSize: 9.5,
                              color: Colors.black45,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (showPremiumBanner) ...[
              SizedBox(height: 12),
              _buildPremiumBanner(),
            ],
            if (showAddSection) ...[
              SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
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
                          Icon(
                            Icons.add_circle_outline_rounded,
                            size: 15,
                            color: brown,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'family.feature.add_title'.tr(),
                            style: GoogleFonts.kanit(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.black87,
                            ),
                          ),
                          if (_isAddingFeature) ...[
                            SizedBox(width: 8),
                            SizedBox(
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
                      SizedBox(height: 3),
                      Text(
                        'room.features_hint'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 9,
                          color: Colors.black45,
                        ),
                      ),
                      SizedBox(height: 10),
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
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.grey.shade300),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    feature.icon,
                                    size: 13,
                                    color: feature.iconColor,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    feature.label,
                                    style: GoogleFonts.kanit(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  SizedBox(width: 4),
                                  Icon(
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
            SizedBox(height: 16),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 3, bottom: 8),
                      child: Text(
                        'family.room.features_title'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Colors.black45,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        children: features.asMap().entries.map((entry) {
                          final index = entry.key;
                          final feature = entry.value;
                          final isLast = index == features.length - 1;
                          final canEditIcon = _iconColumns.containsKey(
                            feature.id,
                          );
                          final isUploadingThis =
                              _uploadingFeatureId == feature.id;

                          return InkWell(
                            onTap: feature.onTap,
                            borderRadius: BorderRadius.only(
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
                              padding: const EdgeInsets.symmetric(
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
                                                        feature.id,
                                                      ),
                                            child: Container(
                                              padding: const EdgeInsets.all(3),
                                              decoration: BoxDecoration(
                                                color: brown,
                                                shape: BoxShape.circle,
                                              ),
                                              child: isUploadingThis
                                                  ? SizedBox(
                                                      width: 8,
                                                      height: 8,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 1.5,
                                                            color: Colors.white,
                                                          ),
                                                    )
                                                  : Icon(
                                                      Icons.edit_rounded,
                                                      size: 9,
                                                      color: Colors.white,
                                                    ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  SizedBox(width: 10),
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
                                      !RoomFeatureCatalog.isAlwaysOn(
                                        feature.id,
                                      ))
                                    GestureDetector(
                                      onTap: () => _removeFeature(feature.id),
                                      child: Padding(
                                        padding: EdgeInsets.all(4),
                                        child: Icon(
                                          Icons.remove_circle_outline_rounded,
                                          color: Colors.redAccent,
                                          size: 18,
                                        ),
                                      ),
                                    )
                                  else
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: Colors.black38,
                                      size: 18,
                                    ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    SizedBox(height: 14),
                    _buildFamilyTodoSection(),
                    SizedBox(height: 14),
                    InkWell(
                      onTap: _isLeavingRoom ? null : _konfirmasiKeluarRoom,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.red.shade100),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.red.shade100,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.logout_rounded,
                                size: 18,
                                color: Colors.red.shade700,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'family.leave.title'.tr(),
                                    style: GoogleFonts.kanit(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.red.shade700,
                                    ),
                                  ),
                                  if (_isRoomOwner) const SizedBox(height: 2),
                                  if (_isRoomOwner)
                                    Text(
                                      'family.leave.owner_hint'.tr(),
                                      style: GoogleFonts.kanit(
                                        fontSize: 10,
                                        color: Colors.red.shade700,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (_isLeavingRoom)
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.red.shade700,
                                ),
                              )
                            else
                              Icon(
                                Icons.chevron_right_rounded,
                                color: Colors.red.shade300,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(height: 14),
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
