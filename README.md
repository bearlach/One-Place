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

## Konfigurasi lokal (.env)

```bash
cp .env.example .env
```

Isi `SUPABASE_SERVICE_ROLE_KEY` di `.env` dengan nilai dari **Supabase Dashboard → Project Settings → API → service_role**. File `.env` sudah masuk `.gitignore` dan **jangan pernah di-commit atau dimasukkan ke aplikasi Flutter** — service role melewati RLS. Aplikasi tetap memakai publishable key di `lib/main.dart`.

Pengecekan read-only (tidak mengubah data, key tidak ditampilkan):

```bash
bash scripts/supabase_env_check.sh
bash scripts/supabase_env_check.sh <uuid-user>
```

Sebelum menjalankan migrasi `20261130_fix_room_visibility.sql`, cek dulu apakah RLS sudah aktif:

```sql
select relname, relrowsecurity
from pg_class
where relname in ('family_room', 'parents', 'child');
```

Kalau ada yang `false`, jalankan pengecekan INSERT policy dulu atau minta penyesuaian migrasi — mengaktifkan RLS tanpa policy INSERT bisa membuat daftar/buat room gagal.

Migrasi `20261201_fix_backtest_errors.sql` **wajib dijalankan** setelah migrasi room visibility. Migrasi ini menambah kolom poin yang dibutuhkan trigger verifikasi tugas (`todos.points`, `child.points`), menghapus policy restrictive lama pada `notifications`, dan memasang policy RLS `notifications` supaya child bisa mengirim notifikasi group chat/emergency. Keduanya ditemukan saat back-test dan tidak bisa diperbaiki dari kode Flutter saja.

Back-test alur Supabase (login, create/join room, catatan, notifikasi, premium, profil) dengan akun test:

```bash
python3 scripts/backtest_app_flows.py
```

Script memakai publishable key untuk simulasi aplikasi; service role key hanya dipakai untuk menyiapkan dan membersihkan data test, tidak pernah ditampilkan.

## Kualitas kode

```bash
flutter analyze
flutter test
```
