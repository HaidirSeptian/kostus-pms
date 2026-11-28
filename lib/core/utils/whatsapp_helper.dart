import 'package:url_launcher/url_launcher.dart';

import '../../shared/models/kost_profile.dart';
import 'currency_formatter.dart';
import 'date_helper.dart';

/// Dilempar ketika WhatsApp tidak dapat dibuka.
class WhatsAppLaunchException implements Exception {
  const WhatsAppLaunchException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Utilitas integrasi WhatsApp melalui tautan `https://wa.me/...`.
abstract final class WhatsAppHelper {
  /// Normalisasi nomor telepon Indonesia ke format internasional tanpa `+`:
  /// - `0812-3456-7890` → `6281234567890`
  /// - `+62 812 3456 7890` → `6281234567890`
  /// - `812345678` → `62812345678`
  /// - `6281234567890` → tetap.
  static String normalizePhone(String phone) {
    var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('620')) {
      digits = '62${digits.substring(3)}';
    } else if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    } else if (digits.startsWith('8')) {
      digits = '62$digits';
    }
    return digits;
  }

  /// Validasi sederhana: nomor Indonesia hasil normalisasi 10–15 digit.
  static bool isValidPhone(String phone) {
    final normalized = normalizePhone(phone);
    return normalized.length >= 10 && normalized.length <= 15;
  }

  /// Bangun URI `https://wa.me/<nomor>?text=<pesan>`.
  static Uri buildUri(String phone, [String? message]) {
    final normalized = normalizePhone(phone);
    return Uri.https(
      'wa.me',
      '/$normalized',
      (message == null || message.isEmpty) ? null : {'text': message},
    );
  }

  /// Buka WhatsApp dengan pesan siap kirim.
  ///
  /// Melempar [WhatsAppLaunchException] dengan pesan Bahasa Indonesia jika
  /// nomor tidak valid atau WhatsApp gagal dibuka.
  static Future<void> open(String phone, [String? message]) async {
    if (!isValidPhone(phone)) {
      throw const WhatsAppLaunchException(
        'Nomor WhatsApp tidak valid. Periksa kembali nomor tujuan.',
      );
    }
    final uri = buildUri(phone, message);
    bool launched;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched) {
      throw const WhatsAppLaunchException(
        'Tidak dapat membuka WhatsApp. Pastikan WhatsApp atau browser '
        'tersedia di perangkat Anda.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // TEMPLATE PESAN
  // ---------------------------------------------------------------------------

  /// Pesan pengingat tagihan yang sopan beserta info rekening pemilik.
  static String buildInvoiceReminderMessage({
    required String tenantName,
    required String roomNumber,
    required String periodLabel,
    required int amountDue,
    required DateTime dueDate,
    required KostProfile kost,
    int lateFee = 0,
    String? invoiceNumber,
  }) {
    final countdown = DateHelper.dueCountdown(dueDate);
    final buffer = StringBuffer()
      ..writeln('Halo Kak *${tenantName.trim()}* 👋')
      ..writeln()
      ..writeln(
        'Semoga sehat selalu. Kami dari *${kost.name}* ingin mengingatkan '
        'tagihan sewa kamar berikut:',
      )
      ..writeln();

    if (invoiceNumber != null && invoiceNumber.isNotEmpty) {
      buffer.writeln('🧾 No. Tagihan: $invoiceNumber');
    }
    buffer
      ..writeln('🏠 Kamar: $roomNumber')
      ..writeln('📅 Periode: $periodLabel')
      ..writeln('⏰ Jatuh Tempo: ${DateHelper.formatMedium(dueDate)}'
          ' (${countdown.longLabel})');
    if (lateFee > 0) {
      buffer.writeln('⚠️ Denda Keterlambatan: ${CurrencyFormatter.format(lateFee)}');
    }
    buffer
      ..writeln('💰 *Total yang harus dibayar: ${CurrencyFormatter.format(amountDue)}*')
      ..writeln();

    if (kost.hasBankInfo) {
      buffer
        ..writeln('Pembayaran dapat ditransfer ke:')
        ..writeln('🏦 ${kost.bankName}')
        ..writeln('No. Rek: *${kost.bankAccountNumber}*')
        ..writeln('a.n. ${kost.bankAccountHolder}')
        ..writeln();
    }
    if (kost.qrisImageUrl != null && kost.qrisImageUrl!.isNotEmpty) {
      buffer.writeln('Pembayaran via QRIS juga tersedia di aplikasi KostUs.');
    }
    buffer
      ..writeln(
        'Setelah transfer, mohon unggah bukti pembayaran melalui aplikasi '
        'KostUs agar segera kami verifikasi.',
      )
      ..writeln()
      ..writeln('Terima kasih atas perhatian dan kerja samanya 🙏')
      ..write('— ${kost.ownerName.isNotEmpty ? kost.ownerName : kost.name}');
    return buffer.toString();
  }

  /// Pesan berisi kode akses penghuni untuk klaim akun di aplikasi.
  static String buildInviteCodeMessage({
    required String tenantName,
    required String inviteCode,
    required String roomNumber,
    required String kostName,
  }) {
    return 'Halo Kak *${tenantName.trim()}* 👋\n\n'
        'Selamat datang di *$kostName*! Anda telah terdaftar sebagai penghuni '
        'Kamar *$roomNumber*.\n\n'
        'Silakan unduh aplikasi *KostUs*, daftar sebagai *Penghuni Kost*, lalu '
        'masukkan kode akses berikut untuk menghubungkan akun Anda:\n\n'
        '🔑 *$inviteCode*\n\n'
        'Melalui aplikasi, Anda dapat melihat tagihan, mengunggah bukti '
        'pembayaran, mengunduh kwitansi, dan melaporkan kerusakan kamar.\n\n'
        'Mohon jaga kerahasiaan kode ini. Terima kasih 🙏';
  }

  /// Pesan pembuka chat penghuni ke pemilik kost.
  static String buildContactOwnerMessage({
    required String tenantName,
    String? roomNumber,
    String? message,
  }) {
    final room = (roomNumber == null || roomNumber.isEmpty)
        ? ''
        : ' penghuni Kamar $roomNumber';
    final body = (message == null || message.trim().isEmpty)
        ? 'Saya ingin bertanya mengenai kost.'
        : message.trim();
    return 'Halo Pak/Bu, saya *${tenantName.trim()}*$room. $body';
  }

  // ---------------------------------------------------------------------------
  // AKSI SIAP PAKAI
  // ---------------------------------------------------------------------------

  /// Kirim pengingat tagihan sopan ke WhatsApp penghuni.
  static Future<void> sendInvoiceReminder({
    required String tenantPhone,
    required String tenantName,
    required String roomNumber,
    required String periodLabel,
    required int amountDue,
    required DateTime dueDate,
    required KostProfile kost,
    int lateFee = 0,
    String? invoiceNumber,
  }) {
    return open(
      tenantPhone,
      buildInvoiceReminderMessage(
        tenantName: tenantName,
        roomNumber: roomNumber,
        periodLabel: periodLabel,
        amountDue: amountDue,
        dueDate: dueDate,
        kost: kost,
        lateFee: lateFee,
        invoiceNumber: invoiceNumber,
      ),
    );
  }

  /// Kirim kode akses (`KST-XXXXXX`) ke WhatsApp penghuni baru.
  static Future<void> sendInviteCode({
    required String tenantPhone,
    required String tenantName,
    required String inviteCode,
    required String roomNumber,
    required String kostName,
  }) {
    return open(
      tenantPhone,
      buildInviteCodeMessage(
        tenantName: tenantName,
        inviteCode: inviteCode,
        roomNumber: roomNumber,
        kostName: kostName,
      ),
    );
  }

  /// Penghuni menghubungi pemilik kost via WhatsApp.
  static Future<void> contactOwner({
    required String ownerPhone,
    required String tenantName,
    String? roomNumber,
    String? message,
  }) {
    return open(
      ownerPhone,
      buildContactOwnerMessage(
        tenantName: tenantName,
        roomNumber: roomNumber,
        message: message,
      ),
    );
  }
}
