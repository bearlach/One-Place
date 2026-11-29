import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'chat_detail_screen.dart';
import 'group_chat_screen.dart';
import 'create_room_screen.dart';
import 'join_room_screen.dart';
import 'sign_in_screen.dart';
import '../services/chat_media.dart';
import '../services/oneplace_session.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static Color get brown => AppColors.brown;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  bool _isLoading = true;
  bool _hasRoom = false;
  bool _parentInRoom = false;

  dynamic _roomId;
  String _roomName = 'chat.room'.tr();
  String? _roomPhotoUrl;
  String? _roomCode;
  List<String> _roomFeatures = [];
  List<Map<String, dynamic>> _members = [];
  List<Map<String, dynamic>> _conversations = [];
  Map<String, String> _memberNames = {};
  Map<String, String?> _memberPhotos = {};
  int _memberCount = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;

    if (user == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final roomId = await OnePlaceSession.findRoomId(user.id);

      if (roomId == null) {
        if (mounted)
          setState(() {
            _hasRoom = false;
            _isLoading = false;
          });
        return;
      }

      final parentInRoom = await OnePlaceSession.isParent(roomId, user.id);
      final memberCount = await OnePlaceSession.memberCount(roomId);
      final room = await supabase
          .from('family_room')
          .select()
          .eq('id_room', roomId)
          .maybeSingle();

      // 'photo_url' ikut di-select biar bisa dipakai buat avatar
      // member di daftar chat.
      final parentsInRoom = await supabase
          .from('parents')
          .select('id_user, nama, photo_url')
          .eq('id_room', roomId);

      final childInRoom = await supabase
          .from('child')
          .select('id_user, nama, photo_url')
          .eq('id_room', roomId);

      final allMembers = [
        ...List<Map<String, dynamic>>.from(parentsInRoom),
        ...List<Map<String, dynamic>>.from(childInRoom),
      ];

      final otherMembers = allMembers
          .where((m) => m['id_user'] != user.id)
          .toList();

      final memberNames = <String, String>{};
      for (final m in allMembers) {
        memberNames[m['id_user'] as String] =
            m['nama'] as String? ?? 'unknown_user'.tr();
      }

      // Diisi dari kolom 'photo_url' tabel parents/child, bukan
      // string kosong lagi -- supaya foto member lain ikut muncul.
      final memberPhotos = <String, String?>{};
      for (final m in allMembers) {
        memberPhotos[m['id_user'] as String] = m['photo_url'] as String?;
      }

      // ============================================================
      // AMBIL PREVIEW PESAN TERAKHIR LANGSUNG DARI TABEL 'messages'.
      //
      // Sebelumnya preview ini diambil dari SharedPreferences (cache
      // lokal), tapi ChatDetailScreen nggak pernah nulis apapun ke
      // cache itu -- semua pesan cuma disimpen/dibaca dari Supabase.
      // Jadi cache-nya selalu kosong dan user yang udah pernah chat
      // nggak pernah muncul di daftar. Sekarang diambil langsung
      // dari 'messages': satu query buat semua pesan pribadi milik
      // user ini di room ini, lalu dikelompokkan per lawan bicara
      // dan diambil pesan terakhirnya saja.
      // ============================================================
      final myMessages = await supabase
          .from('messages')
          .select()
          .eq('room_id', roomId)
          .or('sender_id.eq.${user.id},receiver_id.eq.${user.id}')
          .order('created_at', ascending: true);

      // Map id_lawan_bicara -> pesan terakhir. Karena diurutkan
      // ascending, setiap overwrite otomatis jadi yang paling baru.
      final lastMessageByOtherId = <String, Map<String, dynamic>>{};
      for (final msg in List<Map<String, dynamic>>.from(myMessages)) {
        final senderId = msg['sender_id'] as String?;
        final receiverId = msg['receiver_id'] as String?;
        final otherId = senderId == user.id ? receiverId : senderId;
        if (otherId == null) continue;
        lastMessageByOtherId[otherId] = msg;
      }

      final conversations = <Map<String, dynamic>>[];
      for (final member in otherMembers) {
        final otherId = member['id_user'] as String;
        final lastMsg = lastMessageByOtherId[otherId];
        if (lastMsg == null) continue;

        conversations.add({
          'member': member,
          'last_text': (() {
            final raw = lastMsg['text'] as String? ?? '';
            final media = ChatMediaCodec.decode(raw);
            return media == null
                ? raw
                : ChatMediaCodec.notificationLabel(media);
          })(),
          'last_time': lastMsg['created_at'] as String? ?? '',
          'is_me': lastMsg['sender_id'] == user.id,
        });
      }

      conversations.sort(
        (a, b) =>
            (b['last_time'] as String).compareTo(a['last_time'] as String),
      );

      if (mounted) {
        setState(() {
          _hasRoom = true;
          _parentInRoom = parentInRoom;
          _roomId = roomId;
          _roomName = room?['nama_room'] as String? ?? 'chat.room'.tr();
          _roomPhotoUrl = room?['photo_url'] as String?;
          _roomCode = room?['kode'] as String?;
          _roomFeatures = List<String>.from(room?['features'] ?? []);
          _members = otherMembers;
          _memberNames = memberNames;
          _memberCount = memberCount;
          _conversations = conversations;
          _isLoading = false;
          _memberPhotos = memberPhotos;
        });
      }
    } catch (e) {
      debugPrint('Gagal load data chat: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _goToGroupChat() {
    if (!_hasRoom) return;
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
  }

  void _goToChatWith(Map<String, dynamic> member) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatDetailScreen(
          roomId: _roomId,
          otherUserId: member['id_user'],
          otherUserName: member['nama'] as String? ?? 'unknown_user'.tr(),
          // Foto member ikut dikirim ke ChatDetailScreen, biar
          // avatar di header halaman chat pribadi ikut muncul.
          otherUserPhoto: member['photo_url'] as String?,
        ),
      ),
    );
    _loadData();
  }

  bool get _isParent => _parentInRoom;

  Future<void> _handleRoomAction() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const SignInScreen()),
      );
      _loadData();
      return;
    }
    final parent = _roomId == null
        ? (await supabase
                  .from('parents')
                  .select('id_user')
                  .eq('id_user', user.id)
                  .limit(1))
              .isNotEmpty
        : await OnePlaceSession.isParent(_roomId, user.id);
    _parentInRoom = parent;
    if (parent) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CreateRoomScreen()),
      );
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const JoinRoomScreen()),
      );
    }
    _loadData();
  }

  String _formatTime(String createdAt) {
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(dt.year, dt.month, dt.day);
    if (today == msgDay) {
      return DateFormat.jm(context.locale.languageCode).format(dt);
    }
    return DateFormat.yMd(context.locale.languageCode).format(dt);
  }

  // Avatar bulat kecil buat member: pakai foto kalau ada,
  // fallback ke inisial huruf kalau nggak ada/null.
  Widget _memberAvatar(String? photoUrl, String initial) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: AppColors.teal,
        shape: BoxShape.circle,
        image: (photoUrl != null && photoUrl.isNotEmpty)
            ? DecorationImage(image: NetworkImage(photoUrl), fit: BoxFit.cover)
            : null,
      ),
      alignment: Alignment.center,
      child: (photoUrl != null && photoUrl.isNotEmpty)
          ? null
          : Text(
              initial,
              style: GoogleFonts.kanit(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: cream,
        body: Center(child: CircularProgressIndicator(color: brown)),
      );
    }

    return Scaffold(
      backgroundColor: cream,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'app_name'.tr(),
                        style: GoogleFonts.kanit(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: brown,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.notifications_none_rounded,
                          size: 20,
                          color: brown,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'my_room'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 95,
                    child: !_hasRoom
                        ? Row(
                            children: [
                              GestureDetector(
                                onTap: _handleRoomAction,
                                child: Column(
                                  children: [
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color: brown,
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.add_rounded,
                                        size: 26,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    SizedBox(
                                      width: 70,
                                      child: Text(
                                        _isParent
                                            ? 'create_room_multiline'.tr()
                                            : 'join_room_multiline'.tr(),
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        style: GoogleFonts.kanit(
                                          fontSize: 9,
                                          color: Colors.black87,
                                          fontWeight: FontWeight.w500,
                                          height: 1.1,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              GestureDetector(
                                onTap: _goToGroupChat,
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: Column(
                                    children: [
                                      Container(
                                        width: 52,
                                        height: 52,
                                        decoration: BoxDecoration(
                                          color: brown,
                                          shape: BoxShape.circle,
                                          image: _roomPhotoUrl != null
                                              ? DecorationImage(
                                                  image: NetworkImage(
                                                    _roomPhotoUrl!,
                                                  ),
                                                  fit: BoxFit.cover,
                                                )
                                              : null,
                                        ),
                                        child: _roomPhotoUrl == null
                                            ? Icon(
                                                Icons.house_rounded,
                                                color: Colors.white,
                                                size: 24,
                                              )
                                            : null,
                                      ),
                                      const SizedBox(height: 6),
                                      SizedBox(
                                        width: 70,
                                        child: Text(
                                          _roomName,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.kanit(
                                            fontSize: 10,
                                            color: Colors.black87,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              ..._members.map((member) {
                                final name =
                                    member['nama'] as String? ??
                                    'unknown_user'.tr();
                                final initial = name.isNotEmpty
                                    ? name[0].toUpperCase()
                                    : '?';
                                final photoUrl = member['photo_url'] as String?;
                                return GestureDetector(
                                  onTap: () => _goToChatWith(member),
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 12),
                                    child: Column(
                                      children: [
                                        _memberAvatar(photoUrl, initial),
                                        const SizedBox(height: 6),
                                        SizedBox(
                                          width: 70,
                                          child: Text(
                                            name,
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: GoogleFonts.kanit(
                                              fontSize: 10,
                                              color: Colors.black87,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(32),
                    topRight: Radius.circular(32),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 12,
                      offset: Offset(0, -4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'chat'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Expanded(
                      child: !_hasRoom
                          ? Center(
                              child: Text(
                                'create_or_join_room_first'.tr(),
                                textAlign: TextAlign.center,
                                style: GoogleFonts.kanit(
                                  fontSize: 12,
                                  color: Colors.black45,
                                ),
                              ),
                            )
                          : ListView(
                              children: [
                                GestureDetector(
                                  onTap: _goToGroupChat,
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    margin: const EdgeInsets.only(bottom: 12),
                                    decoration: BoxDecoration(
                                      color: brown,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 42,
                                          height: 42,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Colors.white24,
                                            image: _roomPhotoUrl != null
                                                ? DecorationImage(
                                                    image: NetworkImage(
                                                      _roomPhotoUrl!,
                                                    ),
                                                    fit: BoxFit.cover,
                                                  )
                                                : null,
                                          ),
                                          child: _roomPhotoUrl == null
                                              ? Icon(
                                                  Icons.house_rounded,
                                                  color: Colors.white,
                                                  size: 20,
                                                )
                                              : null,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'chat.group_title'.tr(
                                                  namedArgs: {
                                                    'name': _roomName,
                                                  },
                                                ),
                                                style: GoogleFonts.kanit(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                'group_members_count'.tr(
                                                  namedArgs: {
                                                    'count': '$_memberCount',
                                                  },
                                                ),
                                                style: GoogleFonts.kanit(
                                                  fontSize: 11,
                                                  color: Colors.white70,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          color: Colors.white70,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_conversations.isEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 24),
                                    child: Center(
                                      child: Text(
                                        'chat.no_private_chats'.tr(),
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.kanit(
                                          fontSize: 12,
                                          color: Colors.black45,
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  ..._conversations.map((convo) {
                                    final member =
                                        convo['member'] as Map<String, dynamic>;
                                    final name =
                                        member['nama'] as String? ??
                                        'unknown_user'.tr();
                                    final photoUrl =
                                        member['photo_url'] as String?;
                                    final initial = name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : '?';
                                    final lastText =
                                        convo['last_text'] as String;
                                    final lastTime =
                                        convo['last_time'] as String;
                                    final isMe = convo['is_me'] as bool;

                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: GestureDetector(
                                        onTap: () => _goToChatWith(member),
                                        child: Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: offWhite,
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            border: Border.all(
                                              color: Colors.grey.shade100,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              SizedBox(
                                                width: 40,
                                                height: 40,
                                                child: _memberAvatar(
                                                  photoUrl,
                                                  initial,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      name,
                                                      style: GoogleFonts.kanit(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: Colors.black87,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            isMe
                                                                ? 'chat.you_message'.tr(
                                                                    namedArgs: {
                                                                      'text':
                                                                          lastText,
                                                                    },
                                                                  )
                                                                : lastText,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style:
                                                                GoogleFonts.kanit(
                                                                  fontSize: 12,
                                                                  color: Colors
                                                                      .black54,
                                                                ),
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Text(
                                                          _formatTime(lastTime),
                                                          style:
                                                              GoogleFonts.kanit(
                                                                fontSize: 10,
                                                                color: Colors
                                                                    .black45,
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
                                      ),
                                    );
                                  }),
                              ],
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
