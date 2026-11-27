import 'package:intl/intl.dart';

/// Tingkat urgensi tenggat tagihan, untuk menentukan warna UI.
enum DueSeverity {
  /// Masih lama (> 3 hari).
  safe,

  /// Mendekati tenggat (H-3 sampai H-1).
  approaching,

  /// Jatuh tempo hari ini.
  dueToday,

  /// Sudah melewati tenggat.
  overdue,
}

/// Hasil perhitungan hitung mundur jatuh tempo.
class DueCountdown {
  const DueCountdown({required this.daysRemaining});

  /// Positif = sisa hari menuju tenggat, 0 = hari ini, negatif = terlambat.
  final int daysRemaining;

  bool get isOverdue => daysRemaining < 0;
  bool get isDueToday => daysRemaining == 0;

  /// Jumlah hari keterlambatan (0 jika belum terlambat).
  int get daysLate => isOverdue ? -daysRemaining : 0;

  DueSeverity get severity {
    if (daysRemaining < 0) return DueSeverity.overdue;
    if (daysRemaining == 0) return DueSeverity.dueToday;
    if (daysRemaining <= 3) return DueSeverity.approaching;
    return DueSeverity.safe;
  }

  /// Label ringkas: `H-3`, `Hari ini`, `Telat 2 hari`.
  String get shortLabel {
    if (isOverdue) return 'Telat $daysLate hari';
    if (isDueToday) return 'Hari ini';
    return 'H-$daysRemaining';
  }

  /// Label lengkap: `Jatuh tempo 3 hari lagi`, `Jatuh tempo hari ini`,
  /// `Telat 2 hari`.
  String get longLabel {
    if (isOverdue) return 'Telat $daysLate hari';
    if (isDueToday) return 'Jatuh tempo hari ini';
    if (daysRemaining == 1) return 'Jatuh tempo besok';
    return 'Jatuh tempo $daysRemaining hari lagi';
  }
}

/// Satu pilihan periode tagihan (tahun + bulan).
class BillingPeriod {
  const BillingPeriod({required this.year, required this.month});

  final int year;
  final int month;

  /// Label Indonesia, mis. `Desember 2026`.
  String get label => DateHelper.monthYearLabel(year, month);

  DateTime get firstDay => DateTime(year, month);
  DateTime get lastDay => DateTime(year, month + 1, 0);

  @override
  bool operator ==(Object other) =>
      other is BillingPeriod && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);

  @override
  String toString() => label;
}

/// Utilitas tanggal berformat Indonesia (`id_ID`).
///
/// Pastikan `initializeDateFormatting('id_ID')` sudah dipanggil di `main()`.
abstract final class DateHelper {
  static const String locale = 'id_ID';

  static const List<String> monthNames = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
    'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
  ];

  static const List<String> monthShortNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  /// Waktu "sekarang" yang dapat dioverride (berguna untuk pengujian).
  static DateTime Function() clock = DateTime.now;

  /// Tanggal hari ini tanpa komponen jam.
  static DateTime today() => dateOnly(clock());

  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  // ---------------------------------------------------------------------------
  // FORMAT TAMPILAN
  // ---------------------------------------------------------------------------

  /// `28 Nov 2026`
  static String formatShort(DateTime? date) =>
      date == null ? '-' : DateFormat('d MMM yyyy', locale).format(date.toLocal());

  /// `28 November 2026`
  static String formatMedium(DateTime? date) =>
      date == null ? '-' : DateFormat('d MMMM yyyy', locale).format(date.toLocal());

  /// `Sabtu, 28 November 2026`
  static String formatFull(DateTime? date) => date == null
      ? '-'
      : DateFormat('EEEE, d MMMM yyyy', locale).format(date.toLocal());

  /// `28 Nov 2026, 14:30`
  static String formatDateTime(DateTime? date) => date == null
      ? '-'
      : DateFormat('d MMM yyyy, HH:mm', locale).format(date.toLocal());

  /// `November 2026`
  static String formatMonthYear(DateTime? date) =>
      date == null ? '-' : monthYearLabel(date.year, date.month);

  /// `Desember 2026` dari tahun & bulan (1–12).
  static String monthYearLabel(int year, int month) =>
      '${monthName(month)} $year';

  /// Nama bulan Indonesia (1–12).
  static String monthName(int month) => monthNames[(month - 1).clamp(0, 11)];

  /// Nama bulan singkat Indonesia (1–12), untuk label sumbu grafik.
  static String monthShortName(int month) =>
      monthShortNames[(month - 1).clamp(0, 11)];

  /// Label relatif: `Baru saja`, `5 menit lalu`, `3 jam lalu`, `Kemarin`,
  /// `4 hari lalu`, lalu tanggal pendek.
  static String relative(DateTime? date) {
    if (date == null) return '-';
    final now = clock();
    final diff = now.difference(date.toLocal());
    if (diff.isNegative || diff.inMinutes < 1) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    final days = dateOnly(now).difference(dateOnly(date.toLocal())).inDays;
    if (days == 1) return 'Kemarin';
    if (days < 7) return '$days hari lalu';
    return formatShort(date);
  }

  // ---------------------------------------------------------------------------
  // JATUH TEMPO
  // ---------------------------------------------------------------------------

  /// Hitung mundur menuju [dueDate] dibandingkan hari ini (atau [from]).
  static DueCountdown dueCountdown(DateTime dueDate, {DateTime? from}) {
    final start = dateOnly(from ?? clock());
    final due = dateOnly(dueDate.toLocal());
    // Gunakan UTC agar perhitungan tidak terganggu pergantian DST.
    final days = DateTime.utc(due.year, due.month, due.day)
        .difference(DateTime.utc(start.year, start.month, start.day))
        .inDays;
    return DueCountdown(daysRemaining: days);
  }

  /// Tanggal jatuh tempo pada [year]/[month] untuk tanggal tagih 1–28.
  static DateTime dueDateFor(int year, int month, int billingDay) =>
      DateTime(year, month, billingDay.clamp(1, 28));

  // ---------------------------------------------------------------------------
  // PERIODE TAGIHAN
  // ---------------------------------------------------------------------------

  /// Periode bulan berjalan.
  static BillingPeriod currentPeriod() {
    final now = clock();
    return BillingPeriod(year: now.year, month: now.month);
  }

  /// Daftar pilihan periode bulan, diurutkan dari yang terbaru.
  ///
  /// Default: 2 bulan ke depan sampai 12 bulan ke belakang dari bulan ini.
  static List<BillingPeriod> periodOptions({
    int monthsBack = 12,
    int monthsForward = 2,
    DateTime? anchor,
  }) {
    final base = anchor ?? clock();
    return [
      for (var offset = monthsForward; offset >= -monthsBack; offset--)
        () {
          final d = DateTime(base.year, base.month + offset);
          return BillingPeriod(year: d.year, month: d.month);
        }(),
    ];
  }

  /// [count] periode terakhir (termasuk bulan ini), urut dari yang terlama.
  /// Cocok untuk sumbu X grafik arus kas 6 bulan.
  static List<BillingPeriod> lastPeriods(int count, {DateTime? anchor}) {
    final base = anchor ?? clock();
    return [
      for (var i = count - 1; i >= 0; i--)
        () {
          final d = DateTime(base.year, base.month - i);
          return BillingPeriod(year: d.year, month: d.month);
        }(),
    ];
  }

  // ---------------------------------------------------------------------------
  // KONVERSI DATABASE (PostgreSQL DATE / TIMESTAMPTZ)
  // ---------------------------------------------------------------------------

  /// `DateTime` → `yyyy-MM-dd` untuk kolom PostgreSQL bertipe `DATE`.
  static String toDbDate(DateTime date) {
    final d = date.toLocal();
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-$mm-$dd';
  }

  /// Parse kolom `DATE` (`yyyy-MM-dd`) sebagai tanggal lokal tanpa jam.
  static DateTime? parseDbDate(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return dateOnly(value);
    final text = value.toString();
    if (text.isEmpty) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(text);
    if (match != null) {
      return DateTime(
        int.parse(match.group(1)!),
        int.parse(match.group(2)!),
        int.parse(match.group(3)!),
      );
    }
    final parsed = DateTime.tryParse(text);
    return parsed == null ? null : dateOnly(parsed.toLocal());
  }

  /// Parse kolom `TIMESTAMPTZ` menjadi waktu lokal.
  static DateTime? parseDbTimestamp(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value.toLocal();
    return DateTime.tryParse(value.toString())?.toLocal();
  }
}
