import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chores_screen.dart';
import 'group_chat_screen.dart';
import 'location_screen.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  static const Color brown = Color(0xFF694A47);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);

  bool _isLoading = true;
  List<Map<String, dynamic>> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      final data = await Supabase.instance.client
          .from('notifications')
          .select()
          .eq('id_recipient', user.id)
          .order('created_at', ascending: false);

      if (mounted) {
        setState(() {
          _notifications = List<Map<String, dynamic>>.from(data);
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Gagal load notifikasi: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _markAllRead() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    try {
      await Supabase.instance.client
          .from('notifications')
          .update({'is_read': true})
          .eq('id_recipient', user.id)
          .eq('is_read', false);
      _loadNotifications();
    } catch (e) {
      debugPrint('Gagal tandai semua dibaca: $e');
    }
  }

  Future<void> _handleTap(Map<String, dynamic> notif) async {
    final id = notif['id_notification'] as String;
    final type = notif['type'] as String? ?? '';
    final roomId = notif['id_room'];
    final meta = notif['meta'] as Map<String, dynamic>? ?? {};

    if (notif['is_read'] != true) {
      Supabase.instance.client
          .from('notifications')
          .update({'is_read': true})
          .eq('id_notification', id)
          .then((_) => _loadNotifications());
    }

    if (!mounted || roomId == null) return;

    switch (type) {
      case 'chores':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChoresScreen(roomId: roomId)),
        );
        break;

      case 'chat_group':
        final rawNames = meta['memberNames'] as Map<String, dynamic>? ?? {};
        final rawPhotos = meta['memberPhotos'] as Map<String, dynamic>? ?? {};
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GroupChatScreen(
              roomId: roomId,
              roomName: meta['roomName'] as String? ?? 'Room',
              roomPhotoUrl: meta['roomPhotoUrl'] as String?,
              memberNames: rawNames.map((k, v) => MapEntry(k, v.toString())),
              memberPhotos: rawPhotos.map((k, v) => MapEntry(k, v as String?)),
            ),
          ),
        );
        break;

      case 'emergency':
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => LocationScreen(roomId: roomId)),
        );
        break;
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'chores':
        return Icons.checklist_rounded;
      case 'chat_group':
        return Icons.chat_bubble_rounded;
      case 'emergency':
        return Icons.warning_amber_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _colorFor(String type) {
    switch (type) {
      case 'emergency':
        return Colors.redAccent;
      case 'chat_group':
        return Colors.blueAccent;
      default:
        return brown;
    }
  }

  String _timeAgo(String? createdAt) {
    if (createdAt == null) return '';
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);

    if (diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: offWhite,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
            decoration: const BoxDecoration(
              color: cream,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(26),
                bottomRight: Radius.circular(26),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: const BoxDecoration(color: brown, shape: BoxShape.circle),
                      child: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 18),
                    ),
                  ),
                  Text(
                    'Notifikasi',
                    style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.black87),
                  ),
                  const SizedBox(width: 30),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onTap: _markAllRead,
                child: Text(
                  'Tandai dibaca',
                  style: GoogleFonts.kanit(fontSize: 11, fontWeight: FontWeight.w600, color: brown),
                ),
              ),
            ),
          ),
          Expanded(
            child: _notifications.isEmpty
                ? Center(
                    child: Text(
                      'Belum ada notifikasi',
                      style: GoogleFonts.kanit(fontSize: 12, color: Colors.black45),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _notifications.length,
                    itemBuilder: (context, index) {
                      final notif = _notifications[index];
                      final isRead = notif['is_read'] == true;
                      final type = notif['type'] as String? ?? '';

                      return GestureDetector(
                        onTap: () => _handleTap(notif),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isRead ? Colors.white : cream.withOpacity(0.5),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade100),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: _colorFor(type).withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(_iconFor(type), size: 18, color: _colorFor(type)),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      notif['title'] as String? ?? '',
                                      style: GoogleFonts.kanit(
                                        fontSize: 12,
                                        fontWeight: isRead ? FontWeight.w500 : FontWeight.w700,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    if ((notif['body'] as String?)?.isNotEmpty == true) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        notif['body'] as String,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.kanit(fontSize: 10.5, color: Colors.black54),
                                      ),
                                    ],
                                    const SizedBox(height: 4),
                                    Text(
                                      _timeAgo(notif['created_at'] as String?),
                                      style: GoogleFonts.kanit(fontSize: 9, color: Colors.black38),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isRead)
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(top: 2),
                                  decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}