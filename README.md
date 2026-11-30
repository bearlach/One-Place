# OnePlace (mobile_dua)

Aplikasi Flutter untuk OnePlace: platform keluarga dengan autentikasi, ruang keluarga, chat, galeri, kalender, todo, lokasi, resep/meal planner, laporan aktivitas, kustomisasi karakter, dan fitur premium.

## Struktur utama

- `lib/main.dart` — inisialisasi Supabase, Firebase, lokalifikasi, notifikasi, dan tema.
- `lib/screens/` — halaman aplikasi (auth, profil, family room, chat, kalender, dll.).
- `lib/services/` — integrasi Supabase, notifikasi, premium, konten resep/meal planner, dan katalog karakter.
- `lib/theme/` — palet tema aplikasi.
- `lib/widgets/` — widget bersama.
- `assets/` — gambar, terjemahan (`id.json`, `en.json`), dan aset karakter dress-up.
- `supabase/migrations/` — migrasi skema database Supabase.
- `docs/character_assets.md` — panduan aset karakter.

## Menjalankan proyek

Prasyarat: Flutter SDK (lihat `environment.sdk` di `pubspec.yaml`) serta akses ke proyek Supabase dan Firebase yang dikonfigurasi.

```bash
flutter pub get
flutter run
```

Konfigurasi backend saat ini berada di `lib/main.dart` (URL dan publishable key Supabase) dan `android/app/google-services.json` (Firebase). Jalankan migrasi SQL di `supabase/migrations/` pada database Supabase yang digunakan.

## Kualitas kode

```bash
flutter analyze
flutter test
```
