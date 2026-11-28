import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/utils/network_health_monitor.dart';
import 'pms_exception.dart';

/// Nama folder standar di dalam bucket Storage KostUs.
///
/// Konvensi path mengikuti kebijakan RLS Storage pada skema SQL:
/// - Publik : `{kostId}/{folder}/{uuid}.{ext}`
/// - Privat : `{kostId}/{folder}/{userId}/{uuid}.{ext}`
abstract final class StorageFolders {
  // Bucket publik `kost-public-media`
  static const String logo = 'logo';
  static const String rooms = 'rooms';
  static const String qris = 'qris';

  // Bucket privat `kost-private-docs`
  static const String ktp = 'ktp';
  static const String receipts = 'receipts';

  /// Folder yang boleh diunggah penghuni (RLS: `payments` & `tickets`).
  static const String payments = 'payments';
  static const String tickets = 'tickets';
}

/// Layanan unggah & akses file Supabase Storage.
///
/// Menerima `Uint8List` (hasil `XFile.readAsBytes()` dari `image_picker`)
/// sehingga kompatibel di Web maupun Android/iOS.
class StorageService {
  StorageService(this._client);

  final SupabaseClient _client;
  static const Uuid _uuid = Uuid();

  static const String publicBucket = 'kost-public-media';
  static const String privateBucket = 'kost-private-docs';

  /// Batas ukuran file sesuai `file_size_limit` bucket (5 MB).
  static const int maxFileSizeBytes = 5 * 1024 * 1024;

  /// Masa berlaku Signed URL (1 jam).
  static const int signedUrlExpirySeconds = 3600;

  /// Cache Signed URL di memori agar tidak membuat URL baru setiap rebuild.
  final Map<String, _SignedUrlCacheEntry> _signedUrlCache = {};

  // ---------------------------------------------------------------------------
  // BUCKET PUBLIK
  // ---------------------------------------------------------------------------

  /// Unggah gambar publik (logo kost, foto kamar, QRIS) dan kembalikan
  /// public URL-nya.
  ///
  /// Path: `{kostId}/{folder}/{uuid}.jpg`
  Future<String> uploadPublicImage({
    required String kostId,
    required String folder,
    required Uint8List bytes,
  }) async {
    final type = _detectFileType(bytes, allowPdf: false);
    final path = '${_segment(kostId)}/${_segment(folder)}/${_uuid.v4()}.${type.extension}';
    await _upload(publicBucket, path, bytes, type.mimeType);
    return _client.storage.from(publicBucket).getPublicUrl(path);
  }

  // ---------------------------------------------------------------------------
  // BUCKET PRIVAT
  // ---------------------------------------------------------------------------

  /// Unggah dokumen sensitif (KTP, bukti transfer, foto keluhan, nota) ke
  /// bucket privat dan kembalikan **path** file (bukan URL).
  ///
  /// Path: `{kostId}/{folder}/{userId}/{uuid}.jpg`
  ///
  /// [userId] default = `auth.uid()` pengguna yang sedang login. Untuk
  /// penghuni, segmen ini WAJIB sama dengan `auth.uid()` (kebijakan RLS).
  Future<String> uploadPrivateDocument({
    required String kostId,
    required String folder,
    required Uint8List bytes,
    String? userId,
  }) async {
    final uid = userId ?? _client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) {
      throw const PmsException(
        'Sesi Anda telah berakhir. Silakan masuk kembali sebelum mengunggah file.',
        code: 'no_session',
      );
    }
    final type = _detectFileType(bytes, allowPdf: true);
    final path = '${_segment(kostId)}/${_segment(folder)}/${_segment(uid)}/'
        '${_uuid.v4()}.${type.extension}';
    await _upload(privateBucket, path, bytes, type.mimeType);
    return path;
  }

  /// Buat Signed URL (default berlaku 1 jam) untuk file di bucket privat.
  ///
  /// Hasil di-cache dan diperbarui otomatis 5 menit sebelum kedaluwarsa.
  Future<String> getSignedUrl(
    String path, {
    int expiresInSeconds = signedUrlExpirySeconds,
  }) async {
    final cleanPath = path.trim();
    if (cleanPath.isEmpty) {
      throw const PmsException('Path file tidak valid.', code: 'invalid_path');
    }

    final cached = _signedUrlCache[cleanPath];
    if (cached != null && cached.isValid) return cached.url;

    try {
      final url = await _client.storage
          .from(privateBucket)
          .createSignedUrl(cleanPath, expiresInSeconds);
      NetworkHealthMonitor.instance.reportOnline();
      final safetyMargin = expiresInSeconds > 600 ? 300 : expiresInSeconds ~/ 5;
      _signedUrlCache[cleanPath] = _SignedUrlCacheEntry(
        url,
        DateTime.now().add(Duration(seconds: expiresInSeconds - safetyMargin)),
      );
      return url;
    } catch (e) {
      final mapped = PmsErrorMapper.map(e);
      NetworkHealthMonitor.instance.reportErrorCode(mapped.code);
      throw mapped;
    }
  }

  /// Unduh isi file privat (mis. untuk disematkan ke Kwitansi PDF).
  Future<Uint8List> downloadPrivate(String path) async {
    try {
      return await _client.storage.from(privateBucket).download(path);
    } catch (e) {
      throw PmsErrorMapper.map(e);
    }
  }

  // ---------------------------------------------------------------------------
  // HAPUS FILE
  // ---------------------------------------------------------------------------

  /// Hapus file publik berdasarkan public URL atau path-nya.
  Future<void> deletePublicFile(String urlOrPath) async {
    final path = publicPathFromUrl(urlOrPath) ?? urlOrPath;
    await _remove(publicBucket, path);
  }

  /// Hapus file privat berdasarkan path-nya.
  Future<void> deletePrivateFile(String path) async {
    _signedUrlCache.remove(path);
    await _remove(privateBucket, path);
  }

  /// Ekstrak path objek dari public URL bucket `kost-public-media`.
  /// Mengembalikan `null` jika URL bukan milik bucket publik.
  static String? publicPathFromUrl(String url) {
    const marker = '/storage/v1/object/public/$publicBucket/';
    final index = url.indexOf(marker);
    if (index < 0) return null;
    final rawPath = url.substring(index + marker.length).split('?').first;
    return Uri.decodeComponent(rawPath);
  }

  /// Bersihkan cache Signed URL (panggil saat logout).
  void clearCache() => _signedUrlCache.clear();

  // ---------------------------------------------------------------------------
  // INTERNAL
  // ---------------------------------------------------------------------------

  Future<void> _upload(
    String bucket,
    String path,
    Uint8List bytes,
    String mimeType,
  ) async {
    if (bytes.isEmpty) {
      throw const PmsException('File kosong atau gagal dibaca.', code: 'empty_file');
    }
    if (bytes.lengthInBytes > maxFileSizeBytes) {
      throw const PmsException(
        'Ukuran file terlalu besar. Maksimal 5 MB per file.',
        code: '413',
      );
    }
    try {
      await _client.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(
              contentType: mimeType,
              cacheControl: '3600',
              upsert: false,
            ),
          );
      NetworkHealthMonitor.instance.reportOnline();
    } catch (e) {
      final mapped = PmsErrorMapper.map(e);
      NetworkHealthMonitor.instance.reportErrorCode(mapped.code);
      throw mapped;
    }
  }

  Future<void> _remove(String bucket, String path) async {
    if (path.trim().isEmpty) return;
    try {
      await _client.storage.from(bucket).remove([path]);
    } catch (e) {
      throw PmsErrorMapper.map(e);
    }
  }

  /// Cegah karakter `/` atau `..` disisipkan ke segmen path.
  static String _segment(String value) {
    final cleaned = value.trim().replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '');
    if (cleaned.isEmpty) {
      throw const PmsException('Path penyimpanan tidak valid.', code: 'invalid_path');
    }
    return cleaned;
  }

  /// Deteksi tipe file dari magic bytes agar MIME sesuai `allowed_mime_types`
  /// bucket (JPEG, PNG, WEBP, dan PDF khusus bucket privat).
  static _FileType _detectFileType(Uint8List bytes, {required bool allowPdf}) {
    bool startsWith(List<int> signature, [int offset = 0]) {
      if (bytes.length < offset + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) return false;
      }
      return true;
    }

    if (startsWith([0xFF, 0xD8, 0xFF])) return _FileType.jpeg;
    if (startsWith([0x89, 0x50, 0x4E, 0x47])) return _FileType.png;
    if (startsWith([0x52, 0x49, 0x46, 0x46]) && startsWith([0x57, 0x45, 0x42, 0x50], 8)) {
      return _FileType.webp;
    }
    if (allowPdf && startsWith([0x25, 0x50, 0x44, 0x46])) return _FileType.pdf;

    throw PmsException(
      allowPdf
          ? 'Format file tidak didukung. Gunakan JPG, PNG, WEBP, atau PDF.'
          : 'Format gambar tidak didukung. Gunakan JPG, PNG, atau WEBP.',
      code: 'unsupported_type',
    );
  }
}

enum _FileType {
  jpeg('jpg', 'image/jpeg'),
  png('png', 'image/png'),
  webp('webp', 'image/webp'),
  pdf('pdf', 'application/pdf');

  const _FileType(this.extension, this.mimeType);
  final String extension;
  final String mimeType;
}

class _SignedUrlCacheEntry {
  _SignedUrlCacheEntry(this.url, this.validUntil);
  final String url;
  final DateTime validUntil;
  bool get isValid => DateTime.now().isBefore(validUntil);
}
