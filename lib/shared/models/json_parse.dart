import '../../core/utils/date_helper.dart';

/// Penanda internal untuk `copyWith` agar field nullable dapat diset ke `null`
/// secara eksplisit (berbeda dengan "tidak diubah").
///
/// Contoh: `kost.copyWith(logoUrl: null)` menghapus logo, sedangkan
/// `kost.copyWith()` mempertahankan logo lama.
const Object unset = _Unset();

class _Unset {
  const _Unset();
}

/// Helper parsing JSON dari PostgREST yang toleran terhadap tipe data.
abstract final class JsonParse {
  static String string(Object? value, [String fallback = '']) {
    if (value == null) return fallback;
    return value.toString();
  }

  static String? stringOrNull(Object? value) {
    if (value == null) return null;
    final text = value.toString();
    return text.isEmpty ? null : text;
  }

  static int integer(Object? value, [int fallback = 0]) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value.toString()) ??
        double.tryParse(value.toString())?.round() ??
        fallback;
  }

  static double decimal(Object? value, [double fallback = 0]) {
    if (value == null) return fallback;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? fallback;
  }

  static bool boolean(Object? value, [bool fallback = false]) {
    if (value == null) return fallback;
    if (value is bool) return value;
    final text = value.toString().toLowerCase();
    if (text == 'true' || text == 't' || text == '1') return true;
    if (text == 'false' || text == 'f' || text == '0') return false;
    return fallback;
  }

  /// Kolom `TIMESTAMPTZ` wajib (fallback: sekarang).
  static DateTime timestamp(Object? value) =>
      DateHelper.parseDbTimestamp(value) ?? DateTime.now();

  static DateTime? timestampOrNull(Object? value) =>
      DateHelper.parseDbTimestamp(value);

  /// Kolom `DATE` wajib (fallback: hari ini).
  static DateTime date(Object? value) =>
      DateHelper.parseDbDate(value) ?? DateHelper.today();

  static DateTime? dateOrNull(Object? value) => DateHelper.parseDbDate(value);

  /// Kolom `JSONB` berisi array string.
  static List<String> stringList(Object? value) {
    if (value is List) {
      return value
          .where((e) => e != null)
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList(growable: false);
    }
    return const [];
  }

  /// Ambil objek relasi hasil embed PostgREST (mis. `rooms(*)`).
  /// Mendukung bentuk objek tunggal maupun list berisi satu objek.
  static Map<String, dynamic>? relation(Object? value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.isNotEmpty && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    return null;
  }
}
