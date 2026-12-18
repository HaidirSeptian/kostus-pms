import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/constants/app_env.dart';

/// Exception tunggal untuk seluruh lapisan data KostUs dengan pesan ramah
/// berbahasa Indonesia yang siap ditampilkan ke pengguna.
class PmsException implements Exception {
  const PmsException(
    this.message, {
    this.code,
    this.rawMessage,
    this.cause,
  });

  /// Pesan ramah pengguna (Bahasa Indonesia).
  final String message;

  /// Kode error teknis (mis. kode PostgreSQL `23505`, `42883`, `PGRST202`).
  final String? code;

  /// Pesan teknis asli dari server (mis. `PostgrestException.message`).
  final String? rawMessage;

  /// Exception asli untuk keperluan logging.
  final Object? cause;

  /// Pesan lengkap beserta kode & pesan asli server untuk diagnostik cepat.
  String get diagnosticMessage {
    final causeObj = cause;
    if (causeObj is PostgrestException) {
      return '$message\n[${causeObj.code ?? '-'}] ${causeObj.message}';
    }
    if (code != null && rawMessage != null && rawMessage != message) {
      return '$message\n[$code] $rawMessage';
    }
    return message;
  }

  @override
  String toString() => message;
}

/// Pemeta exception teknis (Postgrest, Storage, Auth, jaringan) menjadi
/// [PmsException] dengan pesan Bahasa Indonesia.
abstract final class PmsErrorMapper {
  static PmsException map(Object error) {
    if (error is PmsException) return error;
    if (error is PostgrestException) return fromPostgrest(error);
    if (error is StorageException) return fromStorage(error);
    if (error is AuthException) return fromAuth(error);
    if (error is TimeoutException) {
      return PmsException(
        'Koneksi ke server terlalu lama. Periksa jaringan internet Anda lalu coba lagi.',
        code: 'timeout',
        cause: error,
      );
    }
    if (_isNetworkError(error)) {
      return PmsException(
        'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
        code: 'network',
        cause: error,
      );
    }
    if (error is FormatException) {
      return PmsException(
        'Format data dari server tidak sesuai. Silakan coba lagi.',
        code: 'format',
        cause: error,
      );
    }
    return PmsException(
      'Terjadi kesalahan tak terduga. Silakan coba lagi.',
      cause: error,
    );
  }

  static bool _isNetworkError(Object error) =>
      _isNetworkErrorText('${error.runtimeType} $error');

  static bool _isNetworkErrorText(String raw) {
    final text = raw.toLowerCase();
    return text.contains('socketexception') ||
        text.contains('clientexception') ||
        text.contains('failed host lookup') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('connection closed') ||
        text.contains('network is unreachable') ||
        text.contains('xmlhttprequest error') ||
        text.contains('failed to fetch') ||
        text.contains('err_name_not_resolved');
  }

  /// Mapping kode error PostgreSQL / PostgREST.
  static PmsException fromPostgrest(PostgrestException e) {
    final code = e.code ?? '';
    final message = e.message;
    final detail = '${e.details ?? ''} ${e.hint ?? ''} $message'.toLowerCase();

    String friendly;
    switch (code) {
      // RAISE EXCEPTION dari fungsi RPC — pesannya sudah berbahasa Indonesia.
      case 'P0001':
        friendly = message;
      case '23505':
        if (detail.contains('room_number')) {
          friendly = 'Nomor kamar tersebut sudah digunakan di kost ini.';
        } else if (detail.contains('invite_code')) {
          friendly = 'Kode akses bentrok. Silakan ulangi proses.';
        } else if (detail.contains('invoice_number')) {
          friendly = 'Nomor tagihan sudah digunakan. Silakan coba lagi.';
        } else {
          friendly = 'Data yang sama sudah terdaftar.';
        }
      case '23503':
        friendly =
            'Data ini masih terhubung dengan data lain sehingga tidak dapat diproses.';
      case '23502':
        friendly = 'Ada kolom wajib yang belum diisi.';
      case '23514':
        friendly = _checkViolationMessage(detail);
      case '22P02':
      case '22007':
      case '22008':
        friendly = 'Format data tidak valid. Periksa kembali isian Anda.';
      case '22003':
        friendly = 'Nominal terlalu besar untuk disimpan.';
      case '42501':
        if (detail.contains('permission denied for') ||
            detail.contains('grant ')) {
          friendly =
              'Izin akses tabel database belum aktif (42501). Jalankan file SQL '
              '002_fix_rpc_functions.sql di Supabase SQL Editor lalu coba lagi.';
        } else {
          friendly =
              'Akses ditolak. Anda tidak memiliki izin untuk melakukan tindakan ini.';
        }
      case '401':
      case '403':
        if (detail.contains('jwt') ||
            detail.contains('bad_jwt') ||
            detail.contains('token') ||
            detail.contains('session') ||
            detail.contains('expired')) {
          friendly =
              'Sesi login Anda tidak valid atau berasal dari proyek lama. '
              'Klik Keluar & Masuk Ulang.';
        } else if (detail.contains('api key') || detail.contains('apikey')) {
          friendly =
              'Kunci API Supabase ditolak server (kode $code). '
              'Periksa konfigurasi URL & kunci di app_env.dart.';
        } else if (detail.contains('permission denied') ||
            detail.contains('row-level security')) {
          friendly =
              'Izin akses database ditolak (kode $code). Jalankan file SQL '
              '002_fix_rpc_functions.sql di Supabase SQL Editor atau masuk ulang.';
        } else {
          friendly =
              'Permintaan ditolak oleh server (kode $code). Kemungkinan sesi '
              'berasal dari proyek lama, izin tabel belum dijalankan, atau akses '
              'diblokir server.';
        }
      case '42P01':
      case '42703':
        friendly =
            'Struktur database belum sesuai. Pastikan migrasi SQL KostUs sudah dijalankan.';
      case '42883':
        friendly =
            'Fungsi internal database belum diperbarui. Jalankan file SQL '
            '002_fix_rpc_functions.sql di Supabase SQL Editor.';
      case 'PGRST202':
        friendly =
            'Fungsi server belum tersedia di skema PostgREST. Jalankan file SQL '
            '002_fix_rpc_functions.sql di Supabase SQL Editor.';
      case 'PGRST116':
        friendly = 'Data tidak ditemukan atau Anda tidak memiliki akses.';
      case 'PGRST301':
      case 'PGRST302':
        friendly = 'Sesi Anda telah berakhir. Silakan masuk kembali.';
      case '40001':
      case '40P01':
        friendly = 'Server sedang sibuk memproses data yang sama. Silakan coba lagi.';
      default:
        if (detail.contains('permission denied')) {
          friendly =
              'Izin akses tabel database belum aktif. Jalankan file SQL '
              '002_fix_rpc_functions.sql di Supabase SQL Editor.';
        } else if (detail.contains('row-level security')) {
          friendly =
              'Akses ditolak. Anda tidak memiliki izin untuk mengubah data ini.';
        } else if (detail.contains('jwt')) {
          friendly = 'Sesi Anda telah berakhir. Silakan masuk kembali.';
        } else {
          friendly =
              'Terjadi kesalahan pada server${code.isEmpty ? '' : ' (kode $code)'}. '
              'Silakan coba lagi.';
        }
    }
    final rawParts = <String>[
      if (message.trim().isNotEmpty) message.trim(),
      if (e.hint != null && e.hint!.trim().isNotEmpty) e.hint!.trim(),
    ];
    return PmsException(
      friendly,
      code: code,
      rawMessage: rawParts.isEmpty ? null : rawParts.join(' • '),
      cause: e,
    );
  }

  static String _checkViolationMessage(String detail) {
    if (detail.contains('billing_day')) {
      return 'Tanggal jatuh tempo harus antara 1 sampai 28.';
    }
    if (detail.contains('occupants_count')) {
      return 'Jumlah penghuni per kamar maksimal 2 orang.';
    }
    if (detail.contains('amount') || detail.contains('fee') || detail.contains('price')) {
      return 'Nominal tidak valid. Pastikan nominal tidak bernilai negatif.';
    }
    if (detail.contains('status')) return 'Status yang dipilih tidak valid.';
    return 'Nilai yang dimasukkan tidak memenuhi aturan. Periksa kembali isian Anda.';
  }

  /// Mapping error Supabase Storage.
  static PmsException fromStorage(StorageException e) {
    final status = e.statusCode ?? '';
    final text = '${e.message} ${e.error ?? ''}'.toLowerCase();
    String friendly;
    if (status == '413' || text.contains('too large') || text.contains('size')) {
      friendly = 'Ukuran file terlalu besar. Maksimal 5 MB per file.';
    } else if (text.contains('mime') || text.contains('invalid_mime_type') || status == '415') {
      friendly = 'Format file tidak didukung. Gunakan JPG, PNG, WEBP, atau PDF.';
    } else if (status == '403' ||
        status == '401' ||
        text.contains('row-level security') ||
        text.contains('unauthorized')) {
      friendly = 'Akses penyimpanan ditolak. Anda tidak memiliki izin untuk file ini.';
    } else if (status == '404' || text.contains('not found')) {
      friendly = 'File tidak ditemukan di penyimpanan.';
    } else if (status == '409' || text.contains('already exists')) {
      friendly = 'File dengan nama yang sama sudah ada. Silakan coba lagi.';
    } else {
      friendly = 'Gagal memproses file. Silakan coba lagi.';
    }
    return PmsException(friendly, code: status.isEmpty ? null : status, cause: e);
  }

  /// Mapping error Supabase Auth.
  static PmsException fromAuth(AuthException e) {
    final text = '${e.code ?? ''} ${e.statusCode ?? ''} ${e.message}'.toLowerCase();
    final host = Uri.tryParse(AppEnv.supabaseUrl)?.host ?? AppEnv.supabaseUrl;
    String friendly;
    var mappedCode = e.code ?? e.statusCode;

    if (e is AuthRetryableFetchException || _isNetworkErrorText(text)) {
      if (text.contains('database error saving new user')) {
        friendly =
            'Server gagal menyimpan profil pengguna baru. Pastikan migrasi SQL '
            '001_kostus_pms_schema.sql sudah dijalankan di Supabase.';
        mappedCode ??= 'db_trigger_error';
      } else if (text.contains('timeout') || text.contains('timed out')) {
        friendly =
            'Koneksi ke server Supabase ($host) terlalu lama. Periksa jaringan '
            'internet atau status proyek Supabase Anda.';
        mappedCode = 'timeout';
      } else {
        friendly =
            'Tidak dapat terhubung ke server Supabase ($host). Pastikan koneksi '
            'internet aktif dan proyek Supabase belum terhapus/jeda.';
        mappedCode = 'network';
      }
    } else if (text.contains('invalid login') ||
        text.contains('invalid_credentials')) {
      friendly = 'Email atau kata sandi salah.';
    } else if (text.contains('email not confirmed') ||
        text.contains('email_not_confirmed')) {
      friendly = 'Email belum dikonfirmasi. Silakan cek kotak masuk email Anda.';
    } else if (text.contains('already registered') ||
        text.contains('user_already_exists')) {
      friendly = 'Email sudah terdaftar. Silakan masuk atau gunakan email lain.';
    } else if (text.contains('email_address_invalid') ||
        text.contains('unable to validate email')) {
      friendly = 'Format alamat email tidak valid atau ditolak server.';
    } else if (text.contains('signup_disabled') ||
        text.contains('signups not allowed')) {
      friendly =
          'Pendaftaran akun baru sedang dinonaktifkan di pengaturan Supabase Auth.';
    } else if (text.contains('database error saving new user') ||
        text.contains('unexpected_failure')) {
      friendly =
          'Server gagal membuat profil akun baru. Pastikan migrasi SQL '
          '001_kostus_pms_schema.sql sudah dijalankan di Supabase.';
    } else if (text.contains('password') && text.contains('6')) {
      friendly = 'Kata sandi minimal 6 karakter.';
    } else if (text.contains('weak_password')) {
      friendly = 'Kata sandi terlalu lemah. Gunakan kombinasi huruf dan angka.';
    } else if (text.contains('rate limit') ||
        text.contains('over_email_send_rate_limit') ||
        e.statusCode == '429') {
      friendly = 'Terlalu banyak percobaan. Silakan tunggu beberapa saat.';
    } else if (text.contains('jwt') ||
        text.contains('bad_jwt') ||
        text.contains('session')) {
      friendly = 'Sesi Anda telah berakhir atau tidak valid. Silakan masuk kembali.';
    } else {
      final tag = (e.code ?? e.statusCode ?? '').trim();
      friendly = tag.isEmpty
          ? 'Autentikasi gagal. Silakan coba lagi.'
          : 'Autentikasi gagal ($tag). Silakan coba lagi.';
    }

    return PmsException(
      friendly,
      code: mappedCode,
      rawMessage: e.message,
      cause: e,
    );
  }
}
