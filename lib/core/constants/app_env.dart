/// Konfigurasi lingkungan (environment) KostUs untuk koneksi Supabase.
///
/// Prioritas pembacaan nilai:
/// 1. `--dart-define` saat run/build (DISARANKAN untuk rilis komersial):
///    ```bash
///    flutter run \
///      --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co \
///      --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
///    ```
/// 2. Konstanta fallback [_devSupabaseUrl] dan [_devSupabaseAnonKey] di bawah
///    (HANYA untuk development lokal).
abstract final class AppEnv {
  // ---------------------------------------------------------------------------
  // FALLBACK DEVELOPMENT LOKAL
  // ---------------------------------------------------------------------------
  // Isi kedua konstanta ini dengan nilai dari dashboard Supabase Anda:
  //   Project Settings → API → "Project URL" dan "anon public" key.
  //
  // PENTING:
  // - Anon key memang aman berada di aplikasi klien karena seluruh akses data
  //   dilindungi Row Level Security (RLS). JANGAN PERNAH menaruh
  //   `service_role` key di sini.
  // - Untuk build rilis yang dijual ke pembeli, kosongkan kembali konstanta ini
  //   dan gunakan `--dart-define` agar setiap pembeli memakai proyek Supabase
  //   masing-masing.
  static const String _devSupabaseUrl = ''; // contoh: 'https://abcd1234.supabase.co'
  static const String _devSupabaseAnonKey = ''; // contoh: 'eyJhbGciOiJIUzI1NiIsInR5cCI6...'

  /// URL proyek Supabase.
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: _devSupabaseUrl,
  );

  /// Anon (public) key proyek Supabase.
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: _devSupabaseAnonKey,
  );

  /// `true` jika URL & anon key sudah terisi dengan format yang valid.
  static bool get isConfigured {
    final uri = Uri.tryParse(supabaseUrl.trim());
    return supabaseAnonKey.trim().isNotEmpty &&
        uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  /// Pesan bantuan berbahasa Indonesia jika konfigurasi belum lengkap.
  static String get configurationHint =>
      'Konfigurasi Supabase belum diisi.\n\n'
      'Jalankan aplikasi dengan:\n'
      '--dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co\n'
      '--dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY\n\n'
      'atau isi konstanta fallback di lib/core/constants/app_env.dart '
      'untuk development lokal.';
}
