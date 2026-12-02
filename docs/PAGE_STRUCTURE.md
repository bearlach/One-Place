 

clear

# OnePlace — Struktur Halaman & Arsitektur Proyek

Panduan cepat lokasi file untuk revisi UI, alur auth, room, fitur keluarga, dan pembayaran.

---

## 1. Entry Point & Navigasi Utama

- `lib/main.dart` — Inisialisasi Supabase, Firebase/Push Notification, `EasyLocalization` (`id` / `en`), `ThemeController`, dan `AuthGate` (cek session & profil di tabel `parents`/`child`).
- `lib/screens/main_navigation_screen.dart` — Container tab utama (menggunakan `app_bottom_nav.dart`).
- `lib/screens/app_bottom_nav.dart` — Bottom navigation bar.

---

## 2. Autentikasi & Profil Awal

- `lib/screens/welcome_screen.dart` — Halaman pembuka sebelum login.
- `lib/screens/sign_in_screen.dart` — Login email/password & Google OAuth.
- `lib/screens/sign_up_screen.dart` — Registrasi akun; menentukan role (`child` < 19 tahun, `parents` ≥ 19 tahun), menangani konfirmasi email (`session == null` → arahkan ke `SignInScreen`).
- `lib/screens/complete_profile_screen.dart` — Lengkapi profil jika user sudah login tapi belum ada baris di `parents`/`child`.

---

## 3. Beranda & Family Room

- `lib/screens/home_screen.dart` — Beranda utama: ringkasan room, daftar anggota, akses cepat fitur room.
- `lib/screens/create_room_screen.dart` — Buat room baru (orang tua), pilih ikon & fitur room (`RoomFeatureCatalog`).
- `lib/screens/join_room_screen.dart` — Gabung room lewat kode menggunakan RPC `oneplace_lookup_room_by_code` (mengatasi RLS `family_room`).
- `lib/screens/family_room_screen.dart` — Tampilan utama di dalam room keluarga & menu fitur aktif.

---

## 4. Fitur Room & Aktivitas

- `lib/screens/group_chat_screen.dart` — Chat grup keluarga (realtime, media attachment, `Enter` kirim / `Shift+Enter` baris baru, responsif `maxWidth: 820`).
- `lib/screens/chat_screen.dart` — Daftar chat / akses ke chat grup & personal.
- `lib/screens/chat_detail_screen.dart` — Detail chat personal.
- `lib/screens/todo_screen.dart` — Daftar tugas / chores keluarga + upload bukti foto.
- `lib/screens/calender_screen.dart` — Kalender keluarga & jadwal.
- `lib/screens/note_detail_screen.dart` — Detail catatan.
- `lib/screens/gallery_screen.dart` — Galeri foto keluarga.
- `lib/screens/location_screen.dart` — Pelacakan lokasi anggota keluarga.
- `lib/screens/emergency_screen.dart` — Fitur darurat / SOS.
- `lib/screens/meal_planner_screen.dart` — Perencana menu makan.
- `lib/screens/recipes_screen.dart` — Daftar resep.
- `lib/screens/activity_report_screnn.dart` — Laporan aktivitas anak.
- `lib/screens/character_customization_screen.dart` & `character_assets.dart` — Kustomisasi avatar karakter.

---

## 5. Profil, Pengaturan & Premium (Midtrans)

- `lib/screens/profile_screen.dart` — Halaman profil, akses ke Edit Profil, Notifikasi, Upgrade Premium, Room Saya, Pengaturan, Bahasa, Keluar.
- `lib/screens/edit_profile_screen.dart` — Edit nama, foto, email, dll.
- `lib/screens/notification_screen.dart` — Daftar notifikasi.
- `lib/screens/settings_screen.dart` — Pengaturan aplikasi.
- `lib/screens/customize_theme_screen.dart` — Kustomisasi tema warna.
- `lib/screens/premium_screen.dart` & `lib/screens/premium_page.dart` — Halaman Upgrade Premium (ringkasan paket & tombol bayar).

---

## 6. Services Penting (`lib/services/`)

- `oneplace_session.dart` — Resolve session user, role (`parents`/`child`), `roomId`, dan `linkUserToRoom`.
- `payment_service.dart` — Integrasi pembayaran Midtrans lewat Supabase Edge Functions (`create-transaction`, `cancel-transaction`).
- `premium_gate.dart` — Pengecekan status & batasan fitur premium.
- `room_feature_catalog.dart` & `room_feature_service.dart` — Daftar & status fitur dalam room.
- `family_room_service.dart` — Helper operasi `family_room`.
- `room_refresh_notifier.dart` — Notifier untuk refresh data room di beranda.
- `push_notification_service.dart` & `calendar_notification_service.dart` — Notifikasi push & kalender.

---

## 7. Konfigurasi & Database

- `.env` — Variabel client (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `MIDTRANS_CLIENT_KEY`, `MIDTRANS_IS_PRODUCTION`). **Jangan taruh `MIDTRANS_SERVER_KEY` di `.env`**.
- `supabase/migrations/` — Migrasi SQL & RLS (termasuk `20261130_fix_room_visibility.sql` dan `20261201_fix_join_room_lookup.sql`).
- **Supabase Edge Functions Secrets:** Simpan `MIDTRANS_SERVER_KEY` di sini.
