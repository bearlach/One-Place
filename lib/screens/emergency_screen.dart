import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _HasilNotifikasiDarurat { terkirim, tanpaPenerima }

class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key, required this.roomId});

  final dynamic roomId;

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  static Color get cream => AppColors.offWhite;

  bool _isSending = false;
  String? _lastStatus;
  bool _statusError = false;
  bool _statusWarning = false;

  Color get _statusColor {
    if (_statusError) return Colors.red.shade700;
    if (_statusWarning) return Colors.orange.shade800;
    return Colors.green.shade700;
  }

  Color get _statusBackgroundColor {
    if (_statusError) return Colors.red.shade50;
    if (_statusWarning) return Colors.orange.shade50;
    return Colors.green.shade50;
  }

  String get _myName {
    final user = Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['name'] as String?;
    return (name != null && name.isNotEmpty) ? name : 'Anak';
  }

  void _tampilkanPesan(String pesan) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  Future<Position?> _getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('emergency.gps_disabled'.tr())));
      }
      return null;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('emergency.permission_denied'.tr())),
          );
        }
        return null;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('emergency.permission_blocked'.tr())),
        );
      }
      return null;
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  Future<_HasilNotifikasiDarurat> _notifyOtherMembers(
    String? locationText,
  ) async {
    final supabase = Supabase.instance.client;
    final myId = supabase.auth.currentUser!.id;

    final results = await Future.wait([
      supabase.from('parents').select('id_user').eq('id_room', widget.roomId),
      supabase.from('child').select('id_user').eq('id_room', widget.roomId),
    ]);

    final recipientIds = results
        .expand(
          (rows) => List<Map<String, dynamic>>.from(
            rows,
          ).map((row) => row['id_user']?.toString()),
        )
        .whereType<String>()
        .where((id) => id.isNotEmpty && id != myId)
        .toSet()
        .toList();

    if (recipientIds.isEmpty) {
      return _HasilNotifikasiDarurat.tanpaPenerima;
    }

    final notifRows = recipientIds
        .map(
          (recipientId) => {
            'id_room': widget.roomId,
            'id_recipient': recipientId,
            'id_sender': myId,
            'type': 'emergency',
            'title': '🚨 Sinyal Darurat',
            'body': '$_myName menekan tombol darurat!',
            'meta': {
              'location': locationText,
              'kind': 'emergency',
              'params': {'sender_name': _myName},
            },
          },
        )
        .toList();

    await supabase.from('notifications').insert(notifRows);
    return _HasilNotifikasiDarurat.terkirim;
  }

  Future<void> _sendEmergencyAlert() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || widget.roomId == null) return;

    setState(() {
      _isSending = true;
      _lastStatus = null;
      _statusError = false;
      _statusWarning = false;
    });

    try {
      final position = await _getCurrentLocation();

      String? locationText;
      if (position != null) {
        final lat = position.latitude;
        final lng = position.longitude;
        locationText = 'https://maps.google.com/?q=$lat,$lng';

        await Supabase.instance.client.from('tombol_darurat').upsert({
          'id_user': user.id,
          'location': '$lat,$lng',
        });
      }

      // Alert ke Group Chat
      final chatText = locationText != null
          ? '🚨 $_myName menekan TOMBOL DARURAT!\nLokasi: $locationText'
          : '🚨 $_myName menekan TOMBOL DARURAT!';
      await Supabase.instance.client.from('messages').insert({
        'room_id': widget.roomId,
        'sender_id': user.id,
        'receiver_id': null,
        'text': chatText,
      });

      _HasilNotifikasiDarurat hasil;
      try {
        hasil = await _notifyOtherMembers(locationText);
      } catch (e) {
        debugPrint('Gagal mengirim notifikasi darurat: $e');
        if (!mounted) return;
        final pesan = 'emergency.notification_failed'.tr();
        setState(() {
          _isSending = false;
          _statusError = true;
          _statusWarning = false;
          _lastStatus = pesan;
        });
        _tampilkanPesan(pesan);
        return;
      }

      if (!mounted) return;

      if (hasil == _HasilNotifikasiDarurat.tanpaPenerima) {
        final pesan = 'emergency.no_recipients'.tr();
        setState(() {
          _isSending = false;
          _statusError = false;
          _statusWarning = true;
          _lastStatus = pesan;
        });
        _tampilkanPesan(pesan);
        return;
      }

      setState(() {
        _isSending = false;
        _statusError = false;
        _statusWarning = false;
        _lastStatus = position != null
            ? 'emergency.sent_with_location'.tr()
            : 'emergency.sent_without_location'.tr();
      });
    } catch (e) {
      debugPrint('Gagal mengirim sinyal darurat: $e');
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _statusError = true;
        _statusWarning = false;
        _lastStatus = 'emergency.send_failed'.tr();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
      appBar: AppBar(
        backgroundColor: cream,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        title: Text(
          'emergency.title'.tr(),
          style: GoogleFonts.kanit(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: _isSending ? null : _sendEmergencyAlert,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    color: _isSending ? Colors.grey.shade400 : Colors.redAccent,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.redAccent.withValues(alpha: 0.3),
                        blurRadius: 16,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: _isSending
                      ? const Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      : const Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.white,
                          size: 52,
                        ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                _isSending
                    ? 'emergency.sending'.tr()
                    : 'emergency.instruction'.tr(),
                textAlign: TextAlign.center,
                style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54),
              ),
              if (_lastStatus != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _statusBackgroundColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _lastStatus!,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.kanit(fontSize: 11, color: _statusColor),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
