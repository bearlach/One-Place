import 'dart:async';
import 'dart:io';

import '../theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/chat_media.dart';
import '../services/oneplace_session.dart';

class ChatDetailScreen extends StatefulWidget {
  final dynamic roomId;
  final dynamic otherUserId;
  final String otherUserName;
  final String? otherUserPhoto;

  const ChatDetailScreen({
    super.key,
    required this.roomId,
    required this.otherUserId,
    required this.otherUserName,
    this.otherUserPhoto,
  });

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  static Color get brown => AppColors.brown;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;
  static Color get bubbleOther => AppColors.bubbleOther;

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late final String _myId;
  List<Map<String, dynamic>> _messages = [];
  Timer? _pollTimer;
  bool _isSending = false;
  bool _isLoading = true;
  bool _isPremium = false;
  bool _isParent = false;
  String _roomName = 'chat.family_room'.tr();
  bool _isUploadingMedia = false;
  final ChatMediaRecorder _recorder = ChatMediaRecorder();
  Timer? _recordTicker;
  Duration _recordElapsed = Duration.zero;
  String? _recordPath;
  File? _pendingFile;
  ChatMediaInfo? _pendingMedia;

  @override
  void initState() {
    super.initState();
    _myId = Supabase.instance.client.auth.currentUser!.id;
    _fetchMessages(scrollToBottom: true);
    // Poll tiap 3 detik sebagai fallback kalau realtime stream tidak jalan,
    // biar pesan dari lawan chat tetap otomatis muncul tanpa perlu refresh manual.
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _fetchMessages();
    });
    _loadPremium();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _recordTicker?.cancel();
    _recorder.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPremium() async {
    final results = await Future.wait([
      ChatPremium.roomInfo(widget.roomId),
      OnePlaceSession.isParent(widget.roomId, _myId),
    ]);
    if (!mounted) return;
    final info = results[0] as Map<String, dynamic>;
    setState(() {
      _isPremium = info['premium'] as bool;
      _roomName = info['name'] as String;
      _isParent = results[1] as bool;
    });
  }

  Future<void> _fetchMessages({bool scrollToBottom = false}) async {
    try {
      final rows = await Supabase.instance.client
          .from('messages')
          .select()
          .eq('room_id', widget.roomId)
          .or(
            'and(sender_id.eq.$_myId,receiver_id.eq.${widget.otherUserId}),'
            'and(sender_id.eq.${widget.otherUserId},receiver_id.eq.$_myId)',
          )
          .order('created_at', ascending: true);

      final list = List<Map<String, dynamic>>.from(rows);

      if (!mounted) return;

      // Cuma update state kalau memang ada perubahan jumlah pesan,
      // biar tidak rebuild terus-terusan tiap 3 detik tanpa alasan.
      if (list.length != _messages.length || _isLoading) {
        setState(() {
          _messages = list;
          _isLoading = false;
        });
        if (scrollToBottom || list.length != _messages.length) {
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
      }
    } catch (e) {
      if (mounted && _isLoading) setState(() => _isLoading = false);
    }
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
    setState(() {
      _messages = List<Map<String, dynamic>>.from(_messages);
      _isLoading = false;
    });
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

  String get _myName {
    final user = Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['name'] as String?;
    return (name != null && name.isNotEmpty) ? name : 'unknown_user'.tr();
  }

  Future<void> _notifyOtherUser(
    String displayText, {
    String media = 'text',
    String? text,
  }) async {
    final normalizedMedia = switch (media) {
      'voice' || 'photo' || 'video' => media,
      _ => 'text',
    };
    final includeText = media == 'text' && text != null;
    try {
      await Supabase.instance.client.from('notifications').insert({
        'id_room': widget.roomId,
        'id_recipient': widget.otherUserId,
        'id_sender': _myId,
        'type': 'chat_private',
        'title': _myName,
        'body': displayText,
        'meta': {
          'otherUserId': _myId,
          'otherUserName': _myName,
          'otherUserPhoto': null,
          'kind': 'chat_private',
          'params': {
            'sender_name': _myName,
            'media': normalizedMedia,
            if (includeText) 'text': text,
          },
        },
      });
    } catch (e) {
      debugPrint('Gagal kirim notifikasi chat pribadi: $e');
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
            'receiver_id': widget.otherUserId,
            'text': text,
          })
          .select()
          .single();

      _upsertLocalMessage(inserted);
      final sentText = inserted['text'] as String? ?? text;
      _notifyOtherUser(sentText, media: 'text', text: sentText);
    } catch (e) {
      debugPrint('Gagal kirim pesan: $e');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('chat.send_failed'.tr())));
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
      roomName: _roomName,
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
      debugPrint('Gagal memilih media: $e');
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
      await Supabase.instance.client.from('messages').insert({
        'room_id': widget.roomId,
        'sender_id': _myId,
        'receiver_id': widget.otherUserId,
        'text': ChatMediaCodec.encode(stored),
      });

      _notifyOtherUser(
        ChatMediaCodec.notificationLabel(stored),
        media: stored.kind,
      );
      await _fetchMessages(scrollToBottom: true);
      _cancelPending();
    } catch (e) {
      debugPrint('Gagal kirim media: $e');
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
          roomName: _roomName,
          isParent: _isParent,
        );
        await _loadPremium();
      },
    );
  }

  Future<void> _showMessageActions(Map<String, dynamic> msg) async {
    if (msg['sender_id']?.toString() != _myId) return;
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
      await _fetchMessages();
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
      debugPrint('Gagal hapus pesan: $e');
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
    final label = ChatMediaCodec.notificationLabel(info);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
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
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: const Icon(
                Icons.close_rounded,
                size: 20,
                color: Colors.black45,
              ),
              onPressed: _cancelPending,
            ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: _isUploadingMedia ? null : _sendPendingMedia,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: brown, shape: BoxShape.circle),
              child: const Icon(
                Icons.send_rounded,
                size: 18,
                color: Colors.white,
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
        padding: const EdgeInsets.fromLTRB(18, 12, 16, 14),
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
                    const Icon(
                      Icons.send_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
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
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              color: offWhite,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: _showMediaMenu,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(Icons.add_rounded, size: 24, color: brown),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    style: GoogleFonts.kanit(
                      fontSize: 13,
                      color: Colors.black87,
                    ),
                    decoration: InputDecoration(
                      hintText: 'message_hint'.tr(),
                      hintStyle: GoogleFonts.kanit(
                        fontSize: 13,
                        color: Colors.black38,
                      ),
                      border: InputBorder.none,
                      isCollapsed: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _isSending ? null : _sendMessage,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: _isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black45,
                            ),
                          )
                        : const Icon(
                            Icons.send_rounded,
                            size: 20,
                            color: Colors.black54,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _dateLabel(String createdAt) {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(msgDay).inDays;
    if (diff == 0) return 'today'.tr();
    if (diff == 1) return 'yesterday'.tr();
    return DateFormat.yMMMd(context.locale.languageCode).format(dt);
  }

  String _timeLabel(String createdAt) {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    return DateFormat.jm(context.locale.languageCode).format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final items = <dynamic>[];
    String? lastDate;
    for (final msg in _messages) {
      final createdAt = msg['created_at'] as String? ?? '';
      final label = _dateLabel(createdAt);
      if (label != lastDate) {
        items.add({'type': 'separator', 'label': label});
        lastDate = label;
      }
      items.add({'type': 'message', 'data': msg});
    }

    return Scaffold(
      backgroundColor: cream,
      body: Stack(
        children: [
          // Cream background
          Container(color: cream),

          // Header
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 24, 16, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: brown,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.grey.shade300,
                      image: widget.otherUserPhoto != null
                          ? DecorationImage(
                              image: NetworkImage(widget.otherUserPhoto!),
                              fit: BoxFit.cover,
                            )
                          : null,
                    ),
                    child: widget.otherUserPhoto == null
                        ? Center(
                            child: Text(
                              widget.otherUserName.isNotEmpty
                                  ? widget.otherUserName[0].toUpperCase()
                                  : '?',
                              style: GoogleFonts.kanit(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.otherUserName,
                      style: GoogleFonts.kanit(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.more_vert_rounded,
                    size: 20,
                    color: Colors.black54,
                  ),
                ],
              ),
            ),
          ),

          // White container
          Positioned(
            top: 100,
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(28),
                  topRight: Radius.circular(28),
                ),
              ),
              child: Column(
                children: [
                  // List pesan
                  Expanded(
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : _messages.isEmpty
                        ? Center(
                            child: Text(
                              'start_chatting_with'.tr(
                                namedArgs: {'name': widget.otherUserName},
                              ),
                              textAlign: TextAlign.center,
                              style: GoogleFonts.kanit(
                                color: Colors.black38,
                                fontSize: 12,
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final item = items[index] as Map<String, dynamic>;

                              if (item['type'] == 'separator') {
                                return Center(
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 14,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: brown,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      item['label'] as String,
                                      style: GoogleFonts.kanit(
                                        fontSize: 11,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                );
                              }

                              final msg = item['data'] as Map<String, dynamic>;
                              final isMe = msg['sender_id'] == _myId;
                              final text = msg['text'] as String? ?? '';
                              final media = ChatMediaCodec.decode(text);
                              final createdAt =
                                  msg['created_at'] as String? ?? '';
                              final time = _timeLabel(createdAt);

                              return Align(
                                alignment: isMe
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: GestureDetector(
                                  onLongPress: () => _showMessageActions(msg),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    constraints: BoxConstraints(
                                      maxWidth:
                                          MediaQuery.of(context).size.width *
                                          0.68,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isMe ? Colors.white : bubbleOther,
                                      borderRadius: BorderRadius.only(
                                        topLeft: const Radius.circular(18),
                                        topRight: const Radius.circular(18),
                                        bottomLeft: Radius.circular(
                                          isMe ? 18 : 4,
                                        ),
                                        bottomRight: Radius.circular(
                                          isMe ? 4 : 18,
                                        ),
                                      ),
                                      boxShadow: isMe
                                          ? [
                                              BoxShadow(
                                                color: Colors.black.withOpacity(
                                                  0.06,
                                                ),
                                                blurRadius: 6,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: media == null
                                        ? Row(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  text,
                                                  style: GoogleFonts.kanit(
                                                    fontSize: 13,
                                                    color: Colors.black87,
                                                    height: 1.3,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                time,
                                                style: GoogleFonts.kanit(
                                                  fontSize: 9,
                                                  color: Colors.black38,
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
                              );
                            },
                          ),
                  ),

                  // Input bar
                  SafeArea(top: false, child: _buildComposer()),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
