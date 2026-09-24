import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  static const Color brown = Color(0xFF694A47);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);
  static const Color bubbleOther = Color(0xFFF0EEEE);

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late final String _myId;
  List<Map<String, dynamic>> _messages = [];
  StreamSubscription<List<Map<String, dynamic>>>? _subscription;
  bool _isSending = false;

  String get _cacheKey => 'group_chat_cache_${widget.roomId}';

  String get _myName {
    final user = Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['name'] as String?;
    return (name != null && name.isNotEmpty) ? name : 'Seseorang';
  }

  @override
  void initState() {
    super.initState();
    _myId = Supabase.instance.client.auth.currentUser!.id;
    _loadCachedMessages();
    _listenToMessages();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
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
        .listen((allRoomMessages) {
      final groupMessages =
          allRoomMessages.where((m) => m['receiver_id'] == null).toList();

      setState(() => _messages = groupMessages);
      _saveMessagesToCache(groupMessages);

      _scrollToBottom();
    });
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
  Future<void> _notifyOtherMembers(String text) async {
    try {
      final otherMemberIds =
          widget.memberNames.keys.where((id) => id != _myId).toList();

      if (otherMemberIds.isEmpty) return;

      final notifRows = otherMemberIds.map((memberId) => {
            'id_room': widget.roomId,
            'id_recipient': memberId,
            'id_sender': _myId,
            'type': 'chat_group',
            'title': '${widget.roomName}',
            'body': '$_myName: $text',
            'meta': {
              'roomName': widget.roomName,
              'roomPhotoUrl': widget.roomPhotoUrl,
              'memberNames': widget.memberNames,
              'memberPhotos': widget.memberPhotos,
            },
          }).toList();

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
      await Supabase.instance.client.from('messages').insert({
        'room_id': widget.roomId,
        'sender_id': _myId,
        'receiver_id': null,
        'text': text,
      });

      _notifyOtherMembers(text);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal kirim pesan: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  String _timeLabel(String createdAt) {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h.$m';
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
      body: Stack(
        children: [
          Container(color: cream),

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
                      decoration: const BoxDecoration(
                        color: brown,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 22),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white24,
                      image: widget.roomPhotoUrl != null
                          ? DecorationImage(image: NetworkImage(widget.roomPhotoUrl!), fit: BoxFit.cover)
                          : null,
                    ),
                    child: widget.roomPhotoUrl == null
                        ? const Icon(Icons.house_rounded, color: brown, size: 20)
                        : null,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          widget.roomName,
                          style: GoogleFonts.kanit(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black87),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${widget.memberNames.length} members',
                          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.more_vert_rounded, size: 20, color: Colors.black54),
                ],
              ),
            ),
          ),

          Positioned(
            top: 100,
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(topLeft: Radius.circular(28), topRight: Radius.circular(28)),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: _messages.isEmpty
                        ? Center(
                            child: Text(
                              'Mulai ngobrol bareng keluarga 👋',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.kanit(color: Colors.black38, fontSize: 12),
                            ),
                          )
                        : ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                            itemCount: _messages.length,
                            itemBuilder: (context, index) {
                              final msg = _messages[index];
                              final isMe = msg['sender_id'] == _myId;
                              final senderId = msg['sender_id'] as String;
                              final senderName = widget.memberNames[senderId] ?? 'User';
                              final senderPhoto = widget.memberPhotos[senderId];
                              final text = msg['text'] as String? ?? '';
                              final time = _timeLabel(msg['created_at'] as String? ?? '');

                              return Align(
                                alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (!isMe) _buildAvatar(senderPhoto, senderName),
                                    Flexible(
                                      child: Column(
                                        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (!isMe)
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 4, left: 4),
                                              child: Text(
                                                senderName,
                                                style: GoogleFonts.kanit(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: brown,
                                                ),
                                              ),
                                            ),
                                          Container(
                                            margin: const EdgeInsets.only(bottom: 6),
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.65),
                                            decoration: BoxDecoration(
                                              color: isMe ? Colors.white : bubbleOther,
                                              borderRadius: BorderRadius.only(
                                                topLeft: const Radius.circular(14),
                                                topRight: const Radius.circular(14),
                                                bottomLeft: Radius.circular(isMe ? 14 : 4),
                                                bottomRight: Radius.circular(isMe ? 4 : 14),
                                              ),
                                              boxShadow: isMe
                                                  ? [
                                                      BoxShadow(
                                                        color: Colors.black.withOpacity(0.06),
                                                        blurRadius: 4,
                                                        offset: const Offset(0, 1),
                                                      ),
                                                    ]
                                                  : null,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: CrossAxisAlignment.end,
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    text,
                                                    style: GoogleFonts.kanit(fontSize: 12, color: Colors.black87, height: 1.3),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  time,
                                                  style: GoogleFonts.kanit(fontSize: 9, color: Colors.black38),
                                                ),
                                              ],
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

                  SafeArea(
                    top: false,
                    child: Container(
                      color: Colors.white,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: offWhite,
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8, offset: const Offset(0, 2)),
                          ],
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: 16),
                            const Icon(Icons.mic_none_rounded, size: 20, color: Colors.black45),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: _messageController,
                                style: GoogleFonts.kanit(fontSize: 13, color: Colors.black87),
                                decoration: InputDecoration(
                                  hintText: 'Message the family...',
                                  hintStyle: GoogleFonts.kanit(fontSize: 13, color: Colors.black38),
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
                                        width: 18, height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black45),
                                      )
                                    : const Icon(Icons.send_rounded, size: 20, color: Colors.black54),
                              ),
                            ),
                          ],
                        ),
                      ),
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