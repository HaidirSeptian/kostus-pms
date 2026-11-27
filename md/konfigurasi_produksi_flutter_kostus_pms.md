name: kostus
description: "KostUs — Aplikasi Manajemen Kost Komersial (Pemilik Akses Penuh & Penghuni Kost) berbasis Flutter dan Supabase."
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: '>=3.4.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8

  # Backend Cloud Produksi (Auth, PostgreSQL, RLS, Storage, Realtime)
  supabase_flutter: ^2.8.0

  # State Management
  flutter_riverpod: ^2.6.1

  # UI, Tipografi & Format Lokal Indonesia
  google_fonts: ^6.2.1
  intl: ^0.20.2
  cached_network_image: ^3.4.1

  # Grafik Keuangan & Okupansi Dashboard Pemilik
  fl_chart: ^0.70.2

  # Kwitansi Digital PDF & Laporan Keuangan Laba Rugi
  pdf: ^3.11.1
  printing: ^5.13.4

  # Integrasi WhatsApp & Upload Foto Asli (Kamar, KTP, QRIS, Bukti Transfer, Keluhan)
  url_launcher: ^6.3.1
  image_picker: ^1.1.2

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^5.0.0
  flutter_launcher_icons: ^0.14.1

flutter:
  uses-material-design: true

  assets:
    - assets/images/

# Konfigurasi Ikon Aplikasi Komersial KostUs (Android, iOS & Web)
flutter_launcher_icons:
  android: "launcher_icon"
  ios: true
  image_path: "assets/images/logo_kostus.png"
  min_sdk_android: 21
  adaptive_icon_background: "#F8F6F2"
  adaptive_icon_foreground: "assets/images/logo_kostus.png"
  web:
    generate: true
    image_path: "assets/images/logo_kostus.png"
    background_color: "#F8F6F2"
    theme_color: "#0F3D3E"