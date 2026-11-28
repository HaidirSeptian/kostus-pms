import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../shared/models/models.dart';
import 'currency_formatter.dart';
import 'date_helper.dart';

/// Generator Kwitansi Pembayaran Digital Resmi (PDF) untuk tagihan Lunas & DP.
///
/// Menggunakan font standar PDF (Helvetica) agar bekerja cepat, offline, dan
/// konsisten di Android, iOS, serta Web.
abstract final class ReceiptPdfGenerator {
  static final PdfColor _primary = PdfColor.fromInt(0xFF0F3D3E);
  static final PdfColor _accent = PdfColor.fromInt(0xFFD8A45E);
  static final PdfColor _ivory = PdfColor.fromInt(0xFFF8F6F2);
  static final PdfColor _border = PdfColor.fromInt(0xFFE6E1D8);
  static final PdfColor _text = PdfColor.fromInt(0xFF1A2424);
  static final PdfColor _muted = PdfColor.fromInt(0xFF5E6B6B);
  static final PdfColor _success = PdfColor.fromInt(0xFF1F7A5A);
  static final PdfColor _info = PdfColor.fromInt(0xFF2563EB);
  static final PdfColor _danger = PdfColor.fromInt(0xFFC83E3E);

  /// Bangun dokumen PDF Kwitansi Resmi sebagai byte array (`Uint8List`).
  static Future<Uint8List> buildBytes({
    required InvoiceModel invoice,
    required KostProfile kost,
  }) async {
    final doc = pw.Document(
      title: 'Kwitansi ${invoice.invoiceNumber}',
      author: kost.name,
      creator: 'KostUs PMS',
    );

    final isPaid = invoice.isPaid;
    final stampLabel = isPaid ? 'LUNAS' : 'PEMBAYARAN SEBAGIAN / DP';
    final stampColor = isPaid ? _success : _info;

    final rows = <(String, int, bool)>[
      ('Sewa Kamar (${invoice.periodLabel})', invoice.rentAmount, false),
      if (invoice.electricityFee > 0)
        ('Biaya Listrik', invoice.electricityFee, false),
      if (invoice.waterFee > 0) ('Biaya Air', invoice.waterFee, false),
      if (invoice.wifiFee > 0) ('Biaya WiFi / Internet', invoice.wifiFee, false),
      if (invoice.otherFee > 0) ('Biaya Lainnya', invoice.otherFee, false),
      if (invoice.lateFee > 0)
        ('Denda Keterlambatan', invoice.lateFee, true),
    ];

    final paymentDate = invoice.paidAt ?? invoice.updatedAt;
    final methodLabel = invoice.paymentMethod?.label ?? 'Transfer Bank';

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // 1. Header Kop Kost
              pw.Container(
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: _primary,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            kost.name.toUpperCase(),
                            style: pw.TextStyle(
                              color: PdfColors.white,
                              fontSize: 18,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.6,
                            ),
                          ),
                          if (kost.address.isNotEmpty) ...[
                            pw.SizedBox(height: 4),
                            pw.Text(
                              kost.address,
                              style: const pw.TextStyle(
                                color: PdfColors.grey200,
                                fontSize: 9.5,
                              ),
                            ),
                          ],
                          if (kost.whatsappNumber.isNotEmpty) ...[
                            pw.SizedBox(height: 3),
                            pw.Text(
                              'WhatsApp: ${kost.whatsappNumber}',
                              style: pw.TextStyle(
                                color: _accent,
                                fontSize: 9.5,
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 16),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text(
                          'KWITANSI RESMI',
                          style: pw.TextStyle(
                            color: _accent,
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 1.0,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          invoice.invoiceNumber,
                          style: const pw.TextStyle(
                            color: PdfColors.white,
                            fontSize: 10,
                          ),
                        ),
                        pw.SizedBox(height: 8),
                        // Stempel Status
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: pw.BoxDecoration(
                            color: PdfColors.white,
                            borderRadius: pw.BorderRadius.circular(4),
                            border: pw.Border.all(
                              color: stampColor,
                              width: 1.5,
                            ),
                          ),
                          child: pw.Text(
                            stampLabel,
                            style: pw.TextStyle(
                              color: stampColor,
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // 2. Informasi Penghuni & Pembayaran
              pw.Container(
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: _ivory,
                  borderRadius: pw.BorderRadius.circular(8),
                  border: pw.Border.all(color: _border),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _metaRow(
                            'Diterima Dari',
                            invoice.tenantName ?? 'Penghuni Kost',
                          ),
                          pw.SizedBox(height: 5),
                          _metaRow(
                            'Nomor Kamar',
                            'Kamar ${invoice.roomNumber ?? '-'}',
                          ),
                          pw.SizedBox(height: 5),
                          _metaRow('Periode Sewa', invoice.periodLabel),
                        ],
                      ),
                    ),
                    pw.SizedBox(width: 16),
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _metaRow(
                            'Jatuh Tempo',
                            DateHelper.formatMedium(invoice.dueDate),
                          ),
                          pw.SizedBox(height: 5),
                          _metaRow('Metode Bayar', methodLabel),
                          pw.SizedBox(height: 5),
                          _metaRow(
                            isPaid ? 'Tanggal Lunas' : 'Tanggal Pembayaran',
                            DateHelper.formatDateTime(paymentDate),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // 3. Tabel Rincian Biaya
              pw.Text(
                'Rincian Tagihan',
                style: pw.TextStyle(
                  color: _text,
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Table(
                border: pw.TableBorder.all(color: _border, width: 0.7),
                columnWidths: const {
                  0: pw.FlexColumnWidth(3),
                  1: pw.FlexColumnWidth(1.4),
                },
                children: [
                  pw.TableRow(
                    decoration: pw.BoxDecoration(color: _primary),
                    children: [
                      _tableCell(
                        'Keterangan',
                        isHeader: true,
                        align: pw.TextAlign.left,
                      ),
                      _tableCell(
                        'Nominal',
                        isHeader: true,
                        align: pw.TextAlign.right,
                      ),
                    ],
                  ),
                  for (final (label, amount, isDanger) in rows)
                    pw.TableRow(
                      children: [
                        _tableCell(
                          label,
                          color: isDanger ? _danger : _text,
                        ),
                        _tableCell(
                          CurrencyFormatter.format(amount),
                          align: pw.TextAlign.right,
                          color: isDanger ? _danger : _text,
                        ),
                      ],
                    ),
                ],
              ),
              pw.SizedBox(height: 16),

              // 4. Kotak Ringkasan Total, Dibayar & Sisa
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Container(
                  width: 260,
                  padding: const pw.EdgeInsets.all(14),
                  decoration: pw.BoxDecoration(
                    color: _ivory,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: _border),
                  ),
                  child: pw.Column(
                    children: [
                      _summaryLine(
                        'Total Tagihan',
                        CurrencyFormatter.format(invoice.totalAmount),
                      ),
                      pw.SizedBox(height: 6),
                      _summaryLine(
                        'Nominal Dibayar',
                        CurrencyFormatter.format(invoice.paidAmount),
                        valueColor: stampColor,
                        bold: true,
                      ),
                      if (invoice.remainingAmount > 0) ...[
                        pw.Divider(color: _border, height: 14),
                        _summaryLine(
                          'Sisa Pembayaran',
                          CurrencyFormatter.format(invoice.remainingAmount),
                          valueColor: _danger,
                          bold: true,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              pw.SizedBox(height: 28),

              // 5. Stempel Visual & Tanda Tangan Pengelola
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: pw.BoxDecoration(
                      borderRadius: pw.BorderRadius.circular(6),
                      border: pw.Border.all(color: stampColor, width: 2),
                    ),
                    child: pw.Column(
                      children: [
                        pw.Text(
                          stampLabel,
                          style: pw.TextStyle(
                            color: stampColor,
                            fontSize: 13,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          DateHelper.formatMedium(paymentDate),
                          style: pw.TextStyle(color: stampColor, fontSize: 8.5),
                        ),
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text(
                        'Pengelola ${kost.name}',
                        style: pw.TextStyle(color: _muted, fontSize: 9.5),
                      ),
                      pw.SizedBox(height: 32),
                      pw.Container(
                        width: 150,
                        decoration: pw.BoxDecoration(
                          border: pw.Border(
                            top: pw.BorderSide(color: _border, width: 1),
                          ),
                        ),
                        padding: const pw.EdgeInsets.only(top: 4),
                        child: pw.Text(
                          kost.ownerName.isNotEmpty
                              ? kost.ownerName
                              : kost.name,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            color: _text,
                            fontSize: 10,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              pw.Spacer(),

              // 6. Catatan Kaki
              pw.Divider(color: _border),
              pw.SizedBox(height: 4),
              pw.Text(
                'Kwitansi ini diterbitkan secara elektronik oleh aplikasi KostUs '
                'pada ${DateHelper.formatDateTime(DateTime.now())} dan sah sebagai '
                'bukti pembayaran resmi.',
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(color: _muted, fontSize: 8),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  /// Buka halaman pratinjau, cetak, dan bagikan Kwitansi PDF.
  static Future<void> previewOrPrint(
    BuildContext context, {
    required InvoiceModel invoice,
    required KostProfile kost,
  }) {
    final safeName = invoice.invoiceNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Kwitansi ${invoice.invoiceNumber}')),
          body: PdfPreview(
            pdfFileName: 'Kwitansi_$safeName.pdf',
            canChangePageFormat: false,
            canChangeOrientation: false,
            canDebug: false,
            build: (format) => buildBytes(invoice: invoice, kost: kost),
          ),
        ),
      ),
    );
  }

  /// Langsung bagikan file Kwitansi PDF (mis. ke WhatsApp penghuni).
  static Future<void> shareReceipt({
    required InvoiceModel invoice,
    required KostProfile kost,
  }) async {
    final bytes = await buildBytes(invoice: invoice, kost: kost);
    final safeName = invoice.invoiceNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    await Printing.sharePdf(bytes: bytes, filename: 'Kwitansi_$safeName.pdf');
  }

  static pw.Widget _metaRow(String label, String value) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 82,
          child: pw.Text(
            label,
            style: pw.TextStyle(color: _muted, fontSize: 9),
          ),
        ),
        pw.Text(': ', style: pw.TextStyle(color: _muted, fontSize: 9)),
        pw.Expanded(
          child: pw.Text(
            value,
            style: pw.TextStyle(
              color: _text,
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _tableCell(
    String text, {
    bool isHeader = false,
    pw.TextAlign align = pw.TextAlign.left,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          color: isHeader ? PdfColors.white : (color ?? _text),
          fontSize: isHeader ? 9.5 : 9.5,
          fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
        ),
      ),
    );
  }

  static pw.Widget _summaryLine(
    String label,
    String value, {
    PdfColor? valueColor,
    bool bold = false,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            color: bold ? _text : _muted,
            fontSize: bold ? 10.5 : 9.5,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            color: valueColor ?? _text,
            fontSize: bold ? 11 : 10,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
