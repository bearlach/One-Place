import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class EmergencyScreen extends StatefulWidget {
  const EmergencyScreen({super.key, required this.roomId});

  final dynamic roomId;

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  static const Color brown = Color(0xFF694A47);
  static const Color cream = Color(0xFFF9F7F7);

  bool _isSending = false;
  String? _lastStatus;

  String get _myName {
    final user = Supabase.instance.client.auth.currentUser;
    final name = user?.userMetadata?['name'] as String?;
    return (name != null && name.isNotEmpty) ? name : 'Anak';
  }

  Future<Position?> _getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nyalakan dulu GPS/Location Service di HP kamu')),
        );
      }
      return null;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Izin lokasi ditolak')),
          );
        }
        return null;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Izin lokasi diblokir permanen. Aktifkan lewat Settings HP.'),
          ),
        );
      }
      return null;
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  // ============================================================
  // Kirim notifikasi ke semua ORANG TUA di room ini
  // ============================================================
  Future<void> _notifyParents(String locationText) async {
    try {
      final supabase = Supabase.instance.client;
      final myId = supabase.auth.currentUser!.id;

      final parentsRows = await supabase
          .from('parents')
          .select('id_user')
          .eq('id_room', widget.roomId);

      final parentIds = List<Map<String, dynamic>>.from(parentsRows)
          .map((row) => row['id_user'].toString())
          .toList();

      if (parentIds.isEmpty) return;

      final notifRows = parentIds.map((parentId) => {
            'id_room': widget.roomId,
            'id_recipient': parentId,
            'id_sender': myId,
            'type': 'emergency',
            'title': '🚨 Sinyal Darurat',
            'body': '$_myName menekan tombol darurat!',
            'meta': {'location': locationText},
          }).toList();

      await supabase.from('notifications').insert(notifRows);
    } catch (e) {
      debugPrint('Gagal kirim notifikasi darurat: $e');
    }
  }

  Future<void> _sendEmergencyAlert() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || widget.roomId == null) return;

    setState(() {
      _isSending = true;
      _lastStatus = null;
    });

    try {
      final position = await _getCurrentLocation();

      String locationText = 'Lokasi tidak tersedia';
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
      await Supabase.instance.client.from('messages').insert({
        'room_id': widget.roomId,
        'sender_id': user.id,
        'receiver_id': null,
        'text': '🚨 $_myName menekan TOMBOL DARURAT!\nLokasi: $locationText',
      });

      // Notifikasi ke semua orang tua
      await _notifyParents(locationText);

      if (!mounted) return;
      setState(() {
        _isSending = false;
        _lastStatus = position != null
            ? 'Sinyal darurat & lokasi berhasil dikirim ke keluarga'
            : 'Sinyal darurat dikirim (tanpa lokasi)';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _lastStatus = 'Gagal mengirim sinyal darurat: $e';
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
          'Tombol Darurat',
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
                        color: Colors.redAccent.withOpacity(0.3),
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
                    ? 'Mengirim sinyal & lokasi...'
                    : 'Tekan tombol untuk kirim sinyal darurat\nbeserta lokasimu ke keluarga',
                textAlign: TextAlign.center,
                style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54),
              ),
              if (_lastStatus != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: _lastStatus!.startsWith('Gagal')
                        ? Colors.red.shade50
                        : Colors.green.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _lastStatus!,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.kanit(
                      fontSize: 11,
                      color: _lastStatus!.startsWith('Gagal')
                          ? Colors.red.shade700
                          : Colors.green.shade700,
                    ),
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