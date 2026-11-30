import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/oneplace_session.dart';
import '../services/room_feature_catalog.dart';
import '../services/room_feature_service.dart';
import '../theme/app_theme.dart';
import '../widgets/feature_locked_screen.dart';

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({
    super.key,
    required this.roomId,
    this.roomName = 'Family Room',
  });

  final dynamic roomId;
  final String roomName;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  static const String _bucket = 'room-gallery';
  static const int _maxFileBytes = 5 * 1024 * 1024;
  static const int _maxSide = 1600;
  static const int _quality = 80;

  final ImagePicker _picker = ImagePicker();
  final Map<String, String> _urlCache = {};
  final Map<String, Future<String>> _urlFutures = {};

  List<Map<String, dynamic>> _photos = [];
  Map<String, String> _memberNames = {};
  bool _loading = true;
  bool _uploading = false;
  bool _isParent = false;
  bool _locked = false;
  String? _error;
  String? _accessMessage;

  String? get _myUserId => Supabase.instance.client.auth.currentUser?.id;
  String get _featureLabel =>
      RoomFeatureCatalog.labelOf(RoomFeatureCatalog.galleryId);

  Color get brown => AppColors.brown;
  Color get teal => AppColors.teal;
  Color get cream => AppColors.cream;

  @override
  void initState() {
    super.initState();
    _loadRole();
    _loadPhotos();
  }

  Future<void> _loadRole() async {
    final parent = await OnePlaceSession.isParent(widget.roomId);
    if (!mounted) return;
    setState(() => _isParent = parent);
  }

  Future<void> _loadPhotos() async {
    if (widget.roomId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _accessMessage = null;
    });

    try {
      final isParent = await OnePlaceSession.isParent(widget.roomId);
      await RoomFeatureService.refresh(widget.roomId);
      if (!mounted) return;
      setState(() => _isParent = isParent);

      if (!RoomFeatureService.isOpenCached(
        widget.roomId,
        RoomFeatureCatalog.galleryId,
      )) {
        setState(() {
          _locked = true;
          _loading = false;
        });
        return;
      }

      final client = Supabase.instance.client;
      final rows = await client
          .from('room_gallery')
          .select(
            'id, id_room, id_uploader, storage_path, keterangan, created_at',
          )
          .eq('id_room', widget.roomId)
          .order('created_at', ascending: false);
      final names = await OnePlaceSession.memberNames(widget.roomId);
      if (!mounted) return;
      setState(() {
        _photos = List<Map<String, dynamic>>.from(rows);
        _memberNames = names;
        _locked = false;
        _loading = false;
      });
    } catch (e) {
      debugPrint('Gagal memuat galeri: $e');
      if (!mounted) return;
      if (RoomFeatureService.isAccessDenied(e)) {
        setState(() {
          _locked = true;
          _accessMessage = RoomFeatureService.accessDeniedMessage(
            _featureLabel,
          );
          _loading = false;
        });
        return;
      }
      setState(() {
        _error = 'gallery_load_failed'.tr(args: ['error.generic'.tr()]);
        _loading = false;
      });
    }
  }

  Future<String> _resolvedUrl(String path) async {
    final cached = _urlCache[path];
    if (cached != null) return cached;

    final future = _urlFutures.putIfAbsent(
      path,
      () => OnePlaceSession.signedUrl(_bucket, path),
    );
    try {
      final url = await future;
      _urlCache[path] = url;
      return url;
    } catch (e) {
      _urlFutures.remove(path);
      rethrow;
    }
  }

  bool _canDelete(Map<String, dynamic> photo) {
    final isMine = photo['id_uploader']?.toString() == _myUserId;
    return isMine || _isParent;
  }

  Future<void> _showSourceSheet() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: cream,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Text(
                'gallery_choose_source'.tr(),
                style: GoogleFonts.kanit(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                ),
              ),
            ),
            ListTile(
              leading: Icon(Icons.photo_camera_rounded, color: teal),
              title: Text(
                'gallery_camera'.tr(),
                style: GoogleFonts.kanit(fontSize: 12),
              ),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_rounded, color: brown),
              title: Text(
                'gallery_from_phone'.tr(),
                style: GoogleFonts.kanit(fontSize: 12),
              ),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source != null) await _pickAndUpload(source);
  }

  Future<String?> _askCaption() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'gallery_add_photo'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 120,
          style: GoogleFonts.kanit(fontSize: 12),
          decoration: InputDecoration(
            labelText: 'gallery_caption'.tr(),
            labelStyle: GoogleFonts.kanit(fontSize: 11),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('cancel'.tr(), style: GoogleFonts.kanit(fontSize: 12)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: brown),
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(
              'gallery_add'.tr(),
              style: GoogleFonts.kanit(fontSize: 12, color: Colors.white),
            ),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    setState(() => _uploading = true);

    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: _quality,
      );
      if (picked == null) return;

      final originalBytes = await picked.readAsBytes();
      if (originalBytes.length > _maxFileBytes) {
        _showMessage('gallery_file_too_large'.tr());
        return;
      }

      final compressed = await FlutterImageCompress.compressWithFile(
        picked.path,
        minWidth: _maxSide,
        minHeight: _maxSide,
        quality: _quality,
        format: CompressFormat.jpeg,
        autoCorrectionAngle: true,
      );
      final bytes = compressed ?? originalBytes;
      if (bytes.length > _maxFileBytes) {
        _showMessage('gallery_file_too_large'.tr());
        return;
      }

      final caption = await _askCaption();
      if (caption == null) return;

      await _upload(bytes, caption);
    } on PlatformException catch (e) {
      if (e.code == 'camera_access_denied') {
        _showMessage('gallery_camera_permission_denied'.tr());
      } else if (e.code == 'photo_access_denied') {
        _showMessage('gallery_storage_permission_denied'.tr());
      } else {
        debugPrint('Gagal mengunggah foto: $e');
        _showMessage('gallery_upload_failed'.tr(args: ['error.generic'.tr()]));
      }
    } catch (e) {
      debugPrint('Gagal mengunggah foto: $e');
      _showMessage(
        RoomFeatureService.isAccessDenied(e)
            ? RoomFeatureService.accessDeniedMessage(_featureLabel)
            : 'gallery_upload_failed'.tr(args: ['error.generic'.tr()]),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _upload(Uint8List bytes, String caption) async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final client = Supabase.instance.client;
    final fileName = 'gallery_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final path = '${widget.roomId}/${user.id}/$fileName';

    await client.storage
        .from(_bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );

    try {
      await client.from('room_gallery').insert({
        'id_room': widget.roomId,
        'id_uploader': user.id,
        'storage_path': path,
        'keterangan': caption.isEmpty ? null : caption,
      });
    } catch (e) {
      try {
        await client.storage.from(_bucket).remove([path]);
      } catch (_) {}
      rethrow;
    }

    await _loadPhotos();
    _showMessage('gallery_uploaded'.tr());
  }

  Future<void> _deletePhoto(Map<String, dynamic> photo) async {
    if (!_canDelete(photo)) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'gallery_delete'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'gallery_confirm_delete'.tr(),
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr(), style: GoogleFonts.kanit(fontSize: 11)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'gallery_delete'.tr(),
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
      final path = photo['storage_path']?.toString() ?? '';
      await Supabase.instance.client
          .from('room_gallery')
          .delete()
          .eq('id', photo['id']);

      if (path.isNotEmpty) {
        try {
          await Supabase.instance.client.storage.from(_bucket).remove([path]);
        } catch (_) {}
        _urlCache.remove(path);
        _urlFutures.remove(path);
      }

      await _loadPhotos();
      _showMessage('gallery_deleted'.tr());
    } catch (e) {
      debugPrint('Gagal menghapus foto galeri: $e');
      _showMessage(
        RoomFeatureService.isAccessDenied(e)
            ? RoomFeatureService.accessDeniedMessage(_featureLabel)
            : 'gallery_delete_failed'.tr(args: ['error.generic'.tr()]),
      );
    }
  }

  Future<void> _openPhoto(Map<String, dynamic> photo) async {
    final path = photo['storage_path']?.toString();
    if (path == null || path.isEmpty) return;

    try {
      final url = await _resolvedUrl(path);
      if (!mounted) return;

      final uploaderId = photo['id_uploader']?.toString() ?? '';
      final uploader =
          _memberNames[uploaderId] ?? 'gallery_unknown_uploader'.tr();
      final caption = photo['keterangan']?.toString() ?? '';

      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => _GalleryPhotoViewer(
            imageUrl: url,
            caption: caption,
            uploader: uploader,
            canDelete: _canDelete(photo),
            onDelete: () {
              Navigator.pop(context);
              _deletePhoto(photo);
            },
          ),
        ),
      );
    } catch (e) {
      debugPrint('Gagal memuat foto galeri: $e');
      _showMessage(
        RoomFeatureService.isAccessDenied(e)
            ? RoomFeatureService.accessDeniedMessage(_featureLabel)
            : 'gallery_load_failed'.tr(args: ['error.generic'.tr()]),
      );
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, style: GoogleFonts.kanit(fontSize: 11))),
    );
  }

  Widget _placeholder() {
    return Container(
      color: Colors.grey.shade200,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: Colors.grey.shade500),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_locked) {
      return FeatureLockedScreen(
        featureLabel: _featureLabel,
        roomId: widget.roomId,
        roomName: widget.roomName,
        isParent: _isParent,
        message: _accessMessage,
        onUnlocked: () => _loadPhotos(),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.offWhite,
      appBar: AppBar(
        backgroundColor: cream,
        elevation: 0,
        title: Text(
          'gallery'.tr(),
          style: GoogleFonts.kanit(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
        ),
        iconTheme: IconThemeData(color: brown),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: teal,
        onPressed: _uploading ? null : _showSourceSheet,
        child: _uploading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.add_a_photo_rounded, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.kanit(fontSize: 12, color: Colors.red),
                ),
              ),
            )
          : RefreshIndicator(
              onRefresh: _loadPhotos,
              child: _photos.isEmpty
                  ? ListView(
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height / 4,
                        ),
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Text(
                              'gallery_empty'.tr(),
                              textAlign: TextAlign.center,
                              style: GoogleFonts.kanit(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ),
                        ),
                      ],
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.all(4),
                      itemCount: _photos.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 4,
                            mainAxisSpacing: 4,
                          ),
                      itemBuilder: (context, index) {
                        final photo = _photos[index];
                        final path = photo['storage_path']?.toString() ?? '';
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: GestureDetector(
                            onTap: () => _openPhoto(photo),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                FutureBuilder<String>(
                                  future: _resolvedUrl(path),
                                  builder: (context, snapshot) {
                                    if (snapshot.connectionState !=
                                            ConnectionState.done ||
                                        !snapshot.hasData) {
                                      return _placeholder();
                                    }
                                    return Image.network(
                                      snapshot.data!,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) => _placeholder(),
                                    );
                                  },
                                ),
                                if (_canDelete(photo))
                                  Positioned(
                                    right: 2,
                                    top: 2,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.black45,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: IconButton(
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          color: Colors.white,
                                          size: 16,
                                        ),
                                        onPressed: () => _deletePhoto(photo),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}

class _GalleryPhotoViewer extends StatelessWidget {
  const _GalleryPhotoViewer({
    required this.imageUrl,
    required this.caption,
    required this.uploader,
    required this.canDelete,
    required this.onDelete,
  });

  final String imageUrl;
  final String caption;
  final String uploader;
  final bool canDelete;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'gallery'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, color: Colors.white),
        ),
        actions: [
          if (canDelete)
            IconButton(
              icon: const Icon(Icons.delete_outline, color: Colors.white),
              onPressed: onDelete,
            ),
        ],
      ),
      body: Stack(
        children: [
          Center(
            child: InteractiveViewer(
              child: Image.network(
                imageUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Center(
                  child: Icon(Icons.broken_image, color: Colors.white70),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    caption.isEmpty ? 'gallery_no_caption'.tr() : caption,
                    style: GoogleFonts.kanit(
                      fontSize: 13,
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'gallery_uploaded_by'.tr(namedArgs: {'name': uploader}),
                    style: GoogleFonts.kanit(
                      fontSize: 11,
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
