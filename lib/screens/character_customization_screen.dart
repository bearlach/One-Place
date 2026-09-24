import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'character_assets.dart';

/// ============================================================
/// Halaman Kustomisasi Karakter -- versi SEMENTARA.
///
/// Karakter yang ditampilkan MASIH STATIS (belum ada sistem ganti
/// baju/aksesoris beneran), TAPI beda per user: dari 3 gambar
/// karakter yang tersedia (_characterAssets), tiap user otomatis
/// dapet salah satunya, ditentukan dari id_user mereka sendiri --
/// jadi konsisten tiap dibuka (bukan acak tiap kali), tanpa perlu
/// nyimpen apa pun ke database dulu.
///
/// Panel kategori & grid item kostum tetap ditampilkan (biar user
/// tahu fitur ini bakal ada), tapi semua item dikunci -- ditandai
/// ikon gembok & tap tidak melakukan apa-apa selain kasih notice
/// "Segera Hadir".
///
/// Item yang UDAH punya gambar asli (lihat _itemAssetPaths di bawah)
/// bakal nampilin gambar itu di grid. Item yang belum punya gambar
/// tetap nampilin icon placeholder seperti sebelumnya -- jadi kamu
/// bisa nambahin gambar pelan-pelan per kategori tanpa harus siapin
/// semuanya sekaligus.
///
/// Nanti kalau sistem kostum beneran (per-layer image, simpan ke
/// Supabase) udah siap, tinggal:
///  1. Ganti `_characterAssetPath` jadi render karakter dinamis
///     (lihat versi layered sebelumnya).
///  2. Set `_isLocked = false` dan aktifkan `onTap` di grid item.
/// ============================================================
class CharacterCustomizationScreen extends StatelessWidget {
  const CharacterCustomizationScreen({super.key, required this.roomId});

  final dynamic roomId;

  // Semua kostum masih dikunci untuk sementara.
  static const bool _isLocked = true;

  /// Karakter user yang lagi login, diambil dari file bersama
  /// character_assets.dart (dipakai juga di LocationScreen).
  String get _characterAssetPath {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    return characterAssetForUser(userId);
  }

  static const Color brown = Color(0xFF694A47);
  static const Color teal = Color(0xFF96C1C5);
  static const Color cream = Color(0xFFFFF0D3);
  static const Color offWhite = Color(0xFFF9F7F7);

  static const List<Map<String, dynamic>> _categories = [
    {'icon': Icons.face_rounded, 'label': 'Face'},
    {'icon': Icons.home_rounded, 'label': 'Background'},
    {'icon': Icons.accessibility_new_rounded, 'label': 'Accessories'},
    {'icon': Icons.checkroom_rounded, 'label': 'Clothes'},
  ];

  static const List<List<String>> _subcategories = [
    ['Face', 'Hair', 'Eyes'],
    ['Room', 'Floor', 'Wall'],
    ['Hat', 'Glasses', 'Bag'],
    ['Shirts', 'Bottom', 'Shoes'],
  ];

  static const List<List<String>> _items = [
    ['Smile', 'Happy', 'Cool'],
    ['Bedroom', 'Garden', 'Living Room'],
    ['Cap', 'Glasses', 'Backpack'],
    ['Striped Shirt', 'Polo Shirt', 'Hoodie', 'Jacket', 'Dress', 'Shorts'],
  ];

  // ============================================================
  // Path asset gambar per item, sejajar dengan `_items` di atas
  // (index kategori sama, index item sama). Kalau suatu item belum
  // punya gambar, isi `null` -- nanti otomatis fallback ke icon.
  //
  // Taruh file gambarnya di folder ini (buat sendiri kalau belum
  // ada), lalu daftarkan foldernya di pubspec.yaml -> flutter -> assets:
  //   assets/karakter/face/
  // ============================================================
  static const List<List<String?>> _itemAssetPaths = [
    // Face
    [
      'assets/karakter/face/smile.jpg',
      'assets/karakter/face/happy.jpg',
      'assets/karakter/face/cool.jpg',
    ],
    // Background -- belum ada gambar
    [null, null, null],
    // Accessories -- belum ada gambar
    [null, null, null],
    // Clothes -- belum ada gambar
    [null, null, null, null, null, null],
  ];

  void _showLockedNotice(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Ganti kostum segera hadir ya!',
          style: GoogleFonts.kanit(fontSize: 11),
        ),
        duration: const Duration(seconds: 1, milliseconds: 500),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: Column(
          children: [
            // HEADER
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
              decoration: const BoxDecoration(
                color: cream,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(26),
                  bottomRight: Radius.circular(26),
                ),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.chevron_left_rounded, size: 20, color: brown),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        'Karakter',
                        style: GoogleFonts.kanit(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.black87),
                      ),
                    ),
                  ),
                  const SizedBox(width: 32),
                ],
              ),
            ),

            // =========================================
            // TOP -- karakter statis (belum bisa diganti)
            // =========================================
            Expanded(
              flex: 5,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Column(
                  children: [
                    // Kotak karakter sekarang FLEKSIBEL (bukan ukuran tetap
                    // 200x260 lagi) -- otomatis menyusut kalau layar pendek,
                    // jadi tidak overflow.
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: 200 / 260,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(28),
                              boxShadow: [
                                BoxShadow(color: brown.withOpacity(0.08), blurRadius: 18, offset: const Offset(0, 8)),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(28),
                              child: Image.asset(
                                _characterAssetPath,
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) => Center(
                                  child: Icon(Icons.person_rounded, size: 100, color: brown.withOpacity(0.25)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Karakter Default',
                      style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w700, color: brown),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ganti kostum & aksesoris segera hadir',
                      style: GoogleFonts.kanit(fontSize: 10, color: Colors.black45),
                    ),
                  ],
                ),
              ),
            ),

            // =========================================
            // BOTTOM -- panel kategori & grid (terkunci)
            // =========================================
            Expanded(
              flex: 6,
              child: DefaultTabController(
                length: _categories.length,
                initialIndex: 3,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.only(topLeft: Radius.circular(32), topRight: Radius.circular(32)),
                    boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 20, offset: Offset(0, -5))],
                  ),
                  child: Column(
                    children: [
                      // Tab kategori besar
                      TabBar(
                        isScrollable: false,
                        indicator: BoxDecoration(color: brown, borderRadius: BorderRadius.circular(12)),
                        indicatorSize: TabBarIndicatorSize.tab,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                        dividerColor: Colors.transparent,
                        tabs: _categories
                            .map((c) => Tab(
                                  height: 44,
                                  icon: Icon(c['icon'] as IconData, size: 20),
                                ))
                            .toList(),
                        labelColor: Colors.white,
                        unselectedLabelColor: brown,
                      ),
                      const SizedBox(height: 16),
                      Expanded(
                        child: TabBarView(
                          children: List.generate(_categories.length, (catIndex) {
                            return _LockedCategoryPanel(
                              subcategories: _subcategories[catIndex],
                              items: _items[catIndex],
                              itemAssetPaths: _itemAssetPaths[catIndex],
                              teal: teal,
                              brown: brown,
                              offWhite: offWhite,
                              onLockedTap: () => _showLockedNotice(context),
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
      ),
    );
  }
}

/// Panel satu kategori: tab subkategori (horizontal) + grid item,
/// semuanya non-aktif/terkunci. Item yang punya `itemAssetPaths`
/// terisi bakal nampilin gambar asli, sisanya tetap icon placeholder.
class _LockedCategoryPanel extends StatefulWidget {
  const _LockedCategoryPanel({
    required this.subcategories,
    required this.items,
    required this.itemAssetPaths,
    required this.teal,
    required this.brown,
    required this.offWhite,
    required this.onLockedTap,
  });

  final List<String> subcategories;
  final List<String> items;
  final List<String?> itemAssetPaths;
  final Color teal;
  final Color brown;
  final Color offWhite;
  final VoidCallback onLockedTap;

  @override
  State<_LockedCategoryPanel> createState() => _LockedCategoryPanelState();
}

class _LockedCategoryPanelState extends State<_LockedCategoryPanel> {
  int _selectedSub = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Tab subkategori -- boleh dipencet ganti tampilan grid,
        // tapi item di dalamnya tetap terkunci.
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: widget.subcategories.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final isSelected = _selectedSub == index;
              return GestureDetector(
                onTap: () => setState(() => _selectedSub = index),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: isSelected ? widget.teal : widget.offWhite,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isSelected ? widget.teal : Colors.grey.shade300, width: 1.5),
                  ),
                  child: Center(
                    child: Text(
                      widget.subcategories[index],
                      style: GoogleFonts.kanit(
                        fontSize: 11,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                        color: isSelected ? Colors.white : widget.brown,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 14),

        // Grid item -- semuanya dikunci.
        Expanded(
          child: GridView.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.85,
            ),
            itemCount: widget.items.length,
            itemBuilder: (context, index) {
              final assetPath = index < widget.itemAssetPaths.length ? widget.itemAssetPaths[index] : null;

              return Opacity(
                opacity: 0.55,
                child: GestureDetector(
                  onTap: widget.onLockedTap,
                  child: Container(
                    decoration: BoxDecoration(
                      color: widget.offWhite,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Stack(
                      children: [
                        Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                              child: assetPath != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.asset(
                                        assetPath,
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stackTrace) => Icon(
                                          Icons.checkroom_rounded,
                                          color: Colors.grey.shade400,
                                          size: 26,
                                        ),
                                      ),
                                    )
                                  : Icon(Icons.checkroom_rounded, color: Colors.grey.shade400, size: 26),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              widget.items[index],
                              textAlign: TextAlign.center,
                              style: GoogleFonts.kanit(fontSize: 9.5, fontWeight: FontWeight.w500, color: widget.brown),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                            child: const Icon(Icons.lock_rounded, size: 10, color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}