/// Konfigurasi lingkungan (environment) KostUs untuk koneksi Supabase.
///
/// Prioritas pembacaan nilai:
/// 1. `--dart-define` saat run/build (jika diisi tidak kosong):
///    ```bash
///    flutter build apk --release \
///      --dart-define=SUPABASE_URL=https://puzonkdqmscjofshgimn.supabase.co \
///      --dart-define=SUPABASE_ANON_KEY=sb_publishable_Zzz0NlVhbkvucd0S35JVrA_7qUA52e4
///    ```
/// 2. Konstanta fallback [_devSupabaseUrl] dan [_devSupabaseAnonKey] di bawah.
abstract final class AppEnv {
  // ---------------------------------------------------------------------------
  // FALLBACK DEVELOPMENT & BUILD DEFAULT
  // ---------------------------------------------------------------------------
  // Nilai dari dashboard Supabase: Project Settings → API.
  // Catatan: Gunakan Project URL dasar (tanpa `/rest/v1/`) karena SDK Supabase
  // otomatis menambahkan `/auth/v1`, `/rest/v1`, `/storage/v1`, & `/realtime/v1`.
  static const String _devSupabaseUrl =
      'https://puzonkdqmscjofshgimn.supabase.co';
  static const String _devSupabaseAnonKey =
      'sb_publishable_Zzz0NlVhbkvucd0S35JVrA_7qUA52e4';

  static const String _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String _envSupabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  /// URL proyek Supabase yang sudah dinormalisasi (otomatis kembali ke fallback
  /// bila `--dart-define` kosong, serta membersihkan akhiran `/rest/v1/` atau `/`).
  static String get supabaseUrl {
    final source =
        _envSupabaseUrl.trim().isNotEmpty ? _envSupabaseUrl : _devSupabaseUrl;
    var cleaned = source.trim();
    cleaned = cleaned.replaceFirst(
      RegExp(r'/rest/v1/?$', caseSensitive: false),
      '',
    );
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    return cleaned;
  }

  /// Anon / publishable key proyek Supabase (otomatis kembali ke fallback bila
  /// `--dart-define` kosong).
  static String get supabaseAnonKey {
    final trimmed = _envSupabaseAnonKey.trim();
    return trimmed.isNotEmpty ? trimmed : _devSupabaseAnonKey.trim();
  }

  /// `true` jika URL & anon key sudah terisi dengan format yang valid.
  static bool get isConfigured {
    final uri = Uri.tryParse(supabaseUrl);
    return supabaseAnonKey.isNotEmpty &&
        uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  /// Pesan bantuan berbahasa Indonesia jika konfigurasi belum lengkap.
  static String get configurationHint => 'Konfigurasi Supabase belum diisi.\n\n'
      'Jalankan aplikasi dengan:\n'
      '--dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co\n'
      '--dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY\n\n'
      'atau isi konstanta fallback di lib/core/constants/app_env.dart '
      'untuk development lokal.';
}
