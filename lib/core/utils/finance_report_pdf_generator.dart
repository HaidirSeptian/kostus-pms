import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../shared/models/models.dart';
import 'currency_formatter.dart';
import 'date_helper.dart';

/// Generator Laporan Keuangan Laba Rugi (PDF) untuk arsip pembukuan Pemilik Kost.
abstract final class FinanceReportPdfGenerator {
  static final PdfColor _primary = PdfColor.fromInt(0xFF0F3D3E);
  static final PdfColor _accent = PdfColor.fromInt(0xFFD8A45E);
  static final PdfColor _ivory = PdfColor.fromInt(0xFFF8F6F2);
  static final PdfColor _border = PdfColor.fromInt(0xFFE6E1D8);
  static final PdfColor _text = PdfColor.fromInt(0xFF1A2424);
  static final PdfColor _muted = PdfColor.fromInt(0xFF5E6B6B);
  static final PdfColor _success = PdfColor.fromInt(0xFF1F7A5A);
  static final PdfColor _danger = PdfColor.fromInt(0xFFC83E3E);

  /// Bangun dokumen PDF Laporan Laba Rugi (mendukung multi-halaman otomatis).
  static Future<Uint8List> buildBytes({
    required KostProfile kost,
    required String periodLabel,
    required List<InvoiceModel> paidInvoices,
    required List<ExpenseModel> expenses,
  }) async {
    final totalIncome =
        paidInvoices.fold<int>(0, (sum, inv) => sum + inv.paidAmount);
    final totalExpense =
        expenses.fold<int>(0, (sum, exp) => sum + exp.amount);
    final netProfit = totalIncome - totalExpense;

    final doc = pw.Document(
      title: 'Laporan Laba Rugi $periodLabel - ${kost.name}',
      author: kost.name,
      creator: 'KostUs PMS',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 12),
          child: pw.Text(
            'KostUs | Laporan Keuangan ${kost.name} | Halaman '
            '${context.pageNumber} / ${context.pagesCount}',
            style: pw.TextStyle(color: _muted, fontSize: 8),
          ),
        ),
        build: (context) => [
          // Header Laporan
          pw.Container(
            padding: const pw.EdgeInsets.all(18),
            decoration: pw.BoxDecoration(
              color: _primary,
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'LAPORAN LABA RUGI OPERASIONAL',
                        style: pw.TextStyle(
                          color: _accent,
                          fontSize: 10,
                          fontWeight: pw.FontWeight.bold,
                          letterSpacing: 1.0,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        kost.name,
                        style: pw.TextStyle(
                          color: PdfColors.white,
                          fontSize: 17,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      if (kost.address.isNotEmpty) ...[
                        pw.SizedBox(height: 2),
                        pw.Text(
                          kost.address,
                          style: const pw.TextStyle(
                            color: PdfColors.grey200,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Periode: $periodLabel',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 10.5,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Dicetak: ${DateHelper.formatDateTime(DateTime.now())}',
                      style: const pw.TextStyle(
                        color: PdfColors.grey300,
                        fontSize: 8.5,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // 3 Kartu Ringkasan Laba Rugi
          pw.Row(
            children: [
              pw.Expanded(
                child: _kpiBox(
                  'Total Pemasukan',
                  CurrencyFormatter.format(totalIncome),
                  '${paidInvoices.length} transaksi masuk',
                  _success,
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: _kpiBox(
                  'Total Pengeluaran',
                  CurrencyFormatter.format(totalExpense),
                  '${expenses.length} catatan biaya',
                  _danger,
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: _kpiBox(
                  'Laba Bersih',
                  CurrencyFormatter.formatSigned(netProfit),
                  netProfit >= 0 ? 'Surplus operasional' : 'Defisit operasional',
                  netProfit >= 0 ? _primary : _danger,
                  filled: true,
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 20),

          // Bagian 1: Daftar Pemasukan
          pw.Text(
            '1. Daftar Pemasukan (Pembayaran Tagihan)',
            style: pw.TextStyle(
              color: _text,
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 6),
          if (paidInvoices.isEmpty)
            _emptyNote('Belum ada pembayaran tagihan pada periode ini.')
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: _border, width: 0.6),
              headerDecoration: pw.BoxDecoration(color: _primary),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: pw.TextStyle(color: _text, fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5,
              ),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerLeft,
                3: pw.Alignment.centerLeft,
                4: pw.Alignment.centerRight,
              },
              headers: const [
                'No. Tagihan',
                'Penghuni / Kamar',
                'Periode',
                'Status',
                'Diterima',
              ],
              data: [
                for (final inv in paidInvoices)
                  [
                    inv.invoiceNumber,
                    '${inv.tenantName ?? '-'} (Km ${inv.roomNumber ?? '-'})',
                    inv.periodLabel,
                    '${inv.status.label} (${inv.paymentMethod?.label ?? '-'})',
                    CurrencyFormatter.format(inv.paidAmount),
                  ],
              ],
            ),
          pw.SizedBox(height: 18),

          // Bagian 2: Daftar Pengeluaran
          pw.Text(
            '2. Daftar Pengeluaran Operasional',
            style: pw.TextStyle(
              color: _text,
              fontSize: 11.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 6),
          if (expenses.isEmpty)
            _emptyNote('Belum ada pengeluaran operasional pada periode ini.')
          else
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: _border, width: 0.6),
              headerDecoration: pw.BoxDecoration(color: _primary),
              headerStyle: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 8.5,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: pw.TextStyle(color: _text, fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 5,
              ),
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.centerLeft,
                3: pw.Alignment.centerRight,
              },
              headers: const ['Tanggal', 'Kategori', 'Keterangan', 'Nominal'],
              data: [
                for (final exp in expenses)
                  [
                    DateHelper.formatShort(exp.expenseDate),
                    exp.category.label,
                    exp.notes.isEmpty ? exp.title : '${exp.title} - ${exp.notes}',
                    CurrencyFormatter.format(exp.amount),
                  ],
              ],
            ),
          pw.SizedBox(height: 22),

          // Tanda tangan
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  'Pemilik / Pengelola Kost',
                  style: pw.TextStyle(color: _muted, fontSize: 9),
                ),
                pw.SizedBox(height: 28),
                pw.Container(
                  width: 150,
                  decoration: pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(color: _border)),
                  ),
                  padding: const pw.EdgeInsets.only(top: 4),
                  child: pw.Text(
                    kost.ownerName.isNotEmpty ? kost.ownerName : kost.name,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      color: _text,
                      fontSize: 9.5,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  /// Buka layar pratinjau, cetak, dan bagikan Laporan Laba Rugi PDF.
  static Future<void> previewOrPrint(
    BuildContext context, {
    required KostProfile kost,
    required String periodLabel,
    required List<InvoiceModel> paidInvoices,
    required List<ExpenseModel> expenses,
  }) {
    final safePeriod = periodLabel.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text('Laporan Laba Rugi — $periodLabel')),
          body: PdfPreview(
            pdfFileName: 'Laporan_Laba_Rugi_$safePeriod.pdf',
            canChangePageFormat: false,
            canChangeOrientation: false,
            canDebug: false,
            build: (format) => buildBytes(
              kost: kost,
              periodLabel: periodLabel,
              paidInvoices: paidInvoices,
              expenses: expenses,
            ),
          ),
        ),
      ),
    );
  }

  static pw.Widget _kpiBox(
    String title,
    String value,
    String subtitle,
    PdfColor color, {
    bool filled = false,
  }) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: filled ? color : _ivory,
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: filled ? color : _border),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            title,
            style: pw.TextStyle(
              color: filled ? PdfColors.grey200 : _muted,
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            value,
            style: pw.TextStyle(
              color: filled ? PdfColors.white : color,
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            subtitle,
            style: pw.TextStyle(
              color: filled ? PdfColors.grey300 : _muted,
              fontSize: 7.5,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _emptyNote(String message) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _ivory,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _border),
      ),
      child: pw.Text(
        message,
        style: pw.TextStyle(color: _muted, fontSize: 9),
      ),
    );
  }
}
