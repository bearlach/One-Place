import 'dart:async';
import 'dart:convert';

import '../theme/app_theme.dart';
import 'dart:io';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/chat_media.dart';
import '../services/oneplace_session.dart';
import '../widgets/chat_header.dart';

class GroupChatScreen extends StatefulWidget {
  final dynamic roomId;
  final String roomName;
  final String? roomPhotoUrl;
  final Map<String, String> memberNames;
  final Map<String, String?> memberPhotos;

  const GroupChatScreen({
    super.key,
    required this.roomId,
    required this.roomName,
    required this.memberNames,
    this.memberPhotos = const {},
    this.roomPhotoUrl,
  });

  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen> {
  static Color get brown => AppColors.brown;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;
  static Color get bubbleOther => AppColors.bubbleOther;

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<bool> _hasText = ValueNotifier<bool>(false);

  late final String _myId;
  List<Map<String, dynamic>> _messages = [];
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  bool _isSending = false;
  bool _isPremium = false;
  bool _isParent = false;
  bool _isUploadingMedia = false;
  Map<String, String> _memberNames = {};
  Map<String, String?> _memberPhotos = {};
  int _memberCount = 0;
  final ChatMediaRecorder _recorder = ChatMediaRecorder();
  Timer? _recordTicker;
  Duration _recordElapsed = Duration.zero;
  String? _recordPath;
  File? _pendingFile;
  ChatMediaInfo? _pendingMedia;

  String get _cacheKey => 'group_chat_cache_${widget.roomId}';

  String get _myName {
    final user = Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['name'] as String?;
    return (name != null && name.isNotEmpty) ? name : 'unknown_user'.tr();
  }

  String _mediaLabel(ChatMediaInfo info) {
    switch (info.kind) {
      case 'voice':
        return 'voice_note'.tr();
      case 'photo':
        return 'photo'.tr();
      case 'video':
        return 'video'.tr();
      default:
        return 'media'.tr();
    }
  }

  @override
  void initState() {
    super.initState();
    _myId = Supabase.instance.client.auth.currentUser!.id;
    _memberNames = Map<String, String>.from(widget.memberNames);
    _memberPhotos = Map<String, String?>.from(widget.memberPhotos);
    _memberCount = widget.memberNames.length;
    _messageController.addListener(() {
      final value = _messageController.text.trim().isNotEmpty;
      if (_hasText.value != value) _hasText.value = value;
    });
    _loadCachedMessages();
    _listenToMessages();
    _loadPremium();
    _loadMembers();
    _loadMemberCount();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _recordTicker?.cancel();
    _recorder.dispose();
    _hasText.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPremium() async {
    final results = await Future.wait([
      ChatPremium.isRoomPremium(widget.roomId),
      OnePlaceSession.isParent(widget.roomId, _myId),
    ]);
    if (!mounted) return;
    setState(() {
      _isPremium = results[0];
      _isParent = results[1];
    });
  }

  Future<void> _loadMembers() async {
    try {
      final supabase = Supabase.instance.client;
      final parents = await supabase
          .from('parents')
          .select('id_user, nama, photo_url')
          .eq('id_room', widget.roomId);
      final children = await supabase
          .from('child')
          .select('id_user, nama, photo_url')
          .eq('id_room', widget.roomId);

      final names = <String, String>{};
      final photos = <String, String?>{};
      for (final row in [
        ...List<Map<String, dynamic>>.from(parents),
        ...List<Map<String, dynamic>>.from(children),
      ]) {
        final id = row['id_user']?.toString();
        if (id == null) continue;
        names[id] = row['nama'] as String? ?? 'unknown_user'.tr();
        photos[id] = row['photo_url'] as String?;
      }
      if (!mounted || names.isEmpty) return;
      setState(() {
        _memberNames = names;
        _memberPhotos = photos;
      });
    } catch (e) {
      debugPrint('Gagal load anggota group chat: $e');
    }
  }

  Future<void> _loadMemberCount() async {
    final count = await OnePlaceSession.memberCount(widget.roomId);
    if (!mounted) return;
    if (_memberCount != count) setState(() => _memberCount = count);
  }

  Future<void> _loadCachedMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_cacheKey);
      if (cached == null) return;

      final decoded = jsonDecode(cached) as List;
      final cachedMessages = decoded.cast<Map<String, dynamic>>();

      if (mounted && cachedMessages.isNotEmpty) {
        setState(() => _messages = cachedMessages);
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('Gagal load cache group chat: $e');
    }
  }

  Future<void> _saveMessagesToCache(List<Map<String, dynamic>> messages) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(messages));
    } catch (e) {
      debugPrint('Gagal simpan cache group chat: $e');
    }
  }

  void _listenToMessages() {
    final supabase = Supabase.instance.client;
    _subscription = supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('room_id', widget.roomId)
        .order('created_at', ascending: true)
        .listen(
          (allRoomMessages) {
            final groupMessages = allRoomMessages
                .where((m) => m['receiver_id'] == null)
                .toList();

            setState(() => _messages = groupMessages);
            _saveMessagesToCache(groupMessages);

            _scrollToBottom();
          },
          onError: (Object error) {
            debugPrint('Gagal stream pesan group chat: $error');
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'chat.group_load_failed'.tr(),
                  style: GoogleFonts.kanit(fontSize: 11),
                ),
              ),
            );
          },
        );
  }

  void _upsertLocalMessage(Map<String, dynamic> row) {
    final index = _messages.indexWhere(
      (message) => message['id']?.toString() == row['id']?.toString(),
    );
    if (index >= 0) {
      _messages[index] = row;
    } else {
      _messages.add(row);
      _messages.sort(
        (a, b) => (a['created_at'] as String? ?? '').compareTo(
          b['created_at'] as String? ?? '',
        ),
      );
    }
    if (!mounted) return;
    setState(() => _messages = List<Map<String, dynamic>>.from(_messages));
    _saveMessagesToCache(_messages);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ============================================================
  // Kirim notifikasi ke semua member LAIN di room (bukan diri sendiri)
  // ============================================================
  Future<void> _notifyOtherMembers(
    String displayText, {
    String media = 'text',
    String? text,
  }) async {
    try {
      final otherMemberIds = _memberNames.keys
          .where((id) => id != _myId)
          .toList();

      if (otherMemberIds.isEmpty) return;

      final normalizedMedia =
          const {'text', 'voice', 'photo', 'video'}.contains(media)
          ? media
          : 'text';
      final textPayload = media == 'text' ? text : null;

      final notifRows = otherMemberIds
          .map(
            (memberId) => {
              'id_room': widget.roomId,
              'id_recipient': memberId,
              'id_sender': _myId,
              'type': 'chat_group',
              'title': widget.roomName,
              'body': '$_myName: $displayText',
              'meta': {
                'roomName': widget.roomName,
                'roomPhotoUrl': widget.roomPhotoUrl,
                'memberNames': _memberNames,
                'memberPhotos': _memberPhotos,
                'kind': 'chat_group',
                'params': {
                  'sender_name': _myName,
                  'media': normalizedMedia,
                  if (normalizedMedia == 'text' && textPayload != null)
                    'text': textPayload,
                },
              },
            },
          )
          .toList();

      await Supabase.instance.client.from('notifications').insert(notifRows);
    } catch (e) {
      debugPrint('Gagal kirim notifikasi group chat: $e');
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() => _isSending = true);
    _messageController.clear();

    try {
      final inserted = await Supabase.instance.client
          .from('messages')
          .insert({
            'room_id': widget.roomId,
            'sender_id': _myId,
            'receiver_id': null,
            'text': text,
          })
          .select()
          .single();

      _upsertLocalMessage(inserted);
      final insertedText = inserted['text'] as String? ?? text;
      _notifyOtherMembers(insertedText, media: 'text', text: insertedText);
    } catch (e) {
      debugPrint('Gagal kirim pesan group: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'chat.send_failed'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<bool> _guardPremium() async {
    if (!_isPremium) await _loadPremium();
    if (_isPremium) return true;
    if (!mounted) return false;
    await showPremiumLockedDialog(
      context,
      roomId: widget.roomId,
      roomName: widget.roomName,
      isParent: _isParent,
    );
    await _loadPremium();
    return false;
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _startRecording() async {
    if (!await _guardPremium()) return;
    final granted = await _recorder.start();
    if (!granted) {
      _showError('group_microphone_permission'.tr());
      return;
    }
    _recordPath = _recorder.path;
    _recordElapsed = Duration.zero;
    _recordTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordElapsed = _recorder.elapsed);
    });
    if (mounted) setState(() {});
  }

  Future<void> _finishRecording() async {
    _recordTicker?.cancel();
    _recordTicker = null;
    final elapsed = _recordElapsed;
    final path = await _recorder.stop();
    _recordPath = null;
    _recordElapsed = Duration.zero;

    if (path == null) return;
    final file = File(path);
    if (!await file.exists()) return;

    if (elapsed.inSeconds < 1) {
      await file.delete();
      _showError('group_voice_too_short'.tr());
      return;
    }

    if (!mounted) return;
    setState(() {
      _pendingFile = file;
      _pendingMedia = ChatMediaInfo(
        kind: 'voice',
        path: '',
        durationMs: elapsed.inMilliseconds,
      );
    });
  }

  Future<void> _cancelRecording() async {
    _recordTicker?.cancel();
    _recordTicker = null;
    await _recorder.cancel();
    if (!mounted) return;
    setState(() {
      _recordPath = null;
      _recordElapsed = Duration.zero;
    });
  }

  Future<void> _pickMedia(String kind) async {
    if (!await _guardPremium()) return;
    try {
      final picker = ImagePicker();
      final XFile? picked = kind == 'photo'
          ? await picker.pickImage(
              source: ImageSource.gallery,
              imageQuality: 85,
            )
          : await picker.pickVideo(source: ImageSource.gallery);
      if (picked == null || !mounted) return;

      setState(() {
        _pendingFile = File(picked.path);
        _pendingMedia = ChatMediaInfo(kind: kind, path: '', name: picked.name);
      });
    } catch (e) {
      debugPrint('Gagal memilih media group chat: $e');
      _showError('chat.pick_media_failed'.tr());
    }
  }

  void _cancelPending() {
    if (!mounted) return;
    setState(() {
      _pendingFile = null;
      _pendingMedia = null;
    });
  }

  Future<void> _sendPendingMedia() async {
    final file = _pendingFile;
    final info = _pendingMedia;
    if (file == null || info == null || _isUploadingMedia) return;
    if (!await _guardPremium()) return;

    setState(() => _isUploadingMedia = true);
    try {
      final extension = ChatMediaStorage.extensionFor(info.kind, info.name);
      final mimeType = ChatMediaStorage.mimeFor(info.kind, info.name);

      final path = ChatMediaStorage.buildPath(
        widget.roomId,
        _myId,
        info.kind,
        extension,
      );
      await ChatMediaStorage.upload(file, path, mimeType);

      final stored = ChatMediaInfo(
        kind: info.kind,
        path: path,
        durationMs: info.durationMs,
        name: info.name,
      );
      final inserted = await Supabase.instance.client
          .from('messages')
          .insert({
            'room_id': widget.roomId,
            'sender_id': _myId,
            'receiver_id': null,
            'text': ChatMediaCodec.encode(stored),
          })
          .select()
          .single();

      _upsertLocalMessage(inserted);
      _notifyOtherMembers(_mediaLabel(stored), media: stored.kind);
      _cancelPending();
    } catch (e) {
      debugPrint('Gagal kirim media group chat: $e');
      _showError('chat.send_media_failed'.tr());
    } finally {
      if (mounted) setState(() => _isUploadingMedia = false);
    }
  }

  Future<void> _showMediaMenu() async {
    await showChatMediaMenu(
      context: context,
      isPremium: _isPremium,
      onVoice: _startRecording,
      onPhoto: () => _pickMedia('photo'),
      onVideo: () => _pickMedia('video'),
      onLocked: () async {
        await showPremiumLockedDialog(
          context,
          roomId: widget.roomId,
          roomName: widget.roomName,
          isParent: _isParent,
        );
        await _loadPremium();
      },
    );
  }

  Future<bool> _canDeleteMessage(Map<String, dynamic> msg) async {
    if (msg['sender_id']?.toString() == _myId) return true;
    try {
      return await OnePlaceSession.isParent(widget.roomId, _myId);
    } catch (_) {
      return false;
    }
  }

  Future<void> _showMessageActions(Map<String, dynamic> msg) async {
    if (!await _canDeleteMessage(msg)) return;
    if (!mounted) return;

    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 34,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.black12,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Colors.red.shade700,
              ),
              title: Text(
                'delete_message'.tr(),
                style: GoogleFonts.kanit(fontSize: 13, color: Colors.black87),
              ),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );

    if (choice == 'delete' && mounted) {
      await _confirmDeleteMessage(msg);
    }
  }

  Future<void> _confirmDeleteMessage(Map<String, dynamic> msg) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'delete_message'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'confirm_delete_message'.tr(),
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('cancel'.tr(), style: GoogleFonts.kanit(fontSize: 11)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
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

    if (confirm == true && mounted) {
      await _deleteMessage(msg);
    }
  }

  Future<void> _deleteMessage(Map<String, dynamic> msg) async {
    final messageId = msg['id'];
    final media = ChatMediaCodec.decode(msg['text'] as String?);

    try {
      if (media != null) {
        try {
          await ChatMediaStorage.remove(media.path);
        } catch (e) {
          final detail = e.toString().toLowerCase();
          if (!detail.contains('not found') && !detail.contains('404')) {
            rethrow;
          }
        }
      }

      await Supabase.instance.client
          .from('messages')
          .delete()
          .eq('id', messageId)
          .eq('room_id', widget.roomId);

      if (!mounted) return;
      setState(() {
        _messages = _messages
            .where((item) => item['id']?.toString() != messageId?.toString())
            .toList();
      });
      await _saveMessagesToCache(_messages);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'message_deleted'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    } catch (e) {
      debugPrint('Gagal hapus pesan group chat: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'chat.delete_failed'.tr(),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    }
  }

  Widget _buildPendingPreview() {
    final info = _pendingMedia!;
    final label = _mediaLabel(info);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Row(
        children: [
          if (info.kind == 'photo' && _pendingFile != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.file(
                _pendingFile!,
                width: 46,
                height: 46,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    Icon(Icons.image_rounded, size: 18, color: brown),
              ),
            )
          else
            Icon(
              info.kind == 'voice'
                  ? Icons.mic_rounded
                  : info.kind == 'photo'
                  ? Icons.image_rounded
                  : Icons.videocam_rounded,
              size: 18,
              color: brown,
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: GoogleFonts.kanit(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
                if (_isUploadingMedia)
                  Text(
                    'uploading'.tr(),
                    style: GoogleFonts.kanit(fontSize: 10, color: brown),
                  ),
                Text(
                  info.name ?? 'voice_note'.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.kanit(fontSize: 10, color: Colors.black45),
                ),
              ],
            ),
          ),
          if (_isUploadingMedia)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Tooltip(
              message: 'remove_attachment'.tr(),
              child: IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: Colors.black45,
                ),
                onPressed: _cancelPending,
              ),
            ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'send'.tr(),
            child: GestureDetector(
              onTap: _isUploadingMedia ? null : _sendPendingMedia,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: brown, shape: BoxShape.circle),
                child: Icon(Icons.send_rounded, size: 18, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComposer() {
    if (_recordPath != null) {
      return Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: Colors.red,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              formatChatDuration(_recordElapsed),
              style: GoogleFonts.kanit(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: _cancelRecording,
              child: Text(
                'cancel'.tr(),
                style: GoogleFonts.kanit(color: Colors.black54),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: _finishRecording,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: brown,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.send_rounded, size: 16, color: Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      'send'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        color: Colors.white,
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_pendingFile != null && _pendingMedia != null)
          _buildPendingPreview(),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              top: BorderSide(color: brown.withValues(alpha: 0.08)),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Container(
            constraints: const BoxConstraints(minHeight: 50),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: offWhite,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: brown.withValues(alpha: 0.16)),
              boxShadow: [
                BoxShadow(
                  color: brown.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Tooltip(
                  message: 'add_attachment'.tr(),
                  child: GestureDetector(
                    onTap: _showMediaMenu,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: brown.withValues(alpha: 0.09),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.add_rounded, size: 22, color: brown),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Focus(
                      onKeyEvent: (_, event) {
                        if (event is KeyDownEvent &&
                            (event.logicalKey == LogicalKeyboardKey.enter ||
                                event.logicalKey ==
                                    LogicalKeyboardKey.numpadEnter) &&
                            !HardwareKeyboard.instance.isShiftPressed) {
                          if (_hasText.value && !_isSending) {
                            _sendMessage();
                          }
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: TextField(
                        controller: _messageController,
                        minLines: 1,
                        maxLines: 4,
                        keyboardType: TextInputType.multiline,
                        style: GoogleFonts.kanit(
                          fontSize: 14,
                          color: Colors.black87,
                        ),
                        decoration: InputDecoration(
                          filled: false,
                          hintText: 'group_message_hint'.tr(),
                          hintStyle: GoogleFonts.kanit(
                            fontSize: 13,
                            color: Colors.black45,
                          ),
                          border: InputBorder.none,
                          isCollapsed: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) {
                          if (_hasText.value && !_isSending) {
                            _sendMessage();
                          }
                        },
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                ValueListenableBuilder<bool>(
                  valueListenable: _hasText,
                  builder: (context, hasText, _) {
                    final canSend = hasText && !_isSending;
                    return Tooltip(
                      message: 'send_message'.tr(),
                      child: GestureDetector(
                        onTap: canSend ? _sendMessage : null,
                        behavior: HitTestBehavior.opaque,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: canSend ? brown : Colors.grey.shade300,
                            shape: BoxShape.circle,
                          ),
                          child: _isSending
                              ? SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: brown,
                                  ),
                                )
                              : Icon(
                                  Icons.send_rounded,
                                  size: 19,
                                  color: canSend
                                      ? Colors.white
                                      : Colors.black45,
                                ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _timeLabel(String createdAt) {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    return DateFormat.jm(context.locale.languageCode).format(dt);
  }

  Widget _buildAvatar(String? photoUrl, String name) {
    final initial = name.isNotEmpty ? name[0].toUpperCase() : '?';
    return Container(
      width: 32,
      height: 32,
      margin: const EdgeInsets.only(right: 8),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.grey.shade300,
        image: photoUrl != null
            ? DecorationImage(image: NetworkImage(photoUrl), fit: BoxFit.cover)
            : null,
      ),
      child: photoUrl == null
          ? Center(
              child: Text(
                initial,
                style: GoogleFonts.kanit(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            ChatHeader(
              title: widget.roomName,
              subtitle: 'group_members_count'.tr(
                namedArgs: {'count': '$_memberCount'},
              ),
              photoUrl: widget.roomPhotoUrl,
              fallbackIcon: Icons.house_rounded,
              avatarBackgroundColor: Colors.white24,
              onBack: () => Navigator.pop(context),
            ),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(28),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    Expanded(
                      child: _messages.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                ),
                                child: Text(
                                  'group_empty_hint'.tr(),
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.kanit(
                                    color: Colors.black54,
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            )
                          : Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 820,
                                ),
                                child: ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    20,
                                    16,
                                    8,
                                  ),
                                  itemCount: _messages.length,
                              itemBuilder: (context, index) {
                                final msg = _messages[index];
                                final isMe = msg['sender_id'] == _myId;
                                final senderId = msg['sender_id'] as String;
                                final senderName =
                                    _memberNames[senderId] ??
                                    'unknown_user'.tr();
                                final senderPhoto = _memberPhotos[senderId];
                                final text = msg['text'] as String? ?? '';
                                final media = ChatMediaCodec.decode(text);
                                final time = _timeLabel(
                                  msg['created_at'] as String? ?? '',
                                );

                                return Align(
                                  alignment: isMe
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      if (!isMe)
                                        _buildAvatar(senderPhoto, senderName),
                                      Flexible(
                                        child: Column(
                                          crossAxisAlignment: isMe
                                              ? CrossAxisAlignment.end
                                              : CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (!isMe)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 4,
                                                  left: 4,
                                                ),
                                                child: Text(
                                                  senderName,
                                                  style: GoogleFonts.kanit(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: brown,
                                                  ),
                                                ),
                                              ),
                                            GestureDetector(
                                              onLongPress: () =>
                                                  _showMessageActions(msg),
                                              child: Container(
                                                margin: const EdgeInsets.only(
                                                  bottom: 6,
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 8,
                                                    ),
                                                constraints: BoxConstraints(
                                                  maxWidth:
                                                      MediaQuery.of(
                                                        context,
                                                      ).size.width *
                                                      0.65,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: isMe
                                                      ? Colors.white
                                                      : bubbleOther,
                                                  borderRadius: BorderRadius.only(
                                                    topLeft:
                                                        const Radius.circular(
                                                          14,
                                                        ),
                                                    topRight:
                                                        const Radius.circular(
                                                          14,
                                                        ),
                                                    bottomLeft: Radius.circular(
                                                      isMe ? 14 : 4,
                                                    ),
                                                    bottomRight:
                                                        Radius.circular(
                                                          isMe ? 4 : 14,
                                                        ),
                                                  ),
                                                  boxShadow: isMe
                                                      ? [
                                                          BoxShadow(
                                                            color: Colors.black
                                                                .withValues(
                                                                  alpha: 0.06,
                                                                ),
                                                            blurRadius: 4,
                                                            offset:
                                                                const Offset(
                                                                  0,
                                                                  1,
                                                                ),
                                                          ),
                                                        ]
                                                      : null,
                                                ),
                                                child: media == null
                                                    ? Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .end,
                                                        children: [
                                                          Flexible(
                                                            child: Text(
                                                              text,
                                                              style:
                                                                  GoogleFonts.kanit(
                                                                    fontSize:
                                                                        12,
                                                                    color: Colors
                                                                        .black87,
                                                                    height: 1.3,
                                                                  ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 4,
                                                          ),
                                                          Text(
                                                            time,
                                                            style:
                                                                GoogleFonts.kanit(
                                                                  fontSize: 9,
                                                                  color: Colors
                                                                      .black38,
                                                                ),
                                                          ),
                                                        ],
                                                      )
                                                    : ChatMediaView(
                                                        info: media,
                                                        isMe: isMe,
                                                        time: time,
                                                      ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                              ),
                            ),
                    ),

                    SafeArea(
                      top: false,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 820),
                          child: _buildComposer(),
                        ),
                      ),
                    ),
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
