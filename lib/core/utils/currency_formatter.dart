import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// Utilitas format mata uang Rupiah (IDR).
abstract final class CurrencyFormatter {
  static final NumberFormat _full = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  static final NumberFormat _plain = NumberFormat.decimalPattern('id_ID');
  static final NumberFormat _oneDecimal = NumberFormat('#,##0.#', 'id_ID');

  /// Format penuh: `1500000` → `Rp 1.500.000`.
  static String format(num? amount) => _full.format(amount ?? 0);

  /// Format dengan tanda minus/plus eksplisit, cocok untuk arus kas.
  static String formatSigned(num amount) {
    final formatted = format(amount.abs());
    if (amount > 0) return '+$formatted';
    if (amount < 0) return '-$formatted';
    return formatted;
  }

  /// Angka tanpa simbol: `1500000` → `1.500.000`.
  static String formatPlain(num? amount) => _plain.format(amount ?? 0);

  /// Format ringkas untuk label grafik & KPI:
  /// - `950` → `950`
  /// - `750000` → `750 rb`
  /// - `1500000` → `1,5 jt`
  /// - `2300000000` → `2,3 M`
  /// - `1200000000000` → `1,2 T`
  static String compact(num? amount, {bool withSymbol = false}) {
    final value = (amount ?? 0).toDouble();
    final abs = value.abs();
    final sign = value < 0 ? '-' : '';
    final prefix = withSymbol ? 'Rp ' : '';

    String result;
    if (abs >= 1e12) {
      result = '${_oneDecimal.format(abs / 1e12)} T';
    } else if (abs >= 1e9) {
      result = '${_oneDecimal.format(abs / 1e9)} M';
    } else if (abs >= 1e6) {
      result = '${_oneDecimal.format(abs / 1e6)} jt';
    } else if (abs >= 1e3) {
      result = '${_oneDecimal.format(abs / 1e3)} rb';
    } else {
      result = _plain.format(abs);
    }
    return '$sign$prefix$result';
  }

  /// Mengubah teks input (mis. `Rp 1.500.000`) menjadi integer `1500000`.
  /// Mengembalikan `0` jika tidak ada digit.
  static int parse(String? input) {
    if (input == null) return 0;
    final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 0;
    return int.tryParse(digits) ?? 0;
  }
}

/// [TextInputFormatter] yang otomatis menambahkan pemisah ribuan Indonesia
/// saat pengguna mengetik nominal (mis. `1500000` → `1.500.000`).
class RupiahInputFormatter extends TextInputFormatter {
  RupiahInputFormatter({this.maxDigits = 12});

  /// Batas digit agar tidak melebihi kapasitas kolom INTEGER PostgreSQL.
  final int maxDigits;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return newValue.copyWith(text: '');
    if (digits.length > maxDigits) digits = digits.substring(0, maxDigits);

    final formatted = CurrencyFormatter.formatPlain(int.parse(digits));
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
