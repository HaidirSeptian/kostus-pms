import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../shared/models/kost_profile.dart';
import '../theme/app_theme.dart';
import 'clipboard_helper.dart';
import 'currency_formatter.dart';
import 'date_helper.dart';

/// Dilempar ketika nomor tujuan WhatsApp tidak valid.
class WhatsAppLaunchException implements Exception {
  const WhatsAppLaunchException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Status hasil pemanggilan pembuka WhatsApp lintas platform.
enum WhatsAppLaunchOutcome {
  /// Berhasil membuka aplikasi WhatsApp / tab baru `wa.me`.
  launched,

  /// Pembukaan URL eksternal diblokir (mis. di dalam iframe/preview browser
  /// atau perangkat tanpa WA), sehingga isi pesan disalin ke Clipboard.
  copiedToClipboard,
}

/// Detail hasil peluncuran WhatsApp.
class WhatsAppLaunchResult {
  const WhatsAppLaunchResult({
    required this.outcome,
    required this.normalizedPhone,
    required this.uri,
    this.copiedText,
    this.clipboardSucceeded = true,
  });

  final WhatsAppLaunchOutcome outcome;
  final String normalizedPhone;
  final Uri uri;
  final String? copiedText;
  final bool clipboardSucceeded;

  bool get wasCopiedFallback =>
      outcome == WhatsAppLaunchOutcome.copiedToClipboard;
}

/// Utilitas integrasi WhatsApp melalui tautan resmi `https://wa.me/<nomor>?text=<pesan_encoded>`.
abstract final class WhatsAppHelper {
  /// Override opsional khusus pengujian unit/widget untuk mensimulasikan
  /// keberhasilan atau pemblokiran `launchUrl` secara deterministik di semua OS.
  @visibleForTesting
  static Future<bool> Function(Uri uri)? debugLaunchOverride;

  /// Normalisasi nomor telepon Indonesia secara otomatis:
  /// - Menghapus seluruh spasi, tanda hubung, titik, tanda kurung, `+`, dan
  ///   karakter tak terlihat (zero-width / bidi marks dari hasil copy-paste).
  /// - Mengubah awalan `0` menjadi `62` (contoh: `0896-1234-5678` -> `6289612345678`).
  /// - Menangani `+62 0896...` -> `62896...`, `00628...` -> `628...`, dan `896...` -> `62896...`.
  static String normalizePhone(String phone) {
    var digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    while (digits.startsWith('00')) {
      digits = digits.substring(2);
    }
    if (digits.startsWith('620')) {
      digits = '62${digits.substring(3)}';
    } else if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    } else if (digits.startsWith('8')) {
      digits = '62$digits';
    }
    return digits;
  }

  /// Validasi nomor WA/HP: hasil normalisasi berupa 10–15 digit angka.
  static bool isValidPhone(String phone) {
    final normalized = normalizePhone(phone);
    return normalized.length >= 10 && normalized.length <= 15;
  }

  /// Bangun URI `https://wa.me/<nomor>?text=<pesan_encoded>` dengan
  /// RFC-3986 percent-encoding (`Uri.encodeComponent`) agar aman di APK
  /// Android maupun browser Web.
  static Uri buildUri(String phone, [String? message]) {
    final normalized = normalizePhone(phone);
    if (message == null || message.isEmpty) {
      return Uri.parse('https://wa.me/$normalized');
    }
    final encodedText = Uri.encodeComponent(message);
    return Uri.parse('https://wa.me/$normalized?text=$encodedText');
  }

  /// Buka WhatsApp dengan pesan siap kirim:
  /// - Mobile (Android/iOS): `launchUrl(uri, mode: LaunchMode.externalApplication)`
  /// - Web: `launchUrl(uri, webOnlyWindowName: '_blank')`
  ///
  /// Jika gagal dibuka (misalnya diblokir iframe/popup blocker), otomatis
  /// menyalin isi pesan WA ke Clipboard dan mengembalikan status fallback
  /// [WhatsAppLaunchOutcome.copiedToClipboard] agar UI dapat memberi tahu
  /// pengguna lewat SnackBar.
  static Future<WhatsAppLaunchResult> open(
    String phone, [
    String? message,
  ]) async {
    final normalized = normalizePhone(phone);
    if (normalized.length < 10 || normalized.length > 15) {
      throw const WhatsAppLaunchException(
        'Nomor WhatsApp tidak valid. Pastikan nomor aktif (contoh: 089612345678).',
      );
    }

    final uri = buildUri(normalized, message);
    var launched = false;
    try {
      if (debugLaunchOverride != null) {
        launched = await debugLaunchOverride!(uri);
      } else if (kIsWeb) {
        launched = await launchUrl(
          uri,
          webOnlyWindowName: '_blank',
        );
      } else {
        launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (_) {
      launched = false;
    }

    if (launched) {
      return WhatsAppLaunchResult(
        outcome: WhatsAppLaunchOutcome.launched,
        normalizedPhone: normalized,
        uri: uri,
      );
    }

    // Fallback otomatis: salin isi pesan WA (atau tautan wa.me jika pesan kosong) ke Clipboard.
    final fallbackText = (message != null && message.trim().isNotEmpty)
        ? message
        : uri.toString();
    final copiedOk = await ClipboardHelper.copyText(fallbackText);
    return WhatsAppLaunchResult(
      outcome: WhatsAppLaunchOutcome.copiedToClipboard,
      normalizedPhone: normalized,
      uri: uri,
      copiedText: fallbackText,
      clipboardSucceeded: copiedOk,
    );
  }

  /// Menjalankan aksi pembuka WhatsApp sekaligus menampilkan SnackBar otomatis
  /// apabila nomor tidak valid atau apabila URL diblokir sehingga pesan disalin
  /// ke Clipboard.
  static Future<WhatsAppLaunchResult?> launchWithFeedback(
    BuildContext context,
    Future<WhatsAppLaunchResult> Function() action,
  ) async {
    try {
      final result = await action();
      if (!context.mounted) return result;

      if (result.wasCopiedFallback) {
        final copyMsg =
            'WhatsApp tidak dapat dibuka langsung di layar ini. '
            'Pesan WA untuk +${result.normalizedPhone} telah otomatis disalin '
            'ke Clipboard — silakan tempel di WhatsApp.';
        if (result.clipboardSucceeded) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 6),
                backgroundColor: AppColors.primaryDark,
                content: Row(
                  children: [
                    const Icon(
                      Icons.content_copy_rounded,
                      color: AppColors.accentLight,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(copyMsg)),
                  ],
                ),
              ),
            );
        } else {
          await ClipboardHelper.showManualCopyDialog(
            context,
            title: 'Pesan WhatsApp Siap Kirim',
            subtitle:
                'Browser memblokir pembukaan tab otomatis. Salin pesan berikut '
                'untuk dikirim ke +${result.normalizedPhone}:',
            text: result.copiedText ?? result.uri.toString(),
          );
        }
      }
      return result;
    } on WhatsAppLaunchException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(e.message),
              backgroundColor: AppColors.danger,
            ),
          );
      }
      return null;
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
      ..writeln(
        '⏰ Jatuh Tempo: ${DateHelper.formatMedium(dueDate)}'
        ' (${countdown.longLabel})',
      );
    if (lateFee > 0) {
      buffer.writeln(
        '⚠️ Denda Keterlambatan: ${CurrencyFormatter.format(lateFee)}',
      );
    }
    buffer
      ..writeln(
        '💰 *Total yang harus dibayar: ${CurrencyFormatter.format(amountDue)}*',
      )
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

  /// Pesan berisi kode akses penghuni untuk klaim akun di aplikasi KostUs.
  static String buildInviteCodeMessage({
    required String tenantName,
    required String inviteCode,
    required String roomNumber,
    required String kostName,
  }) {
    return 'Halo Kak *${tenantName.trim()}* 👋\n\n'
        'Selamat datang di *$kostName*! Anda telah terdaftar sebagai penghuni '
        'Kamar *$roomNumber*.\n\n'
        'Silakan buka aplikasi *KostUs*, daftar sebagai *Penghuni Kost*, lalu '
        'masukkan kode akses berikut untuk menghubungkan akun Anda:\n\n'
        '🔑 *$inviteCode*\n\n'
        'Melalui aplikasi KostUs, Anda dapat melihat tagihan, mengunggah bukti '
        'pembayaran, mengunduh kwitansi resmi, dan melaporkan kerusakan kamar.\n\n'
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
  static Future<WhatsAppLaunchResult> sendInvoiceReminder({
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
  static Future<WhatsAppLaunchResult> sendInviteCode({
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
  static Future<WhatsAppLaunchResult> contactOwner({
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
