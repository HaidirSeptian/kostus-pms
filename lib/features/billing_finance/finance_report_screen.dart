import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helper.dart';
import '../../core/utils/finance_report_pdf_generator.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/data/storage_service.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Pembukuan Pengeluaran Operasional & Laporan Laba Rugi Pemilik Kost.
///
/// - Filter periode per Bulan/Tahun atau Keseluruhan.
/// - Ringkasan Total Pemasukan (`paid_amount`), Total Pengeluaran, & Laba Bersih.
/// - Tambah / Hapus Pengeluaran + upload opsional foto nota ke `kost-private-docs`.
/// - Ekspor Laporan Laba Rugi PDF via [FinanceReportPdfGenerator].
class FinanceReportScreen extends ConsumerStatefulWidget {
  const FinanceReportScreen({super.key});

  @override
  ConsumerState<FinanceReportScreen> createState() =>
      _FinanceReportScreenState();
}

class _FinanceReportScreenState extends ConsumerState<FinanceReportScreen> {
  /// `null` berarti filter "Keseluruhan" (semua periode).
  BillingPeriod? _selectedPeriod;
  late final List<BillingPeriod> _periodOptions;

  @override
  void initState() {
    super.initState();
    _selectedPeriod = DateHelper.currentPeriod();
    _periodOptions = DateHelper.periodOptions(monthsBack: 18, monthsForward: 1);
  }

  bool _matchesInvoicePeriod(InvoiceModel inv, BillingPeriod period) {
    final effective = inv.paidAt?.toLocal();
    final year = effective?.year ?? inv.billingYear;
    final month = effective?.month ?? inv.billingMonth;
    return year == period.year && month == period.month;
  }

  bool _matchesExpensePeriod(ExpenseModel exp, BillingPeriod period) {
    return exp.expenseDate.year == period.year &&
        exp.expenseDate.month == period.month;
  }

  Future<void> _refresh() async {
    ref.invalidate(ownerInvoicesProvider);
    ref.invalidate(ownerExpensesProvider);
    await Future.wait([
      ref.read(ownerInvoicesProvider.future),
      ref.read(ownerExpensesProvider.future),
    ]);
  }

  Future<void> _openAddExpenseSheet() async {
    final kost = ref.read(currentKostProfileProvider);
    if (kost == null) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ExpenseFormSheet(kostId: kost.id),
    );
    if (saved == true && mounted) {
      ref.invalidate(ownerExpensesProvider);
      _showSnackBar('Pengeluaran berhasil dicatat.', isError: false);
    }
  }

  Future<void> _confirmDeleteExpense(ExpenseModel expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Catatan Pengeluaran?'),
        content: Text(
          '"${expense.title}" sebesar ${CurrencyFormatter.format(expense.amount)} '
          'akan dihapus dari pembukuan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await LoadingOverlay.run(context, () async {
        await ref.read(pmsRepositoryProvider).deleteExpense(expense.id);
        if (expense.receiptPath != null) {
          try {
            await ref
                .read(storageServiceProvider)
                .deletePrivateFile(expense.receiptPath!);
          } catch (_) {}
        }
      }, message: 'Menghapus pengeluaran...');
      ref.invalidate(ownerExpensesProvider);
      if (mounted) _showSnackBar('Pengeluaran dihapus.', isError: false);
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    }
  }

  void _showReceiptPreviewDialog(ExpenseModel expense) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Nota: ${expense.title}'),
        content: SizedBox(
          width: 320,
          height: 280,
          child: PrivateImagePreview(
            path: expense.receiptPath,
            width: 320,
            height: 280,
            emptyLabel: 'Tidak ada foto nota',
            heroTag: 'receipt_${expense.id}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.danger : AppColors.success,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final kost = ref.watch(currentKostProfileProvider);
    final invoicesAsync = ref.watch(ownerInvoicesProvider);
    final expensesAsync = ref.watch(ownerExpensesProvider);
    final theme = Theme.of(context);

    final isLoading =
        (invoicesAsync.isLoading && !invoicesAsync.hasValue) ||
        (expensesAsync.isLoading && !expensesAsync.hasValue);
    final error = invoicesAsync.error ?? expensesAsync.error;

    final allInvoices = invoicesAsync.valueOrNull ?? const <InvoiceModel>[];
    final allExpenses = expensesAsync.valueOrNull ?? const <ExpenseModel>[];

    // Tagihan yang memiliki pemasukan nyata (`paid_amount > 0`)
    final filteredPaidInvoices = allInvoices.where((inv) {
      if (inv.paidAmount <= 0) return false;
      if (_selectedPeriod == null) return true;
      return _matchesInvoicePeriod(inv, _selectedPeriod!);
    }).toList();

    final filteredExpenses = allExpenses.where((exp) {
      if (_selectedPeriod == null) return true;
      return _matchesExpensePeriod(exp, _selectedPeriod!);
    }).toList();

    final totalIncome =
        filteredPaidInvoices.fold<int>(0, (sum, inv) => sum + inv.paidAmount);
    final totalExpense =
        filteredExpenses.fold<int>(0, (sum, exp) => sum + exp.amount);
    final netProfit = totalIncome - totalExpense;
    final periodLabel = _selectedPeriod?.label ?? 'Seluruh Periode';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Laporan Laba Rugi'),
        actions: [
          if (kost != null)
            IconButton(
              tooltip: 'Ekspor Laporan Laba Rugi PDF',
              icon: const Icon(Icons.picture_as_pdf_rounded),
              onPressed: () => FinanceReportPdfGenerator.previewOrPrint(
                context,
                kost: kost,
                periodLabel: periodLabel,
                paidInvoices: filteredPaidInvoices,
                expenses: filteredExpenses,
              ),
            ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : error != null && !expensesAsync.hasValue
              ? EmptyStateView.error(
                  message: error is PmsException
                      ? error.message
                      : PmsErrorMapper.map(error).message,
                  onRetry: _refresh,
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  color: AppColors.primary,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      96,
                    ),
                    children: [
                      // 1. Filter Periode (Per Bulan / Keseluruhan)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: ChoiceChip(
                                      showCheckmark: false,
                                      label: const Center(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text('Per Bulan'),
                                        ),
                                      ),
                                      selected: _selectedPeriod != null,
                                      onSelected: (_) => setState(
                                        () => _selectedPeriod =
                                            DateHelper.currentPeriod(),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: ChoiceChip(
                                      showCheckmark: false,
                                      label: const Center(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text('Keseluruhan'),
                                        ),
                                      ),
                                      selected: _selectedPeriod == null,
                                      onSelected: (_) => setState(
                                        () => _selectedPeriod = null,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (_selectedPeriod != null) ...[
                                const SizedBox(height: AppSpacing.md),
                                DropdownButtonFormField<BillingPeriod>(
                                  initialValue: _selectedPeriod,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Pilih Bulan & Tahun',
                                    prefixIcon:
                                        Icon(Icons.calendar_month_outlined),
                                    isDense: true,
                                  ),
                                  items: _periodOptions
                                      .map(
                                        (p) => DropdownMenuItem(
                                          value: p,
                                          child: Text(p.label),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      setState(() => _selectedPeriod = v);
                                    }
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // 2. Kartu Ringkasan Laba Bersih + Pemasukan & Pengeluaran
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: netProfit >= 0
                                ? const [
                                    AppColors.primaryDark,
                                    AppColors.primary,
                                  ]
                                : const [
                                    Color(0xFF7F1D1D),
                                    AppColors.danger,
                                  ],
                          ),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusLg),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Laba Bersih ($periodLabel)',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                CurrencyFormatter.formatSigned(netProfit),
                                style: theme.textTheme.headlineMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: _MiniMetricBox(
                                    label: 'Total Pemasukan',
                                    value: CurrencyFormatter.format(totalIncome),
                                    subtitle:
                                        '${filteredPaidInvoices.length} pembayaran',
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: _MiniMetricBox(
                                    label: 'Total Pengeluaran',
                                    value:
                                        CurrencyFormatter.format(totalExpense),
                                    subtitle:
                                        '${filteredExpenses.length} pengeluaran',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),

                      // Tombol Ekspor Laporan Laba Rugi PDF
                      if (kost != null)
                        OutlinedButton.icon(
                          onPressed: () =>
                              FinanceReportPdfGenerator.previewOrPrint(
                            context,
                            kost: kost,
                            periodLabel: periodLabel,
                            paidInvoices: filteredPaidInvoices,
                            expenses: filteredExpenses,
                          ),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('Ekspor Laporan Laba Rugi PDF'),
                        ),
                      const SizedBox(height: AppSpacing.xl),

                      // 3. Daftar Pengeluaran Operasional
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Pengeluaran Operasional (${filteredExpenses.length})',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),

                      if (filteredExpenses.isEmpty)
                        Card(
                          child: EmptyStateView(
                            compact: true,
                            icon: Icons.account_balance_wallet_outlined,
                            title: 'Belum Ada Pengeluaran',
                            message:
                                'Catat biaya operasional seperti listrik umum, '
                                'air, WiFi, perawatan, atau kebersihan untuk '
                                'menghitung laba bersih secara akurat.',
                            actionLabel: '+ Catat Pengeluaran',
                            onAction: _openAddExpenseSheet,
                          ),
                        )
                      else
                        Column(
                          children: [
                            for (final expense in filteredExpenses) ...[
                              _ExpenseTileCard(
                                expense: expense,
                                onViewReceipt: expense.hasReceipt
                                    ? () => _showReceiptPreviewDialog(expense)
                                    : null,
                                onDelete: () => _confirmDeleteExpense(expense),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_expense',
        onPressed: _openAddExpenseSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Catat Pengeluaran'),
      ),
    );
  }
}

class _MiniMetricBox extends StatelessWidget {
  const _MiniMetricBox({
    required this.label,
    required this.value,
    required this.subtitle,
  });

  final String label;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: Colors.white.withValues(alpha: 0.8),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 11,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _ExpenseTileCard extends StatelessWidget {
  const _ExpenseTileCard({
    required this.expense,
    this.onViewReceipt,
    required this.onDelete,
  });

  final ExpenseModel expense;
  final VoidCallback? onViewReceipt;
  final VoidCallback onDelete;

  IconData get _categoryIcon => switch (expense.category) {
        ExpenseCategory.electricity => Icons.bolt_rounded,
        ExpenseCategory.water => Icons.water_drop_outlined,
        ExpenseCategory.wifi => Icons.wifi_rounded,
        ExpenseCategory.maintenance => Icons.build_outlined,
        ExpenseCategory.cleaning => Icons.cleaning_services_outlined,
        ExpenseCategory.tax => Icons.account_balance_outlined,
        ExpenseCategory.other => Icons.receipt_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.tint(AppColors.danger, 0.1),
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Icon(_categoryIcon, size: 20, color: AppColors.danger),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    expense.title,
                    style: theme.textTheme.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${expense.category.label} • ${DateHelper.formatShort(expense.expenseDate)}',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (expense.notes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      expense.notes,
                      style: theme.textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (onViewReceipt != null) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: onViewReceipt,
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.image_outlined,
                              size: 15, color: AppColors.primary),
                          SizedBox(width: 4),
                          Text(
                            'Lihat Foto Nota',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 118),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '-${CurrencyFormatter.format(expense.amount)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Hapus pengeluaran',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    size: 19,
                    color: AppColors.textMuted,
                  ),
                  onPressed: onDelete,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet Form Tambah Pengeluaran Operasional + upload opsional foto nota
/// ke bucket privat `kost-private-docs`.
class _ExpenseFormSheet extends ConsumerStatefulWidget {
  const _ExpenseFormSheet({required this.kostId});

  final String kostId;

  @override
  ConsumerState<_ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends ConsumerState<_ExpenseFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();

  ExpenseCategory _category = ExpenseCategory.electricity;
  DateTime _expenseDate = DateHelper.today();
  Uint8List? _receiptBytes;
  bool _isSaving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expenseDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      locale: const Locale('id', 'ID'),
    );
    if (picked != null && mounted) setState(() => _expenseDate = picked);
  }

  Future<void> _pickReceipt(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > StorageService.maxFileSizeBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Ukuran foto nota maksimal 5 MB.'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
        return;
      }
      if (mounted) setState(() => _receiptBytes = bytes);
    } catch (_) {}
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      String? receiptPath;
      if (_receiptBytes != null) {
        receiptPath =
            await ref.read(storageServiceProvider).uploadPrivateDocument(
                  kostId: widget.kostId,
                  folder: StorageFolders.receipts,
                  bytes: _receiptBytes!,
                );
      }

      final expense = ExpenseModel(
        id: '',
        kostId: widget.kostId,
        category: _category,
        title: _titleController.text.trim(),
        amount: CurrencyFormatter.parse(_amountController.text),
        expenseDate: _expenseDate,
        receiptPath: receiptPath,
        notes: _notesController.text.trim(),
        createdAt: DateTime.now(),
      );

      await ref.read(pmsRepositoryProvider).createExpense(expense);
      if (mounted) Navigator.of(context).pop(true);
    } on PmsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.xl + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Catat Pengeluaran Operasional',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<ExpenseCategory>(
                      initialValue: _category,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Kategori'),
                      items: ExpenseCategory.values
                          .map(
                            (c) => DropdownMenuItem(
                              value: c,
                              child: Text(c.label),
                            ),
                          )
                          .toList(),
                      onChanged: _isSaving
                          ? null
                          : (v) {
                              if (v != null) setState(() => _category = v);
                            },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: InkWell(
                      onTap: _isSaving ? null : _pickDate,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      child: InputDecorator(
                        decoration: const InputDecoration(labelText: 'Tanggal'),
                        child: Text(
                          DateHelper.formatShort(_expenseDate),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Judul Pengeluaran *',
                  hintText: 'Contoh: Token Listrik Umum / Servis AC',
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Judul pengeluaran wajib diisi.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                decoration: const InputDecoration(
                  labelText: 'Nominal *',
                  prefixText: 'Rp ',
                ),
                validator: (v) => CurrencyFormatter.parse(v) <= 0
                    ? 'Nominal harus lebih dari Rp 0.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _notesController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Catatan (Opsional)',
                  hintText: 'Keterangan tambahan atau nama teknisi/toko',
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_receiptBytes != null)
                Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      child: Image.memory(
                        _receiptBytes!,
                        height: 140,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      onPressed: () => setState(() => _receiptBytes = null),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Hapus Foto Nota'),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _isSaving
                          ? null
                          : () => _pickReceipt(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text('Foto Nota'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _isSaving
                          ? null
                          : () => _pickReceipt(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Galeri'),
                    ),
                  ],
                ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: _isSaving ? null : _submit,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.save_outlined),
                label: Text(_isSaving ? 'Menyimpan...' : 'Simpan Pengeluaran'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
