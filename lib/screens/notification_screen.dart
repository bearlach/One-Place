import 'dart:async';

import 'dart:convert';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../services/push_notification_service.dart';
import '../theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_detail_screen.dart';
import 'todo_screen.dart';
import 'group_chat_screen.dart';
import 'location_screen.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  static Color get brown => AppColors.brown;
  static Color get cream => AppColors.cream;
  static Color get offWhite => AppColors.offWhite;

  bool _isLoading = true;
  List<Map<String, dynamic>> _notifications = [];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
    PushNotificationService.notificationsChanged.addListener(
      _refreshNotifications,
    );
  }

  @override
  void dispose() {
    PushNotificationService.notificationsChanged.removeListener(
      _refreshNotifications,
    );
    super.dispose();
  }

  void _refreshNotifications() {
    // Gunakan debounce untuk mencegah panggilan berlebih
    _refreshTimer?.cancel();
    _refreshTimer = Timer(_debounceDuration, _loadNotifications);
  }

  Timer? _refreshTimer;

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

  // Debounce untuk mencegah rebuild berlebih saat notifikasi berubah
  static const Duration _debounceDuration = Duration(milliseconds: 300);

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
    final meta = _notificationMeta(notif);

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
          MaterialPageRoute(builder: (_) => TodoScreen(roomId: roomId)),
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

      case 'chat_private':
        final otherUserId = meta['otherUserId'] ?? notif['id_sender'];
        final otherUserName =
            meta['otherUserName']?.toString() ??
            (notif['title'] as String?) ??
            'unknown_user'.tr();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatDetailScreen(
              roomId: roomId,
              otherUserId: otherUserId,
              otherUserName: otherUserName,
              otherUserPhoto: meta['otherUserPhoto'] as String?,
            ),
          ),
        );
        break;
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'chores':
        return Icons.checklist_rounded;
      case 'chat_group':
      case 'chat_private':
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
      case 'chat_private':
        return Colors.blueAccent;
      default:
        return brown;
    }
  }

  Map<String, dynamic> _notificationMeta(Map<String, dynamic> notif) {
    final raw = notif['meta'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return const <String, dynamic>{};
  }

  Map<String, dynamic> _notificationParams(Map<String, dynamic> meta) {
    final raw = meta['params'];
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return const <String, dynamic>{};
  }

  String? _requiredText(Map<String, dynamic> values, String key) {
    final value = values[key];
    if (value == null) return null;
    final text = value.toString();
    return text.isEmpty ? null : text;
  }

  String? _chatMediaLabelKey(String media) {
    switch (media) {
      case 'voice':
        return 'notification.chat_media_voice';
      case 'photo':
        return 'notification.chat_media_photo';
      case 'video':
        return 'notification.chat_media_video';
      default:
        return null;
    }
  }

  ({String title, String? body}) _localizedNotification(
    Map<String, dynamic> notif,
  ) {
    final fallback = (
      title: notif['title'] as String? ?? '',
      body: notif['body'] as String?,
    );
    final meta = _notificationMeta(notif);
    final kind = _requiredText(meta, 'kind');
    if (kind == null) return fallback;

    final params = _notificationParams(meta);
    switch (kind) {
      case 'chore_new':
        final taskTitle = _requiredText(params, 'title');
        if (taskTitle == null) break;
        return (
          title: 'notification.chore_new_title'.tr(),
          body: 'notification.chore_new_body'.tr(
            namedArgs: {'title': taskTitle},
          ),
        );

      case 'emergency':
        final sender = _requiredText(params, 'sender_name');
        if (sender == null) break;
        final base = 'notification.emergency_body'.tr(
          namedArgs: {'sender_name': sender},
        );
        final location = _requiredText(meta, 'location');
        final body = location == null
            ? '$base\n${'notification.emergency_no_location'.tr()}'
            : '$base\n${'notification.emergency_location'.tr(namedArgs: {'location': location})}';
        return (title: 'notification.emergency_title'.tr(), body: body);

      case 'chat_group':
      case 'chat_private':
        final sender = _requiredText(params, 'sender_name');
        final media = _requiredText(params, 'media');
        if (sender == null || media == null) break;

        final String message;
        if (media == 'text') {
          final text = _requiredText(params, 'text');
          if (text == null) break;
          message = text;
        } else {
          final labelKey = _chatMediaLabelKey(media);
          if (labelKey == null) break;
          message = labelKey.tr();
        }

        final String title;
        final String bodyKey;
        if (kind == 'chat_group') {
          final roomName = _requiredText(meta, 'roomName');
          if (roomName == null) break;
          title = 'notification.chat_group_title'.tr(
            namedArgs: {'room_name': roomName},
          );
          bodyKey = 'notification.chat_group_body';
        } else {
          title = 'notification.chat_private_title'.tr(
            namedArgs: {'sender_name': sender},
          );
          bodyKey = 'notification.chat_private_body';
        }
        return (
          title: title,
          body: bodyKey.tr(
            namedArgs: {'sender_name': sender, 'message': message},
          ),
        );
    }
    return fallback;
  }

  String _timeAgo(String? createdAt) {
    if (createdAt == null) return '';
    final dt = DateTime.tryParse(createdAt)?.toLocal();
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);

    if (diff.inMinutes < 1) return 'notification.just_now'.tr();
    if (diff.inMinutes < 60) {
      return diff.inMinutes == 1
          ? 'notification.minute_ago'.tr(
              namedArgs: {'count': '${diff.inMinutes}'},
            )
          : 'notification.minutes_ago'.tr(
              namedArgs: {'count': '${diff.inMinutes}'},
            );
    }
    if (diff.inHours < 24) {
      return diff.inHours == 1
          ? 'notification.hour_ago'.tr(namedArgs: {'count': '${diff.inHours}'})
          : 'notification.hours_ago'.tr(
              namedArgs: {'count': '${diff.inHours}'},
            );
    }
    if (diff.inDays < 7) {
      return diff.inDays == 1
          ? 'notification.day_ago'.tr(namedArgs: {'count': '${diff.inDays}'})
          : 'notification.days_ago'.tr(namedArgs: {'count': '${diff.inDays}'});
    }
    return DateFormat.yMd(context.locale.languageCode).format(dt);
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
            decoration: BoxDecoration(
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
                      decoration: BoxDecoration(
                        color: brown,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                  Text(
                    'notification'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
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
                  'notification.mark_all_read'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: brown,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _notifications.isEmpty
                ? Center(
                    child: Text(
                      'notification.empty'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        color: Colors.black45,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _notifications.length,
                    itemBuilder: (context, index) {
                      final notif = _notifications[index];
                      final isRead = notif['is_read'] == true;
                      final type = notif['type'] as String? ?? '';
                      final content = _localizedNotification(notif);

                      return GestureDetector(
                        onTap: () => _handleTap(notif),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isRead
                                ? Colors.white
                                : cream.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: Colors.grey.shade100),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              GestureDetector(
                                onTap: () => _handleTap(notif),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: _colorFor(type).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    _iconFor(type),
                                    size: 18,
                                    color: _colorFor(type),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      content.title,
                                      style: GoogleFonts.kanit(
                                        fontSize: 12,
                                        fontWeight: isRead
                                            ? FontWeight.w500
                                            : FontWeight.w700,
                                        color: Colors.black87,
                                      ),
                                    ),
                                    if (content.body?.isNotEmpty == true) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        content.body!,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.kanit(
                                          fontSize: 10.5,
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 4),
                                    Text(
                                      _timeAgo(notif['created_at'] as String?),
                                      style: GoogleFonts.kanit(
                                        fontSize: 9,
                                        color: Colors.black38,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isRead)
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(top: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.redAccent,
                                    shape: BoxShape.circle,
                                  ),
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
