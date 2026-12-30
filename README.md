# Ikanku

Toko online ikan segar. Situs statis (GitHub Pages) dengan database Supabase.

## 1. Siapkan database (Supabase)
1. Buat akun di supabase.com, lalu **New project**. Pilih region Singapore.
2. Buka **SQL Editor > New query**, tempel seluruh isi `supabase/database.sql`.
3. **Ganti harga 14900** pada bagian PRODUK AWAL sesuai harga Anda, lalu tekan **Run**.
4. Buat query baru, jalankan baris ini dengan nomor HP dan PIN 6 angka Anda sendiri:

       select ik.atur_admin('08xxxxxxxxxx','PIN6ANGKA');

   Jangan menulis PIN asli di file mana pun yang diunggah ke GitHub.

## 2. Sambungkan situs
Ambil **Project URL** dan **publishable key** (tombol *Connect*, atau *Settings > API Keys*),
lalu isikan ke `js/config.js`. Kunci publishable aman terlihat publik.
**Jangan pernah** memakai *secret* atau *service_role* key.

## 3. Publikasikan (GitHub Pages)
1. Di github.com buat repository baru bernama `ikanku` (Public).
2. **Add file > Upload files**, seret semua isi folder ini (bukan folder luarnya), lalu **Commit changes**.
3. **Settings > Pages > Source: Deploy from a branch**, pilih `main` dan `/ (root)`, **Save**.
4. Tunggu beberapa menit. Alamat toko: `https://NAMA-ANDA.github.io/ikanku/`

## Admin
Daftar/masuk memakai nomor HP admin, lalu masukkan PIN.

## Melihat data
Supabase > **Table Editor**, ganti skema dari `public` ke `ik`
(tabel `pembeli`, `pesanan`, `produk`, `riwayat_login`).

## Perlu diketahui
- Pembeli masuk **hanya dengan nomor HP**. Orang yang tahu nomor seorang pembeli bisa melihat
  nama, alamat, dan riwayat pesanannya. Tambahkan PIN atau OTP sebelum dipakai banyak orang.
- Data dari MySQL lama (pembeli, pesanan, produk) tidak ikut pindah.
- Proyek Supabase gratis bisa dijeda bila lama tidak dipakai; aktifkan lagi dari dashboard.
