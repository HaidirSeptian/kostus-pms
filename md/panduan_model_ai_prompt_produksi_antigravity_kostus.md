# 🚀 Panduan Model AI & Master Prompt Produksi — KostUs PMS (Siap Pakai & Siap Jual)

Panduan ini dirancang **100% Production-First**: tidak ada data *dummy*, tidak ada tombol *Role Switcher* palsu, dan sejak **Tahap 1** aplikasi langsung terhubung ke **Supabase Auth, PostgreSQL (RLS + Atomic RPC), Storage (Publik & Privat), dan Realtime**.

---

## 0. Persiapan Wajib Sebelum Menjalankan Tahap 1 (5–10 Menit)

Lakukan 4 langkah ini sekali saja di awal:
1. Buat proyek Flutter (`flutter create kostus`), masukkan `README.md`, `pubspec.yaml`, folder `supabase/migrations/001_kostus_pms_schema.sql`, dan logo ke `assets/images/logo_kostus.png`.
2. Jalankan `flutter pub get` dan `dart run flutter_launcher_icons`.
3. Buka dashboard **Supabase** Anda → **SQL Editor** → tempel & jalankan seluruh isi `supabase/migrations/001_kostus_pms_schema.sql` (ini otomatis membuat 8 tabel, 6 fungsi RPC atomik, seluruh kebijakan RLS, 2 bucket Storage, dan Realtime).
4. Siapkan **Project URL** dan **Anon Key** Supabase Anda (dari *Project Settings → API*).

---

## 1. Pemetaan Model AI Antigravity (Sesuai Daftar Model Anda)

> **Hindari** `Gemini 4 Argon High` dan `Gemini 3.8 Flash` (*Leaving Soon*) serta `GPT-OSS 120B` (*Notice*).

| Tahap | Modul Produksi yang Dibangun | Model AI Terbaik | Level | Alasan |
| :--- | :--- | :--- | :--- | :--- |
| **Tahap 1** | Arsitektur Inti, Koneksi Supabase, Storage Service, Model & Repository Nyata | **Claude Opus 5.5** atau **Gemini 4 Carbon** | `High` | Fondasi koneksi cloud, tipe data, dan kontrak RPC harus presisi 100% |
| **Tahap 2** | Autentikasi Nyata (Pemilik & Penghuni), Onboarding Setup Kost & Klaim Kode Akses | **Claude Sonnet 5.5** atau **Gemini 4 Neon** | `Medium` | Alur *auth guard*, sesi aktif, dan validasi form cepat & akurat |
| **Tahap 3** | Dashboard Pemilik (`fl_chart`), Manajemen Kamar (Grid + Upload Foto) & Penghuni (RPC Check-in/out + KTP Privat) | **Claude Sonnet 5.5** atau **Gemini 4 Neon** | `Medium` | Kuat membangun UI operasional kompleks yang langsung menulis ke database |
| **Tahap 4** | Tagihan Massal RPC, Verifikasi Bukti Transfer (Lunas/DP), Pengingat WA, Kwitansi PDF & Laporan Laba Rugi PDF | **Claude Sonnet 5.5** atau **Gemini 4 Neon** | `Medium` | Akurat untuk kalkulasi finansial, Signed URL, PDF, dan *deep link* WhatsApp |
| **Tahap 5** | Portal Penghuni Lengkap, Keluhan Kerusakan (Foto Privat), & Pengaturan Akses Penuh Pemilik | **Claude Sonnet 5.5** atau **Gemini 4 Hydrogen** | `Medium` | Cepat & rapi menyelesaikan seluruh layar pengguna akhir dan pengaturan kost |
| **Tahap 6** | Sinkronisasi Supabase Realtime Antar HP, Offline/Error Hardening & Audit Rilis Komersial | **Claude Opus 5.5** atau **Gemini 4 Carbon** *(+ **Orchestrator** untuk cleanup)* | `High` | Memastikan kestabilan produksi, bebas kebocoran memori, dan siap *build* APK rilis |

---

## 2. Prompt Produksi Bertahap (Jalankan Urut dari Tahap 1 ke Tahap 6)

*Selalu jalankan `flutter analyze` dan lakukan `git commit` di setiap akhir tahap sebelum berpindah model.*

---

### Tahap 1 — Fondasi Produksi, Koneksi Supabase, Storage Service & Repository
* **Model:** `Claude Opus 5.5` atau `Gemini 4 Carbon` *(Reasoning: High)*

```text
Kamu adalah Senior Flutter Architect & Backend Integration Engineer. Tugasmu adalah membangun aplikasi manajemen kost komersial siap jual "KostUs" (Pemilik Akses Penuh & Penghuni Kost) secara 100% PRODUCTION-FIRST menggunakan Flutter, Riverpod, dan Supabase.

ATURAN KETAT:
- JANGAN membuat data dummy/mock dan JANGAN membuat tombol Role Switcher buatan.
- Semua data wajib langsung membaca dan menulis ke Supabase mengacu penuh pada skema di `supabase/migrations/001_kostus_pms_schema.sql`.

Kerjakan HANYA Tahap 1 terlebih dahulu:
1. Buat `lib/core/constants/app_env.dart` yang membaca `SUPABASE_URL` dan `SUPABASE_ANON_KEY` dari `String.fromEnvironment(...)` dengan fallback konstanta yang jelas diberi komentar untuk diisi saat development lokal.
2. Konfigurasikan inisialisasi `Supabase.initialize(...)` dan `ProviderScope` di `lib/main.dart`, serta pasang format tanggal Indonesia (`initializeDateFormatting('id_ID')`).
3. Bangun `lib/core/theme/app_theme.dart` bergaya Modern Minimalist Hospitality:
   - Primary: Deep Midnight Teal (#0F3D3E), Accent: Warm Champagne Gold (#D8A45E), Background: Warm Ivory (#F8F6F2), Surface: #FFFFFF, Text: #1A2424.
   - Semantic: Lunas/Tersedia (#1F7A5A), Jatuh Tempo/Diproses (#D97706), Menunggak/Rusak (#C83E3E), Partial/DP (#2563EB).
   - Font: Google Fonts `Plus Jakarta Sans`.
4. Buat utilitas di `lib/core/utils/`:
   - `currency_formatter.dart` (format Rupiah penuh & format ringkas grafik).
   - `date_helper.dart` (format tanggal Indonesia, hitung mundur jatuh tempo `H-3` / `Telat X hari`, daftar pilihan periode bulan).
   - `whatsapp_helper.dart` (buka `https://wa.me/...` untuk kirim tagihan sopan, kirim kode akses penghuni, dan hubungi pemilik).
5. Buat seluruh class model dengan `fromJson`, `toJson`, `copyWith`, dan null-safety penuh di `lib/shared/models/` sesuai 8 tabel SQL:
   `UserProfile`, `KostProfile`, `RoomModel`, `TenantModel`, `InvoiceModel`, `ExpenseModel`, `MaintenanceTicket`, `AnnouncementModel`.
6. Buat `lib/shared/data/storage_service.dart` untuk:
   - Upload gambar (`Uint8List` dari `image_picker` agar kompatibel Web & Android) ke bucket publik `kost-public-media` (path: `{kostId}/{folder}/{uuid}.jpg`) dan mengembalikan public URL.
   - Upload dokumen sensitif ke bucket privat `kost-private-docs` (path: `{kostId}/{folder}/{userId}/{uuid}.jpg`) dan menyediakan method `getSignedUrl(path)` (berlaku 1 jam).
7. Buat `lib/shared/data/supabase_pms_repository.dart` yang mengimplementasikan seluruh query CRUD Supabase serta pemanggilan 6 RPC atomik (`check_in_tenant`, `check_out_tenant`, `claim_tenant_invite_code`, `generate_monthly_invoices`, `refresh_overdue_invoices`, `verify_invoice_payment`) dengan penanganan `PostgrestException` dan pesan error ramah berbahasa Indonesia.
8. Buat widget reusable di `lib/shared/widgets/`: `StatusBadge`, `KpiSummaryCard`, `EmptyStateView`, `LoadingOverlay`, dan `PrivateImagePreview` (memuat gambar privat menggunakan Signed URL secara otomatis).

Jalankan `flutter analyze` dan pastikan nol error sebelum berhenti.
```

---

### Tahap 2 — Autentikasi Nyata, Onboarding Setup Kost & Klaim Kode Akses Penghuni
* **Model:** `Claude Sonnet 5.5` atau `Gemini 4 Neon` *(Reasoning: Medium)*

```text
Lanjutkan proyek KostUs dengan membangun sistem autentikasi nyata dan alur routing otomatis di `lib/features/auth/` serta `lib/shared/providers/auth_provider.dart`.

Kerjakan Tahap 2 (100% Supabase Auth nyata, tanpa akun demo palsu):
1. **Auth State & Router Otomatis (`auth_provider.dart` + `AuthGate`):**
   - Dengarkan `Supabase.instance.client.auth.onAuthStateChange`.
   - Saat user belum login -> arahkan ke `AuthScreen`.
   - Saat user login -> muat `user_profiles`:
     - Jika `role == 'owner'`: cek apakah sudah memiliki data di `kost_profiles`. Jika BELUM -> arahkan ke `OwnerOnboardingScreen`. Jika SUDAH -> arahkan ke `OwnerMainShell`.
     - Jika `role == 'tenant'`: cek apakah sudah terikat ke baris `tenants` (`is_active == true`). Jika BELUM -> arahkan ke `TenantClaimCodeScreen`. Jika SUDAH -> arahkan ke `TenantMainShell`.
2. **Splash Screen (`splash_screen.dart`):**
   - Tampilan pembuka mewah dengan logo `assets/images/logo_kostus.png` (dengan fallback ikon rumah kost vector) selama pengecekan sesi Supabase berlangsung.
3. **Halaman Login & Daftar (`auth_screen.dart`):**
   - Mendukung **Masuk** (Email & Password) dan **Daftar Akun Baru** dengan pilihan jelas: **"Daftar sebagai Pemilik Kost"** atau **"Daftar sebagai Penghuni Kost"** (kirim metadata `{'role': ..., 'full_name': ..., 'phone': ...}` ke `supabase.auth.signUp`).
   - Dilengkapi validasi form ketat, tampil/sembunyikan password, fitur Lupa Password (`resetPasswordForEmail`), dan pesan error Bahasa Indonesia yang jelas.
4. **Onboarding Pemilik Kost Pertama (`owner_onboarding_screen.dart`):**
   - Wizard bersih 2 langkah agar pemilik baru langsung siap beroperasi:
     - Langkah 1: Nama Kost, Alamat Lengkap, Nama Pemilik, Nomor WhatsApp, dan opsional Upload Logo Kost ke `kost-public-media`.
     - Langkah 2: Informasi Pembayaran (Nama Bank, Nomor Rekening, Atas Nama, opsional Upload Gambar QRIS) & Denda Keterlambatan per hari.
   - Setelah simpan ke tabel `kost_profiles`, langsung arahkan ke `OwnerMainShell`.
5. **Halaman Klaim Kode Akses Penghuni (`tenant_claim_code_screen.dart`):**
   - Form input **Kode Akses** (misal `KST-A4B9C2`) yang diberikan oleh pemilik kost, memanggil RPC `claim_tenant_invite_code`.
   - Jika valid, langsung arahkan ke `TenantMainShell`. Sertakan tombol Logout jika salah akun.
6. Buat kerangka `OwnerMainShell` (5 tab: `Beranda`, `Kamar`, `Tagihan`, `Keluhan`, `Pengaturan`) dan `TenantMainShell` (5 tab: `Beranda`, `Tagihan`, `Kamar`, `Keluhan`, `Profil`).

Jalankan `flutter analyze` dan pastikan tidak ada error.
```

---

### Tahap 3 — Dashboard Pemilik, Manajemen Kamar (Upload Foto) & Manajemen Penghuni
* **Model:** `Claude Sonnet 5.5` atau `Gemini 4 Neon` *(Reasoning: Medium)*

```text
Lanjutkan proyek KostUs dengan membangun 3 modul operasional inti Pemilik Kost yang langsung terhubung penuh ke database & Storage Supabase (`lib/shared/providers/owner_providers.dart`).

Kerjakan Tahap 3:
1. **Dashboard Eksekutif Pemilik (`lib/features/owner_dashboard/`):**
   - Saat dibuka, otomatis panggil `refresh_overdue_invoices(kostId)` agar status menunggak dan denda selalu akurat.
   - Header menampilkan nama kost, logo kost, nama pemilik, dan tombol pintasan cepat: "+ Tambah Kamar", "+ Check-in Penghuni", dan "Buat Tagihan Bulan Ini".
   - 4 Kartu KPI nyata dari database: Tingkat Okupansi (`Terisi / Total Kamar` & persentase), Pemasukan Lunas Bulan Ini, Total Tunggakan Aktif, dan Bukti Transfer Menunggu Verifikasi.
   - Grafik Arus Kas 6 Bulan Terakhir (`fl_chart`) membandingkan Pemasukan (`invoices` lunas) vs Pengeluaran (`expenses`) dengan tampilan empty state yang tetap elegan jika data masih baru.
   - Bagian "Perlu Tindakan Segera" (bukti bayar menunggu ACC, tagihan menunggak, keluhan kerusakan berstatus `pending`).
   - Dukung `RefreshIndicator` (pull-to-refresh).
2. **Manajemen Kamar & Fasilitas (`lib/features/room_management/`):**
   - Filter dinamis berdasarkan Lantai (diambil dari daftar lantai unik yang dimiliki pemilik) dan Status (`Semua`, `Tersedia`, `Terisi`, `Perbaikan`).
   - Tampilan Grid Kartu Kamar visual dengan indikator warna status, nomor kamar, tipe, harga bulanan, ringkasan ikon fasilitas, dan nama penghuni aktif jika terisi.
   - Jika belum ada kamar (kost baru), tampilkan `EmptyStateView` dengan tombol besar "+ Tambah Kamar Pertama".
   - Form **Tambah / Edit / Hapus Kamar**: nomor kamar, lantai, tipe kamar, luas (m²), chip pilih fasilitas (AC, KM Dalam, Kasur, Lemari, Meja Belajar, WiFi, Token Listrik, Water Heater, Parkir Beratap + input fasilitas kustom), harga bulanan/6 bulan/tahunan, toggle `allowTwoPeople` + `extraPersonFee`, status kamar, catatan, serta **Upload Foto Kamar** langsung ke bucket `kost-public-media`.
3. **Manajemen Penghuni (`lib/features/tenant_management/`):**
   - Daftar penghuni aktif (serta tab riwayat penghuni yang sudah check-out) dengan kolom pencarian nama/kamar.
   - Form **Check-In Penghuni Baru**: pilih kamar `available`, isi nama, nomor WA, kontak darurat, tanggal masuk, tanggal jatuh tempo (1–28), durasi sewa, jumlah penghuni (1/2), deposit, dan opsional **Upload Foto KTP** ke bucket privat `kost-private-docs`.
   - Submit memanggil RPC atomik `check_in_tenant`, lalu tampilkan **Dialog Sukses Check-in** yang menonjolkan **Kode Akses (`KST-XXXXXX`)** lengkap dengan tombol **"Salin Kode"** dan **"Kirim Kode ke WhatsApp Penghuni"**.
   - Halaman Detail Penghuni: tampilkan profil, pratinjau Foto KTP menggunakan `PrivateImagePreview` (Signed URL), kode akses, riwayat tagihan penghuni tersebut, dan tombol **"Check-Out Penghuni"** (memanggil RPC `check_out_tenant` setelah konfirmasi).

Jalankan `flutter analyze` dan pastikan nol error serta bebas overflow.
```

---

### Tahap 4 — Tagihan Massal, Verifikasi Pembayaran (Lunas/DP), WhatsApp, Kwitansi PDF & Laba Rugi
* **Model:** `Claude Sonnet 5.5` atau `Gemini 4 Neon` *(Reasoning: Medium)*

```text
Lanjutkan proyek KostUs dengan membangun modul keuangan komersial lengkap di `lib/features/billing_finance/` dan generator dokumen di `lib/core/utils/`.

Kerjakan Tahap 4:
1. **Halaman Manajemen Tagihan Pemilik (`billing_screen.dart`):**
   - Tab filter nyata: `Menunggu Verifikasi` (dengan badge angka), `Belum Bayar & Menunggak`, `DP / Cicilan`, `Lunas`, dan `Semua`.
   - Tombol **"Buat Tagihan Massal"**: bottom sheet memilih Tahun, Bulan, label periode (misal "Desember 2026"), serta biaya utilitas default (mengambil nilai awal dari `kost_profiles.default_*_fee` dan bisa diubah) -> memanggil RPC `generate_monthly_invoices` lalu menampilkan jumlah tagihan baru yang berhasil dibuat.
   - Tombol **"Buat Tagihan Satuan"** untuk tagihan khusus/penghuni baru di luar jadwal massal.
   - **Layar Detail & Verifikasi Pembayaran (`invoice_detail_owner_screen.dart`):**
     - Menampilkan rincian lengkap (sewa, listrik, air, WiFi, biaya lain, denda, total, sudah dibayar, sisa bayar).
     - Menampilkan foto bukti transfer yang diunggah penghuni via `PrivateImagePreview` (Signed URL, bisa diklik untuk zoom layar penuh).
     - Pemilik dapat memverifikasi dengan 3 opsi nyata melalui RPC `verify_invoice_payment`:
       1) **Setujui Lunas Penuh** (pilih metode: Transfer / QRIS / Tunai).
       2) **Catat Pembayaran Sebagian / DP** (input nominal yang diterima -> status menjadi `partial`, sisa otomatis terhitung).
       3) **Tolak Bukti Transfer** (wajib isi alasan penolakan agar tampil di HP penghuni).
     - Pemilik juga dapat langsung menandai **Bayar Tunai Lunas** untuk penghuni yang membayar *cash* di tempat.
   - **1-Klik Kirim Pengingat WhatsApp:** Pada setiap tagihan belum lunas/menunggak, tombol WA membuka pesan terformat rapi berisi nama penghuni, kamar, periode, total tagihan, tenggat, dan info rekening dari `KostProfile`.
2. **Generator Kwitansi Digital PDF (`lib/core/utils/receipt_pdf_generator.dart`):**
   - Buat layout Kwitansi Resmi komersial (paket `pdf` & `printing`) yang memuat nama & alamat kost dari `KostProfile`, nomor kwitansi, stempel "LUNAS" (atau "PEMBAYARAN SEBAGIAN / DP"), data penghuni & kamar, tabel rincian biaya lengkap, nominal dibayar, metode bayar, dan tanggal pelunasan.
   - Tombol **"Pratinjau / Cetak / Bagikan Kwitansi PDF"** langsung tersedia di setiap tagihan lunas/DP.
3. **Pembukuan Pengeluaran & Laporan Laba Rugi (`finance_report_screen.dart`):**
   - Filter per bulan/tahun atau keseluruhan.
   - Kartu ringkasan: Total Pemasukan (dari `paid_amount` tagihan), Total Pengeluaran (dari `expenses`), dan **Laba Bersih**.
   - Daftar Pengeluaran Operasional + Form **Tambah / Hapus Pengeluaran** (kategori: Listrik, Air, WiFi, Perawatan, Kebersihan, Pajak, Lainnya; nominal; tanggal; catatan; opsional upload foto nota ke `kost-private-docs`).
   - Tombol **Ekspor Laporan Laba Rugi PDF** (`lib/core/utils/finance_report_pdf_generator.dart`) yang merangkum daftar pemasukan, daftar pengeluaran, dan laba bersih periode terpilih untuk arsip pemilik kost.

Jalankan `flutter analyze` dan pastikan nol error.
```

---

### Tahap 5 — Portal Penghuni Lengkap, Keluhan Kerusakan & Pengaturan Akses Penuh Pemilik
* **Model:** `Claude Sonnet 5.5` atau `Gemini 4 Hydrogen` *(Reasoning: Medium)*

```text
Lanjutkan proyek KostUs dengan melengkapi seluruh sisi Penghuni Kost, sistem keluhan kerusakan dua arah, dan Pengaturan Akses Penuh Pemilik.

Kerjakan Tahap 5:
1. **Portal Penghuni Kost (`lib/features/tenant_portal/` + `lib/shared/providers/tenant_providers.dart`):**
   - **Beranda Penghuni:** Header sapaan nama penghuni + nama kost & nomor kamar; Kartu Tagihan Aktif yang menonjolkan total tagihan, sisa bayar (jika DP), status, hitung mundur tenggat (`Jatuh tempo 3 hari lagi` / `Telat X hari`), alasan penolakan jika bukti sebelumnya ditolak, dan tombol **"Bayar Sekarang"**. Di bawahnya tampilkan pintasan **"Lapor Kerusakan"**, **"Chat Pemilik (WA)"**, dan daftar **Pengumuman Terbaru** (yang di-pin tampil paling atas).
   - **Halaman Tagihan & Pembayaran Penghuni:** Tab `Tagihan Aktif` dan `Riwayat Lunas`. Saat klik tagihan aktif, tampilkan rincian lengkap, kartu rekening pemilik (Nama Bank, No. Rekening + tombol Salin, Atas Nama), gambar **QRIS Pemilik** (jika pemilik sudah mengunggahnya, bisa diperbesar), dan tombol **"Unggah Bukti Transfer"** (ambil foto dari kamera/galeri -> upload ke `kost-private-docs` path `{kostId}/payments/{authUserId}/{uuid}.jpg` -> update invoice status menjadi `pending_verification`). Pada tab `Riwayat Lunas`, sediakan tombol **"Unduh / Bagikan Kwitansi PDF"** yang menggunakan `receipt_pdf_generator.dart`.
   - **Halaman Kamar Saya:** Galeri foto kamar (dari `rooms.photo_urls_json`), nomor kamar, lantai, tipe, luas, badge seluruh fasilitas kamar, info sewa & tanggal masuk, serta daftar **Tata Tertib Kost** dari `KostProfile`.
   - **Profil Penghuni:** Informasi akun, kontak darurat, info kost, dan tombol Logout.
2. **Sistem Keluhan & Perbaikan Kamar (`lib/features/maintenance/`):**
   - **Tampilan Penghuni:** Daftar tiket kerusakan yang pernah dikirim + tombol **"+ Lapor Kerusakan"** (judul, deskripsi, prioritas Rendah/Sedang/Tinggi, dan upload foto kerusakan ke `kost-private-docs` path `{kostId}/tickets/{authUserId}/{uuid}.jpg`). Menampilkan status real-time dan catatan balasan dari pemilik.
   - **Tampilan Pemilik:** Daftar semua keluhan dari seluruh kamar dengan filter status (`Menunggu`, `Diproses`, `Selesai`), pratinjau foto kerusakan (Signed URL), serta form ubah status + tulis catatan pengerjaan untuk penghuni.
3. **Pengaturan Akses Penuh Pemilik (`lib/features/owner_settings/`):**
   - Menu pengaturan lengkap yang langsung mengubah data di `kost_profiles`:
     - **Profil & Branding Kost:** Edit nama kost, alamat, nama pemilik, nomor WA, dan upload/ganti logo kost ke `kost-public-media`.
     - **Rekening & QRIS Pembayaran:** Edit nama bank, nomor rekening, atas nama, dan upload/ganti gambar QRIS ke `kost-public-media`.
     - **Aturan Tagihan & Denda:** Atur nominal denda keterlambatan per hari dan biaya utilitas default (listrik, air, WiFi) untuk mempercepat tagihan massal.
     - **Kelola Tata Tertib Kost:** Tambah, edit, dan hapus poin aturan kost (`rules_json`).
     - **Kelola Pengumuman Kost:** Buat pengumuman baru, toggle *Pin*, dan hapus pengumuman (`announcements`).
     - **Akun & Keluar:** Ubah password akun pemilik dan tombol Logout.

Jalankan `flutter analyze` dan pastikan nol error.
```

---

### Tahap 6 — Sinkronisasi Realtime Antar HP, Production Hardening & Audit Siap Jual
* **Model:** `Claude Opus 5.5` atau `Gemini 4 Carbon` *(Reasoning: High)* — lalu gunakan `Orchestrator` jika ada *cleanup* lintas banyak file.

```text
Lakukan hardening kualitas produksi pada aplikasi KostUs agar stabil, responsif secara real-time di 2 perangkat berbeda (HP Pemilik & HP Penghuni), dan siap di-build untuk dijual secara komersial.

Kerjakan Tahap 6:
1. **Integrasi Supabase Realtime (`lib/shared/providers/`):**
   - Pasang listener `Supabase.instance.client.channel(...)` pada tabel `rooms`, `invoices`, `maintenance_tickets`, dan `announcements` yang difilter per `kost_id`.
   - Pastikan saat Pemilik menerbitkan tagihan / memverifikasi pembayaran / membuat pengumuman / memperbarui status keluhan, layar HP Penghuni langsung memperbarui data otomatis tanpa perlu restart aplikasi; begitu juga saat Penghuni mengunggah bukti transfer atau mengirim keluhan baru, Dashboard Pemilik langsung ter-update otomatis.
   - Pastikan semua channel Realtime dibersihkan (`removeChannel`) saat logout atau provider di-dispose agar tidak terjadi kebocoran memori.
2. **Penanganan Error, Jaringan & Validasi Komersial:**
   - Tambahkan banner/snackbar ramah berbahasa Indonesia saat koneksi internet terputus atau timeout.
   - Pastikan seluruh tombol submit memiliki *loading lock* agar tidak terjadi dobel klik / dobel simpan.
   - Pastikan format nomor WhatsApp otomatis dinormalisasi (misal `0812...` otomatis diubah ke `62812...`) sebelum membuka `wa.me`.
   - Cek izin Android (`android/app/src/main/AndroidManifest.xml`): tambahkan permission `INTERNET`, query intent untuk membuka `https` / `wa.me` (`<queries>`), serta konfigurasi yang diperlukan `image_picker` dan `printing`.
3. **Audit Kode Menyeluruh:**
   - Pastikan tidak ada sisa data dummy, tidak ada hardcoded credentials, tidak ada placeholder `TODO` yang membuat fitur mati, dan tidak ada bug layout di layar kecil (360dp).
   - Jalankan `flutter analyze` dan perbaiki hingga 0 error dan 0 warning kritis.
```

---

## 3. Checklist Pengujian Wajib Pada 2 HP Sebelum Dijual ke Pembeli

Sebelum menyerahkan APK ke pemilik kost pertama, lakukan simulasi transaksi riil menggunakan **2 perangkat terpisah** (atau 1 HP Android + 1 Mobile Preview Simulator):

1. **HP 1 (Pemilik):** Daftar akun Pemilik → isi Profil Kost, Rekening, & upload QRIS → tambah 2 kamar + upload foto kamar.
2. **HP 1 (Pemilik):** Check-in penghuni ke Kamar 101 + foto KTP → salin **Kode Akses (`KST-XXXXXX`)**.
3. **HP 2 (Penghuni):** Daftar akun Penghuni → masukkan Kode Akses → pastikan otomatis masuk ke kamar 101 dengan detail fasilitas & foto yang sama.
4. **HP 1 (Pemilik):** Klik **Buat Tagihan Massal** → cek di **HP 2** bahwa tagihan langsung muncul otomatis (*Realtime*).
5. **HP 2 (Penghuni):** Buka tagihan, lihat rekening/QRIS Pemilik, lalu **Unggah Bukti Transfer** → cek di **HP 1** bahwa badge *Menunggu Verifikasi* langsung bertambah.
6. **HP 1 (Pemilik):** Buka bukti transfer (pastikan foto terbuka aman via Signed URL), klik **Setujui Lunas** → cek di **HP 2** status berubah jadi **Lunas** dan **Kwitansi PDF** bisa diunduh di kedua HP.
7. **Uji Isolasi Keamanan:** Buat akun Pemilik kedua (Kost B) dan pastikan Kost B sama sekali tidak bisa melihat kamar, penghuni, KTP, maupun tagihan milik Kost A.