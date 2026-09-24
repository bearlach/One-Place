import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class LocationScreen extends StatefulWidget {
  const LocationScreen({super.key, required this.roomId});

  final dynamic roomId;

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  static const Color brown = Color(0xFF694A47);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);

  bool _isLoading = true;
  String? _errorMessage;

  final MapController _mapController = MapController();
  Position? _myPosition;
  String? _myUserId;
  String? _myTable; // 'parents' atau 'child'

  List<Map<String, dynamic>> _familyMembers = [];
  Map<String, dynamic>? _selectedMember;
  int _selectedIndex = 0;
  final PageController _pageController = PageController(viewportFraction: 1);

  Timer? _refreshTimer;
  Position? _lastSavedPosition;
  DateTime? _lastSavedAt;

  @override
  void initState() {
    super.initState();
    _init();
    // Refresh posisi sendiri + posisi keluarga tiap 20 detik biar
    // kelihatan "live" selama halaman ini kebuka.
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      _updateMyLocation();
      _loadFamilyMembers();
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final supabase = Supabase.instance.client;
    final user = supabase.auth.currentUser;
    if (user == null) return;

    _myUserId = user.id;
    final role = user.userMetadata?['role'] as String? ?? 'child';
    _myTable = role == 'child' ? 'child' : 'parents';

    final hasPermission = await _ensureLocationPermission();
    if (!hasPermission) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Izin lokasi ditolak. Nyalain izin lokasi di browser/HP kamu.';
          _isLoading = false;
        });
      }
      return;
    }

    await _updateMyLocation();
    await _loadFamilyMembers();

    if (mounted) setState(() => _isLoading = false);
  }

  Future<bool> _ensureLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return false;
    }
    if (permission == LocationPermission.deniedForever) return false;

    return true;
  }

  Future<void> _updateMyLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      if (mounted) setState(() => _myPosition = position);

      await Supabase.instance.client.from(_myTable!).update({
        'latitude': position.latitude,
        'longitude': position.longitude,
        'location_update_at': DateTime.now().toIso8601String(),
      }).eq('id_user', _myUserId!);

      final now = DateTime.now();
      final moved = _lastSavedPosition == null ||
          Geolocator.distanceBetween(
                _lastSavedPosition!.latitude,
                _lastSavedPosition!.longitude,
                position.latitude,
                position.longitude,
              ) > 30;
      final oldEnough = _lastSavedAt == null ||
          now.difference(_lastSavedAt!).inMinutes >= 5;

      if (moved || oldEnough) {
        await Supabase.instance.client.from('location').insert({
          'id_user': _myUserId,
          'id_room': widget.roomId,
          'latitude': position.latitude,
          'longitude': position.longitude,
        });
        _lastSavedPosition = position;
        _lastSavedAt = now;
      }
    } catch (e) {
      debugPrint('Gagal update lokasi: $e');
    }
  }

  Future<void> _loadFamilyMembers() async {
    try {
      final supabase = Supabase.instance.client;

      final parents = await supabase
          .from('parents')
          .select('id_user, nama, latitude, longitude, location_update_at, photo_url')
          .eq('id_room', widget.roomId);

      final children = await supabase
          .from('child')
          .select('id_user, nama, latitude, longitude, location_update_at, photo_url')
          .eq('id_room', widget.roomId);

      final allMembers = [
        ...List<Map<String, dynamic>>.from(parents),
        ...List<Map<String, dynamic>>.from(children),
      ];

      final userIds = allMembers.map((m) => m['id_user'] as String).toList();
      Map<String, String?> pakaianByUserId = {};

      if (userIds.isNotEmpty) {
        final karakterRows = await supabase
            .from('karakter')
            .select('id_user, pakaian')
            .inFilter('id_user', userIds);

        for (final row in List<Map<String, dynamic>>.from(karakterRows)) {
          pakaianByUserId[row['id_user'] as String] = row['pakaian'] as String?;
        }
      }

      // Gabungkan pakaian ke tiap member, biar gampang dipakai pas render.
      for (final member in allMembers) {
        member['pakaian'] = pakaianByUserId[member['id_user']];
      }

      if (mounted) {
        setState(() {
          _familyMembers = allMembers;
          if (_selectedMember == null && allMembers.isNotEmpty) {
            final initialIndex = allMembers.indexWhere((m) => m['id_user'] != _myUserId);
            _selectedIndex = initialIndex != -1 ? initialIndex : 0;
            _selectedMember = allMembers[_selectedIndex];
          } else if (_selectedMember != null) {
            // Cari ulang index-nya, siapa tau urutan list berubah
            // setelah refresh.
            final newIndex = allMembers.indexWhere(
              (m) => m['id_user'] == _selectedMember!['id_user'],
            );
            if (newIndex != -1) {
              _selectedIndex = newIndex;
              _selectedMember = allMembers[newIndex];
            }
          }
        });

        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_pageController.hasClients) {
            _pageController.jumpToPage(_selectedIndex);
          }
        });
      }
    } catch (e) {
      debugPrint('Gagal load family members: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal load lokasi keluarga: $e')),
        );
      }
    }
  }

  // ============================================================
  // Tentuin URL gambar yang mau ditampilin buat satu member:
  // 1) karakter (kolom 'pakaian' di tabel karakter) kalau ada isinya
  // 2) kalau nggak ada, fallback ke photo_url (foto profil)
  // 3) kalau dua-duanya kosong, return null -> nanti UI fallback
  //    ke inisial huruf nama.
  // ============================================================
  String? _avatarUrlFor(Map<String, dynamic> member) {
    final pakaian = member['pakaian'] as String?;
    if (pakaian != null && pakaian.trim().isNotEmpty) return pakaian;

    final photoUrl = member['photo_url'] as String?;
    if (photoUrl != null && photoUrl.trim().isNotEmpty) return photoUrl;

    return null;
  }

  double? _distanceToMe(Map<String, dynamic> member) {
    final lat = member['latitude'] as num?;
    final lng = member['longitude'] as num?;
    if (lat == null || lng == null || _myPosition == null) return null;

    return Geolocator.distanceBetween(
      _myPosition!.latitude,
      _myPosition!.longitude,
      lat.toDouble(),
      lng.toDouble(),
    );
  }

  String _formatDistance(double? meters) {
    if (meters == null) return '-';
    if (meters < 1000) return '${meters.round()}m Away';
    return '${(meters / 1000).toStringAsFixed(1)}km Away';
  }

  String _formatUpdatedAt(String? isoString) {
    if (isoString == null) return '-';
    final dt = DateTime.tryParse(isoString);
    if (dt == null) return '-';
    final local = dt.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  void _selectMemberAt(int index) {
    if (index < 0 || index >= _familyMembers.length) return;
    setState(() {
      _selectedIndex = index;
      _selectedMember = _familyMembers[index];
    });
    if (_pageController.hasClients) {
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
    final lat = _familyMembers[index]['latitude'] as num?;
    final lng = _familyMembers[index]['longitude'] as num?;
    if (lat != null && lng != null) {
      _mapController.move(LatLng(lat.toDouble(), lng.toDouble()), _mapController.camera.zoom);
    }
  }

  // ============================================================
  // Marker di peta -- avatar-nya sekarang:
  // 1) karakter (dari tabel 'karakter') kalau user udah punya
  // 2) fallback ke photo_url (foto profil) kalau belum
  // 3) fallback terakhir ke ikon person generik
  // ============================================================
  List<Marker> _buildMarkers() {
    final markers = <Marker>[];

    for (final member in _familyMembers) {
      final lat = member['latitude'] as num?;
      final lng = member['longitude'] as num?;
      if (lat == null || lng == null) continue;

      final isMe = member['id_user'] == _myUserId;
      final name = member['nama'] as String? ?? '?';
      final memberIndex = _familyMembers.indexOf(member);
      final avatarUrl = _avatarUrlFor(member);

      markers.add(
        Marker(
          point: LatLng(lat.toDouble(), lng.toDouble()),
          width: 60,
          height: 66,
          child: GestureDetector(
            onTap: () => _selectMemberAt(memberIndex),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isMe ? Colors.blueAccent : brown,
                      width: 2.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: avatarUrl != null
                        ? Image.network(
                            avatarUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Container(
                              color: isMe ? Colors.blueAccent : brown,
                              alignment: Alignment.center,
                              child: const Icon(Icons.person_rounded, size: 16, color: Colors.white),
                            ),
                          )
                        : Container(
                            color: isMe ? Colors.blueAccent : brown,
                            alignment: Alignment.center,
                            child: const Icon(Icons.person_rounded, size: 16, color: Colors.white),
                          ),
                  ),
                ),
                Container(
                  margin: const EdgeInsets.only(top: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 3),
                    ],
                  ),
                  child: Text(
                    name,
                    style: GoogleFonts.kanit(fontSize: 9, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_errorMessage != null) {
      return Scaffold(
        backgroundColor: offWhite,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.location_off_rounded, size: 48, color: brown),
                const SizedBox(height: 12),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () {
                    setState(() {
                      _isLoading = true;
                      _errorMessage = null;
                    });
                    _init();
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: brown),
                  child: Text('Coba Lagi', style: GoogleFonts.kanit(color: Colors.white)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final initialCenter = _myPosition != null
        ? LatLng(_myPosition!.latitude, _myPosition!.longitude)
        : const LatLng(0, 0);

    return Scaffold(
      backgroundColor: offWhite,
      body: Stack(
        children: [
          // PETA OPENSTREETMAP (gratis, tanpa API key)
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: initialCenter,
              initialZoom: 15,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.mobile_dua',
              ),
              MarkerLayer(markers: _buildMarkers()),
            ],
          ),

          // HEADER
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
              decoration: const BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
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
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(color: brown, shape: BoxShape.circle),
                        child: const Icon(Icons.chevron_left_rounded, color: Colors.white, size: 20),
                      ),
                    ),
                    Text(
                      'Location',
                      style: GoogleFonts.kanit(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black87),
                    ),
                    GestureDetector(
                      onTap: () {
                        _updateMyLocation();
                        _loadFamilyMembers();
                      },
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                        child: const Icon(Icons.refresh_rounded, size: 18, color: brown),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // BOTTOM CARD - Info anggota keluarga, bisa digeser (swipe)
          // atau ditap tombol panah buat pindah antar anggota.
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(32),
                  topRight: Radius.circular(32),
                ),
                boxShadow: [
                  BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -5)),
                ],
              ),
              child: SafeArea(
                top: false,
                child: _familyMembers.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          'Belum ada data lokasi anggota keluarga',
                          style: GoogleFonts.kanit(fontSize: 12, color: Colors.grey),
                        ),
                      )
                    : Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            height: 128,
                            child: PageView.builder(
                              controller: _pageController,
                              itemCount: _familyMembers.length,
                              onPageChanged: (index) {
                                setState(() {
                                  _selectedIndex = index;
                                  _selectedMember = _familyMembers[index];
                                });
                                final lat = _familyMembers[index]['latitude'] as num?;
                                final lng = _familyMembers[index]['longitude'] as num?;
                                if (lat != null && lng != null) {
                                  _mapController.move(
                                    LatLng(lat.toDouble(), lng.toDouble()),
                                    _mapController.camera.zoom,
                                  );
                                }
                              },
                              itemBuilder: (context, index) => Padding(
                                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                                child: _buildMemberCard(_familyMembers[index]),
                              ),
                            ),
                          ),
                          // Tombol panah kiri
                          if (_familyMembers.length > 1 && _selectedIndex > 0)
                            Positioned(
                              left: 4,
                              child: GestureDetector(
                                onTap: () => _selectMemberAt(_selectedIndex - 1),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 6),
                                    ],
                                  ),
                                  child: const Icon(Icons.chevron_left_rounded, color: brown, size: 20),
                                ),
                              ),
                            ),
                          // Tombol panah kanan
                          if (_familyMembers.length > 1 && _selectedIndex < _familyMembers.length - 1)
                            Positioned(
                              right: 4,
                              child: GestureDetector(
                                onTap: () => _selectMemberAt(_selectedIndex + 1),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(color: Colors.black.withOpacity(0.15), blurRadius: 6),
                                    ],
                                  ),
                                  child: const Icon(Icons.chevron_right_rounded, color: brown, size: 20),
                                ),
                              ),
                            ),
                          // Titik indikator (dots) di bawah card
                          if (_familyMembers.length > 1)
                            Positioned(
                              bottom: 2,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: List.generate(_familyMembers.length, (index) {
                                  final isActive = index == _selectedIndex;
                                  return Container(
                                    margin: const EdgeInsets.symmetric(horizontal: 2),
                                    width: isActive ? 14 : 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      color: isActive ? brown : Colors.grey[300],
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  );
                                }),
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Card info anggota di bawah -- avatar-nya sekarang:
  // 1) karakter (dari tabel 'karakter') kalau user udah punya
  // 2) fallback ke photo_url (foto profil) kalau belum
  // 3) fallback terakhir ke inisial huruf nama
  // ============================================================
  Widget _buildMemberCard(Map<String, dynamic> member) {
    final name = member['nama'] as String? ?? 'Family Member';
    final distance = _distanceToMe(member);
    final updatedAt = member['location_update_at'] as String?;
    final avatarUrl = _avatarUrlFor(member);

    return Row(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.grey[200],
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.1), blurRadius: 8, offset: const Offset(0, 2)),
            ],
          ),
          child: ClipOval(
            child: avatarUrl != null
                ? Image.network(
                    avatarUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Center(
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: GoogleFonts.kanit(fontSize: 24, fontWeight: FontWeight.w700, color: brown),
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      name.isNotEmpty ? name[0].toUpperCase() : '?',
                      style: GoogleFonts.kanit(fontSize: 24, fontWeight: FontWeight.w700, color: brown),
                    ),
                  ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: Colors.green[50], borderRadius: BorderRadius.circular(6)),
                    child: Icon(Icons.wifi_tethering_rounded, size: 14, color: Colors.green[700]),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Live',
                    style: GoogleFonts.kanit(fontSize: 11, color: Colors.green[700], fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                name,
                style: GoogleFonts.kanit(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Row(
                    children: [
                      Icon(Icons.access_time_rounded, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 4),
                      Text(
                        _formatUpdatedAt(updatedAt),
                        style: GoogleFonts.kanit(fontSize: 11, color: Colors.grey[700]),
                      ),
                    ],
                  ),
                  const SizedBox(width: 24),
                  Row(
                    children: [
                      Icon(Icons.location_on_rounded, size: 16, color: Colors.grey[600]),
                      const SizedBox(width: 4),
                      Text(
                        _formatDistance(distance),
                        style: GoogleFonts.kanit(fontSize: 11, color: Colors.grey[700], fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}