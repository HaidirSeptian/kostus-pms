import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/widgets/loading_overlay.dart';

/// Halaman Aturan Tagihan & Denda:
/// Denda keterlambatan per hari + biaya utilitas default (Listrik, Air, WiFi)
/// untuk mempercepat penerbitan tagihan massal.
class EditBillingRulesScreen extends ConsumerStatefulWidget {
  const EditBillingRulesScreen({super.key, required this.kost});

  final KostProfile kost;

  @override
  ConsumerState<EditBillingRulesScreen> createState() =>
      _EditBillingRulesScreenState();
}

class _EditBillingRulesScreenState
    extends ConsumerState<EditBillingRulesScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _lateFeeController;
  late final TextEditingController _electricityController;
  late final TextEditingController _waterController;
  late final TextEditingController _wifiController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _lateFeeController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.lateFeePerDay),
    );
    _electricityController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultElectricityFee),
    );
    _waterController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultWaterFee),
    );
    _wifiController = TextEditingController(
      text: CurrencyFormatter.formatPlain(widget.kost.defaultWifiFee),
    );
  }

  @override
  void dispose() {
    _lateFeeController.dispose();
    _electricityController.dispose();
    _waterController.dispose();
    _wifiController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(pmsRepositoryProvider).updateKostFields(widget.kost.id, {
        'late_fee_per_day': CurrencyFormatter.parse(_lateFeeController.text),
        'default_electricity_fee':
            CurrencyFormatter.parse(_electricityController.text),
        'default_water_fee': CurrencyFormatter.parse(_waterController.text),
        'default_wifi_fee': CurrencyFormatter.parse(_wifiController.text),
      });
      await ref.read(authControllerProvider).refreshSessionContext();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aturan tagihan & denda disimpan.'),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.of(context).pop();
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
    final theme = Theme.of(context);
    return LoadingOverlay(
      isLoading: _isSaving,
      message: 'Menyimpan aturan tagihan...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Aturan Tagihan & Denda')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xxl,
            ),
            children: [
              Text('Denda Keterlambatan', style: theme.textTheme.titleMedium),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Sistem otomatis menghitung denda harian untuk tagihan yang '
                'melewati tanggal jatuh tempo.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _lateFeeController,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                decoration: const InputDecoration(
                  labelText: 'Denda per Hari',
                  prefixText: 'Rp ',
                  prefixIcon: Icon(Icons.schedule_outlined),
                  helperText: 'Isi 0 jika tidak mengenakan denda harian',
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Biaya Utilitas Default (Tagihan Massal)',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Nilai ini otomatis terisi saat Anda membuat tagihan bulanan massal.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _electricityController,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                decoration: const InputDecoration(
                  labelText: 'Biaya Listrik Default',
                  prefixText: 'Rp ',
                  prefixIcon: Icon(Icons.bolt_rounded),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _waterController,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                decoration: const InputDecoration(
                  labelText: 'Biaya Air Default',
                  prefixText: 'Rp ',
                  prefixIcon: Icon(Icons.water_drop_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _wifiController,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                decoration: const InputDecoration(
                  labelText: 'Biaya WiFi Default',
                  prefixText: 'Rp ',
                  prefixIcon: Icon(Icons.wifi_rounded),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan Aturan Tagihan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
