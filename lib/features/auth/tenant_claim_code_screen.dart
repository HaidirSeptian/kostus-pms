import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/user_profile.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/widgets/loading_overlay.dart';

/// Halaman bagi akun Penghuni Kost yang belum terikat ke kamar aktif untuk
/// memasukkan **Kode Akses** (`KST-XXXXXX`) dari pemilik kost.
class TenantClaimCodeScreen extends ConsumerStatefulWidget {
  const TenantClaimCodeScreen({
    super.key,
    required this.profile,
    this.email,
  });

  final UserProfile profile;
  final String? email;

  @override
  ConsumerState<TenantClaimCodeScreen> createState() =>
      _TenantClaimCodeScreenState();
}

class _TenantClaimCodeScreenState extends ConsumerState<TenantClaimCodeScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _claimCode() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);
    try {
      final result = await ref
          .read(pmsRepositoryProvider)
          .claimTenantInviteCode(_codeController.text.trim().toUpperCase());

      if (!mounted) return;
      _showSnackBar(
        'Berhasil terhubung! Selamat datang, ${result.fullName}.',
        isError: false,
      );
      await ref.read(authControllerProvider).refreshSessionContext();
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } catch (_) {
      if (mounted) {
        _showSnackBar(
          'Gagal memverifikasi kode akses. Silakan coba lagi.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _signOut() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      await ref.read(authControllerProvider).signOut();
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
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
    final displayName = widget.profile.fullName.trim().isNotEmpty
        ? widget.profile.fullName.trim()
        : (widget.email ?? 'Penghuni');

    return LoadingOverlay(
      isLoading: _isSubmitting,
      message: 'Menghubungkan kode akses...',
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Klaim Kode Akses'),
          actions: [
            TextButton.icon(
              onPressed: _isSubmitting ? null : _signOut,
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Keluar'),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Ikon Kunci Akses
                    Center(
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: AppColors.tint(AppColors.accent, 0.2),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.6),
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.vpn_key_rounded,
                          size: 40,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    Text(
                      'Halo, $displayName',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Masukkan Kode Akses unik yang diberikan oleh Pemilik '
                      'Kost Anda saat proses check-in untuk membuka portal '
                      'kamar dan tagihan Anda.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextFormField(
                                controller: _codeController,
                                textCapitalization:
                                    TextCapitalization.characters,
                                textInputAction: TextInputAction.done,
                                inputFormatters: [
                                  _UpperCaseTextFormatter(),
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[A-Za-z0-9\-]'),
                                  ),
                                ],
                                onFieldSubmitted: (_) => _claimCode(),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  letterSpacing: 2.5,
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                                decoration: const InputDecoration(
                                  labelText: 'Kode Akses Penghuni',
                                  hintText: 'KST-A4B9C2',
                                  prefixIcon: Icon(Icons.key_outlined),
                                  helperText:
                                      'Contoh format: KST-A4B9C2 (tanpa spasi)',
                                ),
                                validator: (value) {
                                  final code = value?.trim() ?? '';
                                  if (code.isEmpty) {
                                    return 'Kode akses wajib diisi.';
                                  }
                                  if (code.length < 6) {
                                    return 'Kode akses terlalu pendek. Periksa kembali dari pemilik kost.';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpacing.lg),
                              FilledButton.icon(
                                onPressed: _isSubmitting ? null : _claimCode,
                                icon: const Icon(Icons.link_rounded),
                                label: const Text('Hubungkan ke Kamar Saya'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    // Informasi Akun Aktif & Pintasan Logout
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: Text(
                              widget.email != null
                                  ? 'Masuk sebagai ${widget.email}. Salah akun atau '
                                      'ingin mendaftar sebagai pemilik kost?'
                                  : 'Salah akun atau ingin beralih akun lain?',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          TextButton(
                            onPressed: _isSubmitting ? null : _signOut,
                            child: const Text('Ganti Akun'),
                          ),
                        ],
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
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}
