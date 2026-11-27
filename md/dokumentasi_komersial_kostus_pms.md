# 🏠 KostUs — Aplikasi Manajemen Kost Komersial (Siap Pakai & Siap Jual)

**KostUs** adalah aplikasi manajemen operasional rumah kost (*Property Management System*) berbasis **Flutter, Dart, dan Supabase** yang dibangun secara **100% Production-First**—tanpa data *dummy* dan tanpa alur demo buatan. Aplikasi ini melayani dua peran terpisah pada perangkat masing-masing: **Pemilik Kost (Akses Penuh)** dan **Penghuni Kost**.

---

## 🎯 Keunggulan Siap Jual untuk Pemilik Kost

1. **Sinkronisasi Real-Time Antar HP:** Begitu Pemilik menerbitkan tagihan atau menyetujui bukti bayar, status langsung berubah detik itu juga di HP Penghuni melalui **Supabase Realtime**.
2. **Pemilik Memegang Kendali Penuh (*Full Access*):** Pemilik dapat mengubah sendiri nama kost, logo, alamat, rekening bank, gambar QRIS, denda keterlambatan harian, tata tertib, tarif & fasilitas kamar, hingga pengumuman tanpa perlu bantuan programmer.
3. **Alur Pembayaran Tanpa Potongan Biaya Admin:** Penghuni mentransfer langsung ke rekening/QRIS pribadi pemilik kost lalu mengunggah bukti transfer. Pemilik memverifikasi (*Lunas Penuh*, *DP/Cicilan*, atau *Tolak*), dan sistem langsung menerbitkan **Kwitansi Resmi PDF**.
4. **Penagihan WhatsApp 1-Klik & Kalkulasi Denda Otomatis:** Tagihan yang melewati tenggat otomatis berubah menjadi *Menunggak* beserta hitungan denda hariannya, lengkap dengan tombol kirim pengingat sopan ke WhatsApp penghuni.
5. **Keamanan Data Komersial (*Row Level Security*):** Mendukung skema **jual putus (*white-label*)** maupun **langganan SaaS banyak pemilik kost dalam 1 server**—data keuangan dan KTP penghuni terisolasi ketat per pemilik kost dan tersimpan di *private storage bucket* dengan *Signed URL*.

---

## ✨ Alur Nyata Aplikasi (Tanpa Data Dummy)

### 👑 Sisi Pemilik Kost (`Owner`)
1. **Registrasi & Onboarding Kost Pertama:** Daftar menggunakan Email & Password → diarahkan otomatis ke halaman *Setup Kost* (isi nama kost, alamat, nomor WA, rekening bank/QRIS) → langsung masuk Dashboard.
2. **Executive Dashboard:** KPI okupansi nyata, total pemasukan bulan berjalan, total tunggakan aktif, jumlah bukti bayar menunggu verifikasi, dan grafik arus kas (pemasukan vs pengeluaran) 6 bulan terakhir.
3. **Manajemen Kamar & Fasilitas (Grid Visual):** Tambah/edit kamar per lantai, kelola fasilitas (AC, KM Dalam, Kasur, Lemari, WiFi, Token Listrik, dll.), tarif bulanan/6 bulan/tahunan, opsi sekamar berdua, unggah foto kamar, dan atur status (`Tersedia` / `Terisi` / `Perbaikan`).
4. **Manajemen Penghuni (Transaksi Atomik):** *Check-in* penghuni ke kamar tersedia (foto KTP tersimpan privat), otomatis menghasilkan **Kode Akses Unik** (`KST-XXXXXX`) untuk dibagikan ke penghuni via WhatsApp, serta fitur *Check-out* yang mengosongkan kamar tanpa menghapus riwayat keuangan lama.
5. **Tagihan Massal, Verifikasi & Laba Rugi:** Buat tagihan seluruh penghuni aktif dalam 1 klik, verifikasi bukti bayar (termasuk dukungan DP/cicilan), cetak/kirim Kwitansi PDF, catat pengeluaran operasional, dan ekspor Laporan Keuangan Laba Rugi PDF.
6. **Tiket Keluhan & Pengaturan Penuh:** Tangani laporan kerusakan kamar (`Menunggu` → `Diproses` → `Selesai`), buat pengumuman kost, dan ubah seluruh profil/aturan kost kapan saja.

### 🔑 Sisi Penghuni Kost (`Tenant`)
1. **Registrasi & Klaim Kode Akses:** Daftar akun → masukkan **Kode Akses** (`KST-XXXXXX`) dari pemilik kost → akun langsung terhubung ke kamar dan tagihannya.
2. **Beranda & Hitung Mundur Tenggat:** Menampilkan status tagihan bulan ini, sisa hari menuju jatuh tempo (atau peringatan keterlambatan), pengumuman kost, dan pintasan WhatsApp pemilik.
3. **Pembayaran & Kwitansi PDF:** Lihat rincian sewa + utilitas + denda, salin nomor rekening atau pindai QRIS pemilik, unggah foto bukti transfer langsung dari kamera/galeri, dan unduh **Kwitansi Resmi PDF** untuk setiap tagihan yang telah lunas.
4. **Kamar Saya & Lapor Kerusakan:** Cek detail fasilitas kamar, tata tertib kost, serta kirim tiket laporan kerusakan lengkap dengan foto dan pantau progres perbaikannya.

---

## 🎨 Identitas Visual (Modern Minimalist Hospitality)

| Peran Warna | Nama Warna | Kode Hex |
| :--- | :--- | :--- |
| **Primary** | Deep Midnight Teal | `#0F3D3E` |
| **Accent** | Warm Champagne Gold | `#D8A45E` |
| **Background** | Warm Ivory | `#F8F6F2` |
| **Surface Card** | Pure White | `#FFFFFF` |
| **Lunas / Tersedia** | Emerald Sage | `#1F7A5A` |
| **Jatuh Tempo / Diproses** | Warm Amber | `#D97706` |
| **Menunggak / Rusak** | Crimson Rose | `#C83E3E` |

---

## 🛠️ Arsitektur Proyek Flutter (`Feature-First MVVM`)

```text
lib/
├── main.dart
├── core/
│   ├── constants/        # app_env.dart (Supabase URL & Anon Key), konstanta status
│   ├── theme/            # app_theme.dart (Midnight Teal & Champagne Gold)
│   └── utils/            # currency_formatter, date_helper, whatsapp_helper, receipt_pdf_generator
├── shared/
│   ├── models/           # UserProfile, KostProfile, Room, Tenant, Invoice, Expense, Ticket, Announcement
│   ├── data/             # supabase_pms_repository.dart & storage_service.dart
│   ├── providers/        # auth_provider.dart & pms_providers.dart (Realtime + Riverpod)
│   └── widgets/          # StatusBadge, KpiCard, EmptyStateView, PrivateImageLoader
└── features/
    ├── auth/             # Splash, Login/Register Pemilik & Penghuni, Onboarding Kost, Klaim Kode Akses
    ├── owner_dashboard/  # KPI Okupansi, Grafik Arus Kas (fl_chart), Tindakan Mendesak
    ├── room_management/  # Grid Kamar per Lantai, CRUD Kamar & Fasilitas, Upload Foto
    ├── tenant_management/# Daftar Penghuni, Check-in/Check-out RPC, Foto KTP Privat, Share Kode Akses
    ├── billing_finance/  # Generate Tagihan Massal RPC, Verifikasi Bukti (Lunas/DP), WA, Kwitansi & Laba Rugi PDF
    ├── maintenance/      # Keluhan Kerusakan (Pemilik & Penghuni)
    ├── owner_settings/   # Pengaturan Penuh Pemilik (Profil, Rekening/QRIS, Denda, Aturan, Pengumuman)
    └── tenant_portal/    # Beranda Penghuni, Detail Kamar, Bayar & Upload Bukti, Riwayat Kwitansi PDF
```

---

## 🚀 Langkah Menjalankan & Build Rilis Komersial

### 1. Setup Backend Supabase (Wajib Sebelum Run)
1. Buat proyek baru di [supabase.com](https://supabase.com).
2. Buka menu **SQL Editor**, salin seluruh isi file `supabase/migrations/001_kostus_pms_schema.sql`, lalu klik **Run**.
3. Buka **Authentication → Providers → Email**, pastikan aktif. *(Untuk kemudahan onboarding pembeli awal, Anda dapat mematikan opsi "Confirm email" sementara agar pemilik & penghuni bisa langsung masuk setelah daftar, atau biarkan aktif dengan SMTP kustom).*
4. Salin **Project URL** dan **anon public key** dari **Project Settings → API** ke `lib/core/constants/app_env.dart` (atau lewat `--dart-define`).

### 2. Pengujian di Simulator Web & HP Android
```bash
flutter pub get
dart run flutter_launcher_icons

# Preview UI cepat di Mobile Preview Simulator (terhubung langsung ke Supabase!)
flutter run -d web-server --web-port=8080

# Uji penuh kamera, PDF & WhatsApp langsung di 2 HP Android (Pemilik & Penghuni)
flutter run
```

### 3. Build APK / App Bundle Rilis (Siap Serah Terima ke Pembeli)
```bash
# APK siap instal langsung ke HP Pemilik & Penghuni
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY

# Atau AAB untuk unggah ke Google Play Store
flutter build appbundle --release \
  --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```