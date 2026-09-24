import 'dart:async';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  static const Color brown = Color(0xFF694A47);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);
  static const Color bubbleOther = Color(0xFFF0EEEE);

  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late final String _myId;
  List<Map<String, dynamic>> _messages = [];
  Timer? _pollTimer;
  bool _isSending = false;
  bool _isLoading = true;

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
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchMessages({bool scrollToBottom = false}) async {
    try {
      final rows = await Supabase.instance.client
          .from('messages')
          .select()
          .eq('room_id', widget.roomId)
          .or('and(sender_id.eq.$_myId,receiver_id.eq.${widget.otherUserId}),'
              'and(sender_id.eq.${widget.otherUserId},receiver_id.eq.$_myId)')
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

  String get _myName {
    final user = Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['name'] as String?;
    return (name != null && name.isNotEmpty) ? name : 'Seseorang';
  }

  Future<void> _notifyOtherUser(String text) async {
    try {
      await Supabase.instance.client.from('notifications').insert({
        'id_room': widget.roomId,
        'id_recipient': widget.otherUserId,
        'id_sender': _myId,
        'type': 'chat_private',
        'title': _myName,
        'body': text,
        'meta': {
          'otherUserId': _myId,
          'otherUserName': _myName,
          'otherUserPhoto': null,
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
      await Supabase.instance.client.from('messages').insert({
        'room_id': widget.roomId,
        'sender_id': _myId,
        'receiver_id': widget.otherUserId,
        'text': text,
      });
      _notifyOtherUser(text);
      // Langsung fetch ulang biar pesan kita sendiri kelihatan seketika,
      // tidak perlu nunggu polling 3 detik berikutnya.
      await _fetchMessages(scrollToBottom: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('failed_send_message'.tr(namedArgs: {'error': '$e'}))),
        );
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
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
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  String _timeLabel(String createdAt) {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h.$m';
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
                      decoration: const BoxDecoration(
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
                  const Icon(Icons.more_vert_rounded, size: 20, color: Colors.black54),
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
              decoration: const BoxDecoration(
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
                              'start_chatting_with'.tr(namedArgs: {'name': widget.otherUserName}),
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
                                    margin: const EdgeInsets.symmetric(vertical: 14),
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
                              final createdAt = msg['created_at'] as String? ?? '';
                              final time = _timeLabel(createdAt);

                              return Align(
                                alignment: isMe
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  constraints: BoxConstraints(
                                    maxWidth: MediaQuery.of(context).size.width * 0.68,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isMe ? Colors.white : bubbleOther,
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(18),
                                      topRight: const Radius.circular(18),
                                      bottomLeft: Radius.circular(isMe ? 18 : 4),
                                      bottomRight: Radius.circular(isMe ? 4 : 18),
                                    ),
                                    boxShadow: isMe
                                        ? [
                                            BoxShadow(
                                              color: Colors.black.withOpacity(0.06),
                                              blurRadius: 6,
                                              offset: const Offset(0, 2),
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
                                  ),
                                ),
                              );
                            },
                          ),
                  ),

                  // Input bar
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
                            BoxShadow(
                              color: Colors.black.withOpacity(0.05),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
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