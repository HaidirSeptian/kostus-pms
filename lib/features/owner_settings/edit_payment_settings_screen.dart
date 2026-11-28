import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/data/storage_service.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/widgets/loading_overlay.dart';

/// Halaman Edit Rekening Bank & Gambar QRIS Pemilik Kost.
class EditPaymentSettingsScreen extends ConsumerStatefulWidget {
  const EditPaymentSettingsScreen({super.key, required this.kost});

  final KostProfile kost;

  @override
  ConsumerState<EditPaymentSettingsScreen> createState() =>
      _EditPaymentSettingsScreenState();
}

class _EditPaymentSettingsScreenState
    extends ConsumerState<EditPaymentSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  late final TextEditingController _bankNameController;
  late final TextEditingController _bankNumberController;
  late final TextEditingController _bankHolderController;

  String? _existingQrisUrl;
  Uint8List? _newQrisBytes;
  bool _removeQris = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _bankNameController = TextEditingController(text: widget.kost.bankName);
    _bankNumberController =
        TextEditingController(text: widget.kost.bankAccountNumber);
    _bankHolderController =
        TextEditingController(text: widget.kost.bankAccountHolder);
    _existingQrisUrl = widget.kost.qrisImageUrl;
  }

  @override
  void dispose() {
    _bankNameController.dispose();
    _bankNumberController.dispose();
    _bankHolderController.dispose();
    super.dispose();
  }

  Future<void> _pickQris() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1440,
        maxHeight: 1440,
        imageQuality: 88,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > StorageService.maxFileSizeBytes) {
        if (mounted) {
          _showSnackBar('Ukuran gambar QRIS maksimal 5 MB.', isError: true);
        }
        return;
      }
      if (mounted) {
        setState(() {
          _newQrisBytes = bytes;
          _removeQris = false;
        });
      }
    } catch (_) {
      if (mounted) _showSnackBar('Gagal memilih gambar QRIS.', isError: true);
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      final storage = ref.read(storageServiceProvider);
      var qrisUrl = _removeQris ? null : _existingQrisUrl;
      if (_newQrisBytes != null) {
        qrisUrl = await storage.uploadPublicImage(
          kostId: widget.kost.id,
          folder: StorageFolders.qris,
          bytes: _newQrisBytes!,
        );
      }

      await ref.read(pmsRepositoryProvider).updateKostFields(widget.kost.id, {
        'bank_name': _bankNameController.text.trim(),
        'bank_account_number': _bankNumberController.text.trim(),
        'bank_account_holder': _bankHolderController.text.trim(),
        'qris_image_url': qrisUrl,
      });

      if ((_newQrisBytes != null || _removeQris) &&
          _existingQrisUrl != null &&
          _existingQrisUrl!.isNotEmpty) {
        try {
          await storage.deletePublicFile(_existingQrisUrl!);
        } catch (_) {}
      }

      await ref.read(authControllerProvider).refreshSessionContext();
      if (!mounted) return;
      _showSnackBar('Informasi pembayaran berhasil disimpan.', isError: false);
      Navigator.of(context).pop();
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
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
    final hasAnyQris = _newQrisBytes != null ||
        (!_removeQris &&
            _existingQrisUrl != null &&
            _existingQrisUrl!.isNotEmpty);

    return LoadingOverlay(
      isLoading: _isSaving,
      message: 'Menyimpan rekening & QRIS...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Rekening & QRIS Pembayaran')),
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
              TextFormField(
                controller: _bankNameController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Nama Bank',
                  hintText: 'BCA, Mandiri, BRI, BNI',
                  prefixIcon: Icon(Icons.account_balance_outlined),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _bankNumberController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nomor Rekening',
                  prefixIcon: Icon(Icons.credit_card_outlined),
                ),
                validator: (v) {
                  final number = v?.trim() ?? '';
                  if (_bankNameController.text.trim().isNotEmpty &&
                      number.isEmpty) {
                    return 'Nomor rekening wajib diisi jika nama bank terisi.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _bankHolderController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Atas Nama Rekening',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                validator: (v) {
                  if (_bankNumberController.text.trim().isNotEmpty &&
                      (v?.trim().isEmpty ?? true)) {
                    return 'Nama pemilik rekening wajib diisi.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Gambar QRIS Pembayaran',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Tampil di halaman pembayaran penghuni agar dapat dipindai langsung.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              if (hasAnyQris) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: Container(
                    height: 220,
                    color: AppColors.surface,
                    child: _newQrisBytes != null
                        ? Image.memory(_newQrisBytes!, fit: BoxFit.contain)
                        : CachedNetworkImage(
                            imageUrl: _existingQrisUrl!,
                            fit: BoxFit.contain,
                            placeholder: (context, url) => const Center(
                              child: CircularProgressIndicator(),
                            ),
                            errorWidget: (context, url, error) => const Center(
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.sm,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _isSaving ? null : _pickQris,
                      icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                      label: const Text('Ganti Gambar QRIS'),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      onPressed: _isSaving
                          ? null
                          : () => setState(() {
                                _newQrisBytes = null;
                                _removeQris = true;
                              }),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Hapus QRIS'),
                    ),
                  ],
                ),
              ] else
                OutlinedButton.icon(
                  onPressed: _isSaving ? null : _pickQris,
                  icon: const Icon(Icons.qr_code_2_rounded),
                  label: const Text('Unggah Gambar QRIS'),
                ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan Pengaturan Pembayaran'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
