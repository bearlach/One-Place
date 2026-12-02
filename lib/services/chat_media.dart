import 'dart:async';
import 'dart:convert';

import '../theme/app_theme.dart';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import '../screens/premium_screen.dart';
import 'oneplace_session.dart';
import 'room_feature_catalog.dart';
import 'room_feature_service.dart';

class ChatMediaInfo {
  final String kind;
  final String path;
  final int? durationMs;
  final String? name;

  const ChatMediaInfo({
    required this.kind,
    required this.path,
    this.durationMs,
    this.name,
  });

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'path': path,
    if (durationMs != null) 'durationMs': durationMs,
    if (name != null) 'name': name,
  };

  factory ChatMediaInfo.fromJson(Map<String, dynamic> json) {
    return ChatMediaInfo(
      kind: json['kind'] as String,
      path: json['path'] as String,
      durationMs: json['durationMs'] as int?,
      name: json['name'] as String?,
    );
  }
}

class ChatMediaCodec {
  static const String prefix = 'op_media_v1:';

  static String encode(ChatMediaInfo info) =>
      prefix + jsonEncode(info.toJson());

  static ChatMediaInfo? decode(String? text) {
    if (text == null || !text.startsWith(prefix)) return null;
    try {
      final decoded = jsonDecode(text.substring(prefix.length));
      if (decoded is! Map<String, dynamic>) return null;
      final kind = decoded['kind'] as String?;
      final path = decoded['path'] as String?;
      if (kind != 'voice' && kind != 'photo' && kind != 'video') return null;
      if (path == null || path.isEmpty) return null;
      return ChatMediaInfo.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  static String notificationLabel(ChatMediaInfo info) {
    switch (info.kind) {
      case 'voice':
        return 'Voice note';
      case 'photo':
        return 'Photo';
      case 'video':
        return 'Video';
      default:
        return 'Media';
    }
  }
}

class ChatPremium {
  static Future<Map<String, dynamic>> roomInfo(dynamic roomId) async {
    String name = 'Family Room';
    bool aktif = false;
    String? planCode;
    try {
      final row = await Supabase.instance.client
          .from('family_room')
          .select('nama_room, is_premium, premium_expires_at, plan_code')
          .eq('id_room', roomId)
          .maybeSingle();
      if (row != null) {
        name = row['nama_room'] as String? ?? name;
        planCode = row['plan_code'] as String? ?? '';
        aktif = OnePlaceSession.premiumAktifFromRow(
          Map<String, dynamic>.from(row),
        );
      }
    } catch (_) {}

    // Refresh fitur dari RPC terlebih dulu, lalu pastikan fallback paket
    // (plan_code) selalu diterapkan agar fitur premium tetap terbuka meski
    // RPC lambat/gagal.
    await RoomFeatureService.refresh(roomId);

    // Pakai paket room sebagai cadangan sumber fitur premium.
    // Ini dipastikan berjalan setelah refresh, sehingga fitur seperti
    // chat_media, meal_planner, gallery akan tetap terbuka untuk user yang
    // sudah membayar, walau RPC oneplace_room_features gagal.
    await RoomFeatureService.setFallback(
      roomId,
      aktif
          ? RoomFeatureCatalog.featureKeysForPlan(
              planCode ?? "" ,
            )
          : const <String>[],
    );

    final premium = RoomFeatureService.isOpenCached(
      roomId,
      RoomFeatureCatalog.chatMediaFeatureKey,
    );
    return {'premium': premium, 'name': name};
  }

  static Future<bool> isRoomPremium(dynamic roomId) async {
    final info = await roomInfo(roomId);
    return info['premium'] as bool;
  }

  static bool isParent() {
    final role =
        Supabase.instance.client.auth.currentUser?.userMetadata?['role']
            as String?;
    return role == 'parents';
  }
}

class ChatMediaRecorder {
  final AudioRecorder _recorder = AudioRecorder();
  Timer? _timer;
  Duration elapsed = Duration.zero;
  String? path;

  Future<bool> start() async {
    final granted = await _recorder.hasPermission();
    if (!granted) return false;

    final directory = await getTemporaryDirectory();
    path =
        '${directory.path}/oneplace_vn_${DateTime.now().microsecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: path!,
    );

    elapsed = Duration.zero;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      elapsed = Duration(seconds: elapsed.inSeconds + 1);
    });
    return true;
  }

  Future<String?> stop() async {
    _timer?.cancel();
    _timer = null;
    final result = await _recorder.stop();
    final stoppedPath = result ?? path;
    path = null;
    return stoppedPath;
  }

  Future<void> cancel() async {
    _timer?.cancel();
    _timer = null;
    final stoppedPath = await stop();
    if (stoppedPath != null) {
      try {
        final file = File(stoppedPath);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    elapsed = Duration.zero;
  }

  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    await _recorder.dispose();
  }
}

class ChatMediaStorage {
  static const String bucket = 'chat-media';

  static String buildPath(
    dynamic roomId,
    String senderId,
    String kind,
    String extension,
  ) {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return 'chat/$roomId/$senderId/${stamp}_$kind.$extension';
  }

  static Future<String> upload(File file, String path, String mimeType) async {
    await Supabase.instance.client.storage
        .from(bucket)
        .upload(
          path,
          file,
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );
    return path;
  }

  static String extensionFor(String kind, String? name) {
    if (kind == 'voice') return 'm4a';
    final lower = name?.toLowerCase() ?? '';
    if (kind == 'photo') {
      if (lower.endsWith('.png')) return 'png';
      if (lower.endsWith('.webp')) return 'webp';
      return 'jpg';
    }
    if (lower.endsWith('.mov')) return 'mov';
    return 'mp4';
  }

  static String mimeFor(String kind, String? name) {
    final extension = extensionFor(kind, name);
    switch (extension) {
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'mov':
        return 'video/quicktime';
      case 'm4a':
        return 'audio/mp4';
      default:
        return kind == 'photo' ? 'image/jpeg' : 'video/mp4';
    }
  }

  static Future<String> signedUrl(String path) async {
    return Supabase.instance.client.storage
        .from(bucket)
        .createSignedUrl(path, 60 * 60);
  }

  static Future<void> remove(String path) async {
    await Supabase.instance.client.storage.from(bucket).remove([path]);
  }
}

String formatChatDuration(Duration duration) {
  final minutes = duration.inMinutes.toString().padLeft(2, '0');
  final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

Future<void> showPremiumLockedDialog(
  BuildContext context, {
  required dynamic roomId,
  required String roomName,
  bool? isParent,
}) async {
  final maxWidth = (MediaQuery.sizeOf(context).width - 40)
      .clamp(0.0, 300.0)
      .toDouble();

  final upgrade = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      constraints: BoxConstraints(minWidth: 0, maxWidth: maxWidth),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      backgroundColor: Colors.white,
      titlePadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      buttonPadding: EdgeInsets.zero,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.lock_rounded, color: AppColors.accent, size: 18),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              'chat.premium_feature'.tr(),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Kanit',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.brown,
              ),
            ),
          ),
        ],
      ),
      content: Text(
        'chat.premium_media_locked'.tr(),
        style: const TextStyle(fontFamily: 'Kanit', fontSize: 12, height: 1.3),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            minimumSize: const Size(56, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(
            'auth.later'.tr(),
            style: const TextStyle(fontFamily: 'Kanit', fontSize: 12),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brown,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            minimumSize: const Size(66, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(
            'chat.upgrade'.tr(),
            style: const TextStyle(fontFamily: 'Kanit', fontSize: 12),
          ),
        ),
      ],
    ),
  );

  if (upgrade != true || !context.mounted) return;
  final activated = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => PremiumScreen(
        roomId: roomId,
        roomName: roomName,
        isParent: isParent ?? ChatPremium.isParent(),
      ),
    ),
  );
  if (activated == true && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('chat.premium_activated'.tr())));
  }
}

Future<void> showChatMediaMenu({
  required BuildContext context,
  required bool isPremium,
  required Future<void> Function() onVoice,
  required Future<void> Function() onPhoto,
  required Future<void> Function() onVideo,
  required Future<void> Function() onLocked,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: false,
    builder: (sheetContext) {
      final bottomPadding = MediaQuery.of(sheetContext).viewPadding.bottom;
      Future<void> run(Future<void> Function() action) async {
        Navigator.pop(sheetContext);
        await action();
      }

      return Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        padding: EdgeInsets.fromLTRB(12, 8, 12, 10 + bottomPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 4,
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            _ChatMediaMenuItem(
              icon: Icons.mic_none_rounded,
              label: 'voice_note'.tr(),
              locked: !isPremium,
              onTap: () => run(isPremium ? onVoice : onLocked),
            ),
            _ChatMediaMenuItem(
              icon: Icons.image_outlined,
              label: 'chat.send_photo'.tr(),
              locked: !isPremium,
              onTap: () => run(isPremium ? onPhoto : onLocked),
            ),
            _ChatMediaMenuItem(
              icon: Icons.videocam_outlined,
              label: 'chat.send_video'.tr(),
              locked: !isPremium,
              onTap: () => run(isPremium ? onVideo : onLocked),
            ),
          ],
        ),
      );
    },
  );
}

class _ChatMediaMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool locked;
  final Future<void> Function() onTap;

  const _ChatMediaMenuItem({
    required this.icon,
    required this.label,
    required this.locked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: locked ? Colors.black38 : AppColors.brown,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Kanit',
                  fontSize: 13,
                  color: locked ? Colors.black45 : Colors.black87,
                ),
              ),
            ),
            if (locked)
              Icon(Icons.lock_rounded, size: 14, color: AppColors.accent),
          ],
        ),
      ),
    );
  }
}

class ChatMediaView extends StatefulWidget {
  final ChatMediaInfo info;
  final bool isMe;
  final String time;

  const ChatMediaView({
    super.key,
    required this.info,
    required this.isMe,
    required this.time,
  });

  @override
  State<ChatMediaView> createState() => _ChatMediaViewState();
}

class _ChatMediaViewState extends State<ChatMediaView> {
  late final Future<String> _urlFuture;
  AudioPlayer? _player;
  bool _playing = false;
  Duration _position = Duration.zero;
  VideoPlayerController? _videoController;
  bool _videoReady = false;

  @override
  void initState() {
    super.initState();
    _urlFuture = ChatMediaStorage.signedUrl(widget.info.path);
    if (widget.info.kind == 'voice') {
      _player = AudioPlayer();
      _player!.onPositionChanged.listen((position) {
        if (mounted) setState(() => _position = position);
      });
      _player!.onPlayerComplete.listen((_) {
        if (mounted) {
          setState(() {
            _playing = false;
            _position = Duration.zero;
          });
        }
      });
    } else if (widget.info.kind == 'video') {
      _initVideo();
    }
  }

  Future<void> _initVideo() async {
    try {
      final url = await _urlFuture;
      if (!mounted) return;
      final controller = VideoPlayerController.networkUrl(Uri.parse(url));
      _videoController = controller;
      await controller.initialize();
      if (!mounted) return;
      setState(() => _videoReady = true);
    } catch (e) {
      debugPrint('Gagal memuat video chat: $e');
    }
  }

  Future<void> _toggleVoice(String url) async {
    final player = _player;
    if (player == null) return;
    if (_playing) {
      await player.pause();
      if (mounted) setState(() => _playing = false);
      return;
    }
    if (_position == Duration.zero) {
      await player.play(UrlSource(url));
    } else {
      await player.resume();
    }
    if (mounted) setState(() => _playing = true);
  }

  @override
  void dispose() {
    _player?.dispose();
    _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = Duration(milliseconds: widget.info.durationMs ?? 0);
    return FutureBuilder<String>(
      future: _urlFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done ||
            snapshot.hasError) {
          return SizedBox(
            width: 180,
            height: 70,
            child: Center(
              child: snapshot.hasError
                  ? Icon(
                      Icons.broken_image_outlined,
                      size: 22,
                      color: Colors.black38,
                    )
                  : const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
            ),
          );
        }

        final url = snapshot.data!;
        switch (widget.info.kind) {
          case 'voice':
            return _buildVoice(url, duration);
          case 'photo':
            return _buildPhoto(url);
          case 'video':
            return _buildVideo();
          default:
            return Text(widget.info.path);
        }
      },
    );
  }

  Widget _buildVoice(String url, Duration duration) {
    return SizedBox(
      width: 210,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () => _toggleVoice(url),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.brown,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LinearProgressIndicator(
                      value: duration.inMilliseconds == 0
                          ? 0
                          : (_position.inMilliseconds / duration.inMilliseconds)
                                .clamp(0.0, 1.0),
                      minHeight: 3,
                      backgroundColor: Colors.black12,
                      color: AppColors.teal,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${formatChatDuration(_position)} / ${formatChatDuration(duration)}',
                      style: TextStyle(
                        fontFamily: 'Kanit',
                        fontSize: 9,
                        color: Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.graphic_eq_rounded, size: 16, color: AppColors.brown),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.mic_rounded, size: 11, color: Colors.black45),
              const SizedBox(width: 3),
              Text(
                '${'voice_note'.tr()} · ${widget.time}',
                style: TextStyle(
                  fontFamily: 'Kanit',
                  fontSize: 9,
                  color: Colors.black45,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhoto(String url) {
    return GestureDetector(
      onTap: () => showDialog(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          child: InteractiveViewer(
            child: Image.network(url, fit: BoxFit.contain),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          alignment: Alignment.bottomRight,
          children: [
            Image.network(
              url,
              width: 180,
              height: 140,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Container(
                  width: 180,
                  height: 140,
                  color: Colors.black12,
                  child: const Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
              },
            ),
            Container(
              margin: const EdgeInsets.all(6),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${'photo'.tr()} · ${widget.time}',
                style: TextStyle(
                  fontFamily: 'Kanit',
                  fontSize: 9,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideo() {
    final controller = _videoController;
    if (controller == null || !_videoReady) {
      return Container(
        width: 190,
        height: 130,
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () {
        setState(() {
          if (controller.value.isPlaying) {
            controller.pause();
          } else {
            controller.play();
          }
        });
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: 190,
              height: 130,
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              ),
            ),
            if (!controller.value.isPlaying)
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${'video'.tr()} · ${widget.time}',
                  style: TextStyle(
                    fontFamily: 'Kanit',
                    fontSize: 9,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
