# Premium / Midtrans Fix — Hasil Perbaikan

## Akar masalah asli
1. `.env` punya dua `MIDTRANS_SERVER_KEY` (yang kedua kosong).
2. Flutter Web gagal memanggil Edge Function karena **preflight CORS (`OPTIONS`) ditolak 401**.
   Gateway Supabase mewajibkan JWT bahkan untuk preflight, sehingga browser menampilkan
   `ClientException: Failed to fetch`.
3. Edge Function tidak punya secret `MIDTRANS_SERVER_KEY`.
4. `create-transaction` **tidak menyimpan baris di tabel `transactions`**, sehingga
   `midtrans-webhook` tidak bisa memverifikasi & mengaktifkan premium.

## Yang sudah dikerjakan (dari sesi ini)
- Secret Supabase: `MIDTRANS_SERVER_KEY` + `MIDTRANS_IS_PRODUCTION=false` ✅
- `create-transaction` di-deploy ulang:
  - CORS lengkap (`Access-Control-Allow-Methods`, dll)
  - `verify_jwt = false` (auth tetap dicek via `auth.getUser()`)
  - **menyimpan transaksi** ke tabel `transactions`
    (`order_id, user_id, room_id, plan_code, gross_amount, months, status=pending`)
  - update status `failed` jika Snap gagal
- `cancel-transaction` di-deploy ulang dengan CORS + `verify_jwt=false`
- File `supabase/config.toml` dibuat (`verify_jwt=false` untuk kedua function)

## Verifikasi
- Preflight `OPTIONS` create & cancel → `HTTP 200` + header CORS ✅
- POST tanpa auth → `401 {"error":"Unauthorized"}` (berarti function tereksekusi) ✅
- Midtrans Snap dengan server key → `HTTP 201` + `redirect_url` ✅
- RPC `extend_room_premium`, `oneplace_room_features`, `oneplace_lookup_room_by_code` ada ✅

## Web: pembayaran pakai popup iframe (bukan WebView)
`webview_flutter` TIDAK mendukung Flutter Web (error
`WebViewPlatform.instance != null`). Karena halaman Snap Midtrans boleh
di-embed (CSP `frame-src https:`, tanpa X-Frame-Options), di web pembayaran
kini tampil di **popup dialog berisi iframe**:
- `lib/widgets/web_iframe.dart` (conditional import)
- `lib/widgets/web_iframe_web.dart` (iframe via `dart:ui_web` + `package:web`)
- `lib/widgets/web_iframe_stub.dart` (stub non-web)
- `premium_screen.dart` → `_tampilkanPopupPembayaranWeb()` dipakai saat `kIsWeb`.
Mobile tetap memakai `PaymentWebViewPage` (WebView asli).
Tambahan dependency: `web: ^1.1.1`.

## Web: pakai Snap.js popup resmi (menggantikan iframe redirect)
Masalah "example.com" muncul karena iframe me-load Finish Redirect bawaan
Midtrans. Solusi final: **Snap.js popup** dengan callback `onSuccess/onError/onClose`,
sehingga popup Midtrans menutup sendiri dan kembali ke aplikasi.
- `lib/services/snap_pay.dart` (conditional import)
- `lib/services/snap_pay_web.dart` (dart:js_interop + `snap.pay(token, callbacks)`,
  memuat `https://app.sandbox.midtrans.com/snap/snap.js`)
- `lib/services/snap_pay_stub.dart` (stub non-web)
- `buatTransaksi()` kini mengembalikan `TransaksiBaru` berisi
  `redirectUrl + snapToken + orderId`.
- `premium_screen.dart`: di web **hanya** memakai `SnapPay.pay(token)`.
  Fallback iframe **dihapus total** supaya `example.com` tidak mungkin tampil.
- Ditambahkan tombol **"Cek status pembayaran"** di ringkasan pembayaran
  (muncul bila ada transaksi pending / status terakhir), berguna saat bayar
  QRIS dilakukan di tab/simulator lain sehingga popup tidak tahu.

## Integrasi paket Plus & Family (fitur premium)
Setelah pembayaran, fitur paket kini benar-benar terbuka dan tampil:

- **Sumber fitur per paket** (`room_feature_catalog.dart`):
  - `plus`: `location`, `character`, `chat_media`
  - `family`: `location`, `character`, `chat_media`, `meal_planner`, `gallery`
- **Fallback sisi klien** (`room_feature_service.dart`): fitur premium dihitung dari
  `plan_code` + masa aktif room, jadi tetap terbuka walau RPC
  `oneplace_room_features` lambat/gagal. Dipakai di Home, Family Room, dan chat.
- **Auto-enable fitur** di `midtrans-webhook`: setelah premium aktif, `feature_keys`
  paket digabung ke kolom `features` room, sehingga fitur langsung muncul di
  Beranda/Room tanpa perlu ditambah manual.
- **Sinkronisasi data lama**: room premium yang sudah ada (mis. room `g`) fiturnya
  sudah disamakan lewat SQL.
- **Batas anggota premium diperbaiki**: RPC `oneplace_lookup_room_by_code` kini
  mengembalikan `is_premium`, `plan_code`, `max_members`, `premium_expires_at`,
  jadi join room memakai batas 5 (Plus) / 7 (Family), bukan 3.
- **Premium Screen sadar paket aktif**: menampilkan banner paket aktif + tanggal,
  badge `AKTIF`, otomatis mengarahkan Plus → Family, serta menolak pembelian
  paket yang sama / downgrade Family → Plus.
- **Validasi server** `create-transaction`: hanya admin room, paket harus ada di
  `premium_plans`, harga/masa aktif diambil dari DB, tolak paket sama & downgrade.
- **`sync-premium` (baru)**: tombol "Cek status pembayaran" sekarang memeriksa
  transaksi pending langsung ke Midtrans dan mengaktifkan premium + fitur paket
  tanpa harus menunggu webhook. Jadi semua akun yang sudah membayar tetap
  mendapat fitur walau notifikasi telat/gagal.

### Fitur paket Plus (sesuai revisi)
- Maksimal **5 anggota** room
- **Pantau Lokasi Keluarga**
- **Voice note, foto, dan video di chat**
- **Pilih Karakter**

Room yang sudah membeli Plus (`g`, `We are`, `Jung Members`, `Members`,
`Lee Fams`) sudah diaktifkan dan fiturnya disamakan.

### Fitur paket Family
- Semua fitur Plus + **Meal Planner** dan **Galeri Keluarga**
- Maksimal **7 anggota**
- Aktivasi Family juga otomatis: setelah transaksi `paid`, `extend_room_premium`
  mengubah `plan_code=family`, `max_members=7`, lalu `feature_keys` Family
  digabung ke `features` room.
- `sync-premium` sekarang juga memeriksa transaksi `paid` yang baru (≤7 hari):
  bila paketnya belum benar-benar aktif atau fiturnya belum lengkap (mis. webhook
  telat), paket + fitur diaktifkan ulang. Family yang aktif tidak diturunkan ke Plus.
- Room Family yang diuji (`g`) sudah aktif sampai 2027-06-01 dengan fitur
  `location, character, chat_media, meal_planner, gallery`.

## Backfill akun yang sudah membeli
Transaksi lama tidak menyimpan `room_id`/`plan_code`, sehingga ada akun yang
sudah `paid` tetapi room-nya belum aktif. Backfill yang dijalankan:
- Room premium lama tanpa `plan_code` → dianggap **Plus** (`max_members=5`).
- Setiap room milik akun dengan transaksi `paid` (termasuk transaksi lama)
  diaktifkan **Plus** dan `max_members=5` bila belum aktif.
- Fitur semua room premium disamakan dengan `feature_keys` paketnya
  (`location`, `character`, `chat_media`).

Hasil: room `g`, `We are`, `Jung Members`, `Lee Fams`, dan `Members` kini
berstatus Plus dengan fitur Lokasi, Karakter, dan media chat.

## Catatan penting saat testing
- Jalankan ulang `flutter run` (hot restart tidak cukup untuk perubahan
  platform/import baru), lalu hard-refresh browser.
- `flutter build web --release` saja TIDAK memengaruhi sesi `flutter run`;
  keduanya build terpisah.

## SISA LANGKAH MANUAL (PENTING)
Set **Notification URL** di dashboard Midtrans (Settings → Payment → Notification URL):

```
https://uytlmgavevrrmfklmfdv.supabase.co/functions/v1/midtrans-webhook
```

Tanpa ini, pembayaran bisa sukses tapi premium **tidak otomatis aktif**
(webhook tidak pernah dipanggil).

## Catatan
- Revoke Personal Access Token `sbp_fc12...` setelah selesai:
  https://supabase.com/dashboard/account/tokens
- Function lama `rapid-handler` ("create-transaction salah") tidak dipakai; boleh dihapus.
- App Flutter web perlu hard-refresh (Ctrl+Shift+R) setelah deploy.
