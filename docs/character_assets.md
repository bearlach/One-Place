# Aset Kustomisasi Karakter

Fitur kustomisasi karakter memakai gambar layer PNG/WebP transparan dengan kanvas `1024x1024`. Semua layer ditumpuk dengan widget `lib/widgets/character_avatar.dart`.

## Struktur

```text
assets/characters/
  catalog.json
  bases/
    base_01.png
    base_02.png
  items/
    top_01.png
    top_02.png
    bottom_01.png
    bottom_02.png
    outfit_01.png
    outfit_02.png
    shoes_01.png
    shoes_02.png
    glasses_01.png
    glasses_02.png
    hat_01.png
    hat_02.png
```

Folder `assets/characters/`, `assets/characters/bases/`, dan `assets/characters/items/` sudah terdaftar di `pubspec.yaml`.

## Katalog

`assets/characters/catalog.json` berisi:

- `version`: versi format katalog.
- `canvas.width`, `canvas.height`: ukuran kanvas layer, saat ini `1024`.
- `defaultBase`: ID karakter dasar yang dipakai jika data tidak ada/rusak.
- `slots`: urutan slot, saat ini `top`, `bottom`, `outfit`, `shoes`, `glasses`, `hat`.
- `bases`: daftar karakter dasar (`id`, `name.id`, `name.en`, `image`).
- `items`: daftar item (`id`, `slot`, `name.id`, `name.en`, `image`, `z`, opsional `dx`, `dy`, `scale`).

`z` menentukan urutan gambar saat ditumpuk. `dx`/`dy` dalam piksel kanvas, `scale` default `1`.

## Aturan Slot

- Satu item per slot.
- `outfit` melepas `top` dan `bottom`.
- `top` atau `bottom` melepas `outfit`.
- Ketuk item yang sedang dipakai untuk melepaskannya.
- Ketuk karakter dasar untuk mengganti base.

## Penyimpanan

Data disimpan di kolom teks `public.karakter.pakaian` dalam format JSON:

```json
{
  "base": "base_01",
  "items": {
    "top": "top_01",
    "hat": "hat_01"
  }
}
```

Penulisan memakai pola select dulu, lalu insert atau update. Tidak memakai `upsert` karena migrasi `20261129_role_based_feature_access.sql` tidak mendefinisikan constraint unik pada `id_user`. Tidak ada Grant `delete`, jadi tombol Reset menulis JSON default, bukan menghapus baris.

## Data Lama

Deteksi format memakai satu fungsi bersama `CharacterAvatarSource.resolve` di `lib/services/character_avatar_resolver.dart`. JSON valid dengan `base` dikenal dan `items` terbaca dirender sebagai `CharacterAvatar`; URL lama tetap dipakai sebagai gambar; nilai kosong/rusak jatuh ke `photo_url`, lalu inisial nama. Fungsi ini dipakai Home, Profil, Lokasi, dan `CharacterService`. RLS `own-only` membuat data karakter anggota lain tidak terbaca; avatar mereka otomatis fallback ke `photo_url`.

## Tempat Pemakaian

- `CharacterCustomizationScreen`: preview, grid item, pilih base, Simpan, Reset, precache aset.
- `LocationScreen`: marker peta dan kartu anggota memakai `CharacterAvatar` jika JSON tersedia.
- Home dan Profil memakai resolver yang sama untuk memilih `CharacterAvatar`, URL lama, atau `photo_url`; chat tetap memakai avatar `photo_url` seperti sebelumnya.

## Menambah Aset

1. Buat PNG transparan `1024x1024` dengan layer yang sejajar dengan base.
2. Simpan di `assets/characters/bases/` atau `assets/characters/items/`.
3. Tambahkan entri ke `catalog.json` dengan `id`, `name.id`, `name.en`, `image`, dan `z`.
4. Tambahkan key terjemahan jika nama tidak disimpan di katalog.
5. Jalankan `flutter pub get` lalu `flutter analyze`.
