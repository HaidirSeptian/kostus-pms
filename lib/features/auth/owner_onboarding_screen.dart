import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/data/storage_service.dart';
import '../../shared/models/kost_profile.dart';
import '../../shared/models/user_profile.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/widgets/loading_overlay.dart';

/// Wizard Onboarding 2 langkah bagi Pemilik Kost baru agar langsung siap
/// beroperasi tanpa bantuan programmer.
///
/// - Langkah 1: Nama Kost, Alamat, Nama Pemilik, Nomor WhatsApp & opsional Logo.
/// - Langkah 2: Rekening Bank, opsional QRIS & Denda Keterlambatan per hari.
class OwnerOnboardingScreen extends ConsumerStatefulWidget {
  const OwnerOnboardingScreen({super.key, required this.profile});

  final UserProfile profile;

  @override
  ConsumerState<OwnerOnboardingScreen> createState() =>
      _OwnerOnboardingScreenState();
}

class _OwnerOnboardingScreenState extends ConsumerState<OwnerOnboardingScreen> {
  final _step1FormKey = GlobalKey<FormState>();
  final _step2FormKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  // Langkah 1
  late final TextEditingController _kostNameController;
  late final TextEditingController _addressController;
  late final TextEditingController _ownerNameController;
  late final TextEditingController _whatsappController;
  Uint8List? _logoBytes;

  // Langkah 2
  late final TextEditingController _bankNameController;
  late final TextEditingController _bankNumberController;
  late final TextEditingController _bankHolderController;
  late final TextEditingController _lateFeeController;
  Uint8List? _qrisBytes;

  int _currentStep = 0;
  bool _isSaving = false;
  String _savingMessage = 'Menyimpan profil kost...';

  /// Disimpan bila baris `kost_profiles` sudah berhasil dibuat tetapi upload
  /// media gagal, agar percobaan ulang tidak membuat baris kost ganda.
  String? _createdKostId;

  @override
  void initState() {
    super.initState();
    _kostNameController = TextEditingController();
    _addressController = TextEditingController();
    _ownerNameController = TextEditingController(text: widget.profile.fullName);
    _whatsappController = TextEditingController(text: widget.profile.phone);

    _bankNameController = TextEditingController();
    _bankNumberController = TextEditingController();
    _bankHolderController = TextEditingController(text: widget.profile.fullName);
    _lateFeeController = TextEditingController(text: '0');
  }

  @override
  void dispose() {
    _kostNameController.dispose();
    _addressController.dispose();
    _ownerNameController.dispose();
    _whatsappController.dispose();
    _bankNameController.dispose();
    _bankNumberController.dispose();
    _bankHolderController.dispose();
    _lateFeeController.dispose();
    super.dispose();
  }

  Future<void> _pickImage({required bool isLogo}) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: isLogo ? 1024 : 1440,
        maxHeight: isLogo ? 1024 : 1440,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > StorageService.maxFileSizeBytes) {
        if (mounted) {
          _showSnackBar(
            'Ukuran gambar terlalu besar. Maksimal 5 MB.',
            isError: true,
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        if (isLogo) {
          _logoBytes = bytes;
        } else {
          _qrisBytes = bytes;
        }
      });
    } catch (_) {
      if (mounted) {
        _showSnackBar('Gagal memilih gambar dari galeri.', isError: true);
      }
    }
  }

  void _nextStep() {
    FocusScope.of(context).unfocus();
    if (!(_step1FormKey.currentState?.validate() ?? false)) return;
    if (_bankHolderController.text.trim().isEmpty &&
        _ownerNameController.text.trim().isNotEmpty) {
      _bankHolderController.text = _ownerNameController.text.trim();
    }
    setState(() => _currentStep = 1);
  }

  Future<void> _submitOnboarding() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    if (!(_step2FormKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSaving = true;
      _savingMessage = 'Menyimpan profil kost...';
    });

    try {
      final repo = ref.read(pmsRepositoryProvider);
      final storage = ref.read(storageServiceProvider);
      final now = DateTime.now();

      final payload = KostProfile(
        id: _createdKostId ?? '',
        ownerUserId: widget.profile.id,
        name: _kostNameController.text.trim(),
        address: _addressController.text.trim(),
        ownerName: _ownerNameController.text.trim(),
        whatsappNumber: _whatsappController.text.trim(),
        bankName: _bankNameController.text.trim(),
        bankAccountNumber: _bankNumberController.text.trim(),
        bankAccountHolder: _bankHolderController.text.trim(),
        lateFeePerDay: CurrencyFormatter.parse(_lateFeeController.text),
        createdAt: now,
        updatedAt: now,
      );

      // 1. Buat baris `kost_profiles` terlebih dahulu agar kebijakan RLS
      //    `is_kost_owner(kostId)` terpenuhi sebelum mengunggah ke Storage.
      final KostProfile kost;
      if (_createdKostId == null) {
        kost = await repo.createKostProfile(payload);
        _createdKostId = kost.id;
      } else {
        kost = await repo.updateKostProfile(payload);
      }

      // 2. Unggah Logo & QRIS opsional ke bucket publik `kost-public-media`.
      final mediaUpdates = <String, dynamic>{};
      if (_logoBytes != null) {
        if (mounted) {
          setState(() => _savingMessage = 'Mengunggah logo kost...');
        }
        mediaUpdates['logo_url'] = await storage.uploadPublicImage(
          kostId: kost.id,
          folder: StorageFolders.logo,
          bytes: _logoBytes!,
        );
      }

      if (_qrisBytes != null) {
        if (mounted) {
          setState(() => _savingMessage = 'Mengunggah gambar QRIS...');
        }
        mediaUpdates['qris_image_url'] = await storage.uploadPublicImage(
          kostId: kost.id,
          folder: StorageFolders.qris,
          bytes: _qrisBytes!,
        );
      }

      if (mediaUpdates.isNotEmpty) {
        if (mounted) {
          setState(() => _savingMessage = 'Menyelesaikan pengaturan...');
        }
        await repo.updateKostFields(kost.id, mediaUpdates);
      }

      // 3. Muat ulang AuthContext agar AuthGate langsung membuka OwnerMainShell.
      await ref.read(authControllerProvider).refreshSessionContext();
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } catch (_) {
      if (mounted) {
        _showSnackBar(
          'Gagal menyimpan pengaturan kost. Silakan coba lagi.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari Akun?'),
        content: const Text(
          'Anda akan keluar dan kembali ke halaman masuk. Pengisian profil '
          'kost yang belum disimpan tidak akan tersimpan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      try {
        await ref.read(authControllerProvider).signOut();
      } on PmsException catch (e) {
        if (mounted) _showSnackBar(e.message, isError: true);
      }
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
    final theme = Theme.of(context);

    return LoadingOverlay(
      isLoading: _isSaving,
      message: _savingMessage,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Setup Kost Pertama'),
          actions: [
            TextButton.icon(
              onPressed: _isSaving ? null : _confirmLogout,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Keluar'),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Stepper Header
                    _WizardProgressHeader(currentStep: _currentStep),
                    const SizedBox(height: AppSpacing.xl),

                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: _currentStep == 0
                            ? _buildStep1(theme)
                            : _buildStep2(theme),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1(ThemeData theme) {
    return Form(
      key: _step1FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Profil & Identitas Kost',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Informasi ini akan tampil pada aplikasi penghuni, pesan pengingat '
            'WhatsApp, dan kwitansi pembayaran resmi.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xl),

          // Upload Logo Kost (opsional)
          Center(
            child: _ImageUploadBox(
              bytes: _logoBytes,
              label: 'Upload Logo Kost (Opsional)',
              hint: 'Format JPG/PNG/WEBP, maks. 5 MB',
              icon: Icons.add_photo_alternate_outlined,
              isSquare: true,
              onPick: () => _pickImage(isLogo: true),
              onRemove: _logoBytes == null
                  ? null
                  : () => setState(() => _logoBytes = null),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          TextFormField(
            controller: _kostNameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nama Properti Kost *',
              hintText: 'Contoh: Kost Harmoni Residence',
              helperText:
                  'Nama properti kost Anda di dalam aplikasi KostUs',
              prefixIcon: Icon(Icons.apartment_rounded),
            ),
            validator: (value) {
              if ((value?.trim() ?? '').isEmpty) {
                return 'Nama kost wajib diisi.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),

          TextFormField(
            controller: _addressController,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Alamat Lengkap Kost *',
              hintText: 'Jl. Contoh No. 12, Kecamatan, Kota',
              prefixIcon: Icon(Icons.location_on_outlined),
              alignLabelWithHint: true,
            ),
            validator: (value) {
              if ((value?.trim() ?? '').isEmpty) {
                return 'Alamat lengkap kost wajib diisi.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),

          TextFormField(
            controller: _ownerNameController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nama Pemilik / Pengelola *',
              hintText: 'Nama yang tertera pada kwitansi & WA',
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            validator: (value) {
              if ((value?.trim() ?? '').isEmpty) {
                return 'Nama pemilik wajib diisi.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),

          TextFormField(
            controller: _whatsappController,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Nomor WhatsApp Pemilik *',
              hintText: 'Contoh: 081234567890',
              prefixIcon: Icon(Icons.chat_outlined),
              helperText: 'Digunakan penghuni untuk menghubungi Anda langsung',
            ),
            validator: (value) {
              final text = value?.trim() ?? '';
              if (text.isEmpty) return 'Nomor WhatsApp wajib diisi.';
              if (!WhatsAppHelper.isValidPhone(text)) {
                return 'Nomor WhatsApp tidak valid.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.xl),

          FilledButton.icon(
            onPressed: _nextStep,
            icon: const Icon(Icons.arrow_forward_rounded),
            iconAlignment: IconAlignment.end,
            label: const Text('Lanjut ke Info Pembayaran'),
          ),
        ],
      ),
    );
  }

  Widget _buildStep2(ThemeData theme) {
    return Form(
      key: _step2FormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Informasi Pembayaran & Denda',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Penghuni akan mentransfer langsung ke rekening atau QRIS Anda '
            'tanpa potongan biaya admin. Seluruh data ini dapat diubah kapan '
            'saja melalui menu Pengaturan.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.xl),

          TextFormField(
            controller: _bankNameController,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nama Bank',
              hintText: 'Contoh: BCA, Mandiri, BRI, BNI',
              prefixIcon: Icon(Icons.account_balance_outlined),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          TextFormField(
            controller: _bankNumberController,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nomor Rekening',
              hintText: 'Masukkan nomor rekening tujuan transfer',
              prefixIcon: Icon(Icons.credit_card_outlined),
            ),
            validator: (value) {
              final number = value?.trim() ?? '';
              final bank = _bankNameController.text.trim();
              if (bank.isNotEmpty && number.isEmpty) {
                return 'Nomor rekening wajib diisi jika nama bank terisi.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.md),

          TextFormField(
            controller: _bankHolderController,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Atas Nama Rekening',
              hintText: 'Nama pemilik rekening',
              prefixIcon: Icon(Icons.badge_outlined),
            ),
            validator: (value) {
              final holder = value?.trim() ?? '';
              final number = _bankNumberController.text.trim();
              if (number.isNotEmpty && holder.isEmpty) {
                return 'Nama pemilik rekening wajib diisi.';
              }
              return null;
            },
          ),
          const SizedBox(height: AppSpacing.lg),

          // Upload QRIS (opsional)
          Text(
            'Gambar QRIS Pembayaran (Opsional)',
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: AppSpacing.sm),
          _ImageUploadBox(
            bytes: _qrisBytes,
            label: 'Unggah Gambar QRIS Kost Anda',
            hint: 'Penghuni dapat memindai QRIS ini langsung di aplikasi',
            icon: Icons.qr_code_2_rounded,
            isSquare: false,
            onPick: () => _pickImage(isLogo: false),
            onRemove: _qrisBytes == null
                ? null
                : () => setState(() => _qrisBytes = null),
          ),
          const SizedBox(height: AppSpacing.lg),

          TextFormField(
            controller: _lateFeeController,
            keyboardType: TextInputType.number,
            inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'Denda Keterlambatan per Hari',
              prefixText: 'Rp ',
              prefixIcon: Icon(Icons.schedule_outlined),
              helperText:
                  'Isi 0 jika kost Anda tidak menerapkan denda harian otomatis',
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          Row(
            children: [
              Expanded(
                flex: 2,
                child: OutlinedButton(
                  onPressed:
                      _isSaving ? null : () => setState(() => _currentStep = 0),
                  child: const Text('Kembali'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                flex: 3,
                child: FilledButton.icon(
                  onPressed: _isSaving ? null : _submitOnboarding,
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: const Text('Simpan & Mulai'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WizardProgressHeader extends StatelessWidget {
  const _WizardProgressHeader({required this.currentStep});

  final int currentStep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Row(
          children: [
            _StepDot(
              number: '1',
              label: 'Profil Kost',
              active: currentStep >= 0,
              completed: currentStep > 0,
            ),
            Expanded(
              child: Container(
                height: 2.5,
                margin: const EdgeInsets.only(bottom: 20, left: 8, right: 8),
                decoration: BoxDecoration(
                  color: currentStep > 0 ? AppColors.primary : AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            _StepDot(
              number: '2',
              label: 'Pembayaran & Denda',
              active: currentStep >= 1,
              completed: false,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Langkah ${currentStep + 1} dari 2',
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.accent,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.number,
    required this.label,
    required this.active,
    required this.completed,
  });

  final String number;
  final String label;
  final bool active;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.border;
    return Column(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: active ? AppColors.primary : AppColors.surface,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2),
          ),
          alignment: Alignment.center,
          child: completed
              ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
              : Text(
                  number,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: active ? Colors.white : AppColors.textMuted,
                      ),
                ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: active ? AppColors.primary : AppColors.textSecondary,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
        ),
      ],
    );
  }
}

class _ImageUploadBox extends StatelessWidget {
  const _ImageUploadBox({
    required this.bytes,
    required this.label,
    required this.hint,
    required this.icon,
    required this.isSquare,
    required this.onPick,
    this.onRemove,
  });

  final Uint8List? bytes;
  final String label;
  final String hint;
  final IconData icon;
  final bool isSquare;
  final VoidCallback onPick;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (bytes != null) {
      return Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            child: Container(
              width: isSquare ? 120 : double.infinity,
              height: isSquare ? 120 : 180,
              color: AppColors.background,
              child: Image.memory(bytes!, fit: BoxFit.contain),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            alignment: WrapAlignment.center,
            children: [
              TextButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Ganti Gambar'),
              ),
              if (onRemove != null)
                TextButton.icon(
                  onPressed: onRemove,
                  style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Hapus'),
                ),
            ],
          ),
        ],
      );
    }

    return InkWell(
      onTap: onPick,
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      child: Container(
        width: isSquare ? 220 : double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.lg,
        ),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(color: AppColors.border, width: 1.2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.tint(AppColors.primary, 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: AppColors.primary, size: 26),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              label,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
