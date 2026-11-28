import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_enums.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/widgets/loading_overlay.dart';
import '../../shared/widgets/motion_widgets.dart';
import 'splash_screen.dart';

enum _AuthMode { login, register }

/// Halaman Masuk & Daftar Akun Baru (100% Supabase Auth nyata).
///
/// Pengguna yang mendaftar memilih peran secara eksplisit:
/// - **Daftar sebagai Pemilik Kost** (`role: 'owner'`)
/// - **Daftar sebagai Penghuni Kost** (`role: 'tenant'`)
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  _AuthMode _mode = _AuthMode.login;
  UserRole _selectedRole = UserRole.owner;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  bool get _isRegister => _mode == _AuthMode.register;

  void _switchMode(_AuthMode mode) {
    if (_mode == mode || _isSubmitting) return;
    setState(() {
      _mode = mode;
      _passwordController.clear();
      _confirmPasswordController.clear();
    });
    _formKey.currentState?.reset();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);
    try {
      final controller = ref.read(authControllerProvider);
      if (_isRegister) {
        final result = await controller.signUp(
          email: _emailController.text,
          password: _passwordController.text,
          role: _selectedRole,
          fullName: _fullNameController.text,
          phone: _phoneController.text,
        );
        if (!mounted) return;
        if (result.requiresEmailConfirmation) {
          await _showEmailConfirmationDialog(result.email);
          if (mounted) _switchMode(_AuthMode.login);
        } else {
          _showSnackBar(
            'Akun berhasil dibuat! Mengarahkan ke halaman Anda...',
            isError: false,
          );
        }
      } else {
        await controller.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } catch (_) {
      if (mounted) {
        _showSnackBar(
          'Gagal memproses permintaan. Silakan coba lagi.',
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _showEmailConfirmationDialog(String email) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.mark_email_read_rounded,
          color: AppColors.success,
          size: 44,
        ),
        title: const Text('Verifikasi Email Anda'),
        content: Text(
          'Pendaftaran berhasil! Kami telah mengirim tautan konfirmasi ke '
          '$email.\n\nSilakan buka kotak masuk (atau folder spam) email Anda, '
          'klik tautan verifikasi, lalu masuk kembali ke aplikasi KostUs.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  Future<void> _showForgotPasswordSheet() async {
    final resetEmailController =
        TextEditingController(text: _emailController.text.trim());
    final resetFormKey = GlobalKey<FormState>();
    var isSending = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.sm,
              AppSpacing.xl,
              AppSpacing.xl + bottomInset,
            ),
            child: Form(
              key: resetFormKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Atur Ulang Kata Sandi',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Masukkan email akun KostUs Anda. Kami akan mengirimkan '
                    'tautan untuk membuat kata sandi baru.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextFormField(
                    controller: resetEmailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.email],
                    enabled: !isSending,
                    decoration: const InputDecoration(
                      labelText: 'Alamat Email',
                      hintText: 'nama@email.com',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: _validateEmail,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    onPressed: isSending
                        ? null
                        : () async {
                            if (!(resetFormKey.currentState?.validate() ??
                                false)) {
                              return;
                            }
                            setSheetState(() => isSending = true);
                            try {
                              await ref
                                  .read(authControllerProvider)
                                  .sendPasswordResetEmail(
                                    resetEmailController.text,
                                  );
                              if (!ctx.mounted) return;
                              Navigator.of(ctx).pop();
                              _showSnackBar(
                                'Tautan atur ulang kata sandi telah dikirim ke '
                                '${resetEmailController.text.trim()}.',
                                isError: false,
                              );
                            } on PmsException catch (e) {
                              if (ctx.mounted) {
                                Navigator.of(ctx).pop();
                                _showSnackBar(e.message, isError: true);
                              }
                            } finally {
                              if (ctx.mounted) {
                                setSheetState(() => isSending = false);
                              }
                            }
                          },
                    icon: isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded),
                    label: Text(
                      isSending ? 'Mengirim...' : 'Kirim Tautan Reset',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    resetEmailController.dispose();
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

  String? _validateEmail(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Email wajib diisi.';
    if (!_emailRegex.hasMatch(text)) {
      return 'Format email tidak valid (contoh: nama@email.com).';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final text = value ?? '';
    if (text.isEmpty) return 'Kata sandi wajib diisi.';
    if (text.length < 6) return 'Kata sandi minimal 6 karakter.';
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if ((value ?? '').isEmpty) return 'Konfirmasi kata sandi wajib diisi.';
    if (value != _passwordController.text) {
      return 'Konfirmasi kata sandi tidak cocok.';
    }
    return null;
  }

  String? _validateFullName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Nama lengkap wajib diisi.';
    if (text.length < 2) return 'Nama lengkap terlalu singkat.';
    return null;
  }

  String? _validatePhone(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Nomor WhatsApp / HP wajib diisi.';
    if (!WhatsAppHelper.isValidPhone(text)) {
      return 'Nomor HP tidak valid (contoh: 081234567890).';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return LoadingOverlay(
      isLoading: _isSubmitting,
      message: _isRegister ? 'Mendaftarkan akun...' : 'Memeriksa kredensial...',
      child: Scaffold(
        body: Stack(
          children: [
            // Latar dekoratif melengkung Midnight Teal di bagian atas layar
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 255,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF062021),
                      AppColors.primary,
                      AppColors.primaryLight,
                    ],
                  ),
                  borderRadius: BorderRadius.vertical(
                    bottom: Radius.circular(36),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned(
                      right: -32,
                      top: -28,
                      child: Container(
                        width: 150,
                        height: 150,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.accent.withValues(alpha: 0.25),
                              AppColors.accent.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.xl,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header Brand
                        FadeSlideIn(
                          index: 0,
                          child: Column(
                            children: [
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.surface,
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(
                                      color: AppColors.accent
                                          .withValues(alpha: 0.75),
                                      width: 1.6,
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x33000000),
                                        blurRadius: 18,
                                        offset: Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: const KostUsBrandLogo(size: 56),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                'KostUs',
                                textAlign: TextAlign.center,
                                style:
                                    theme.textTheme.headlineMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _isRegister
                                    ? 'Buat akun baru untuk mengelola atau menghuni kost Anda'
                                    : 'Masuk untuk mengakses operasional & tagihan kost',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.85),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xl),

                        // Kartu Utama Auth
                        FadeSlideIn(
                          index: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(24),
                              border:
                                  Border.all(color: const Color(0xFFECE6DC)),
                              boxShadow: AppShadows.elevated,
                            ),
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            child: AnimatedSize(
                              duration: const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              alignment: Alignment.topCenter,
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                              // Toggle Masuk / Daftar
                              _AuthModeSwitcher(
                                mode: _mode,
                                onChanged: _switchMode,
                              ),
                              const SizedBox(height: AppSpacing.xl),

                              if (_isRegister) ...[
                                Text(
                                  'Pilih Jenis Akun',
                                  style: theme.textTheme.labelLarge,
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _RoleOptionCard(
                                          title: 'Daftar sebagai Pemilik Kost',
                                          subtitle:
                                              'Kelola kamar, penghuni & keuangan',
                                          icon: Icons.apartment_rounded,
                                          selected:
                                              _selectedRole == UserRole.owner,
                                          onTap: () => setState(
                                            () =>
                                                _selectedRole = UserRole.owner,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.md),
                                      Expanded(
                                        child: _RoleOptionCard(
                                          title: 'Daftar sebagai Penghuni Kost',
                                          subtitle:
                                              'Bayar sewa, kwitansi & keluhan',
                                          icon: Icons.vpn_key_rounded,
                                          selected:
                                              _selectedRole == UserRole.tenant,
                                          onTap: () => setState(
                                            () =>
                                                _selectedRole = UserRole.tenant,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: AppSpacing.lg),
                                TextFormField(
                                  controller: _fullNameController,
                                  textCapitalization: TextCapitalization.words,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.name],
                                  decoration: const InputDecoration(
                                    labelText: 'Nama Lengkap',
                                    hintText: 'Masukkan nama lengkap Anda',
                                    prefixIcon: Icon(Icons.person_outline_rounded),
                                  ),
                                  validator: _validateFullName,
                                ),
                                const SizedBox(height: AppSpacing.md),
                                TextFormField(
                                  controller: _phoneController,
                                  keyboardType: TextInputType.phone,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [
                                    AutofillHints.telephoneNumber,
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Nomor WhatsApp / HP',
                                    hintText: 'Contoh: 081234567890',
                                    prefixIcon: Icon(Icons.phone_outlined),
                                  ),
                                  validator: _validatePhone,
                                ),
                                const SizedBox(height: AppSpacing.md),
                              ],

                              // Email
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                autofillHints: const [AutofillHints.email],
                                decoration: const InputDecoration(
                                  labelText: 'Email',
                                  hintText: 'nama@email.com',
                                  prefixIcon: Icon(Icons.email_outlined),
                                ),
                                validator: _validateEmail,
                              ),
                              const SizedBox(height: AppSpacing.md),

                              // Password
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                textInputAction: _isRegister
                                    ? TextInputAction.next
                                    : TextInputAction.done,
                                autofillHints: [
                                  _isRegister
                                      ? AutofillHints.newPassword
                                      : AutofillHints.password,
                                ],
                                onFieldSubmitted:
                                    _isRegister ? null : (_) => _submit(),
                                decoration: InputDecoration(
                                  labelText: 'Kata Sandi',
                                  hintText: 'Minimal 6 karakter',
                                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                                  suffixIcon: IconButton(
                                    tooltip: _obscurePassword
                                        ? 'Tampilkan kata sandi'
                                        : 'Sembunyikan kata sandi',
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                    onPressed: () => setState(
                                      () => _obscurePassword = !_obscurePassword,
                                    ),
                                  ),
                                ),
                                validator: _validatePassword,
                              ),

                              if (_isRegister) ...[
                                const SizedBox(height: AppSpacing.md),
                                TextFormField(
                                  controller: _confirmPasswordController,
                                  obscureText: _obscureConfirmPassword,
                                  textInputAction: TextInputAction.done,
                                  onFieldSubmitted: (_) => _submit(),
                                  decoration: InputDecoration(
                                    labelText: 'Konfirmasi Kata Sandi',
                                    hintText: 'Ulangi kata sandi Anda',
                                    prefixIcon:
                                        const Icon(Icons.lock_reset_rounded),
                                    suffixIcon: IconButton(
                                      tooltip: _obscureConfirmPassword
                                          ? 'Tampilkan kata sandi'
                                          : 'Sembunyikan kata sandi',
                                      icon: Icon(
                                        _obscureConfirmPassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                      onPressed: () => setState(
                                        () => _obscureConfirmPassword =
                                            !_obscureConfirmPassword,
                                      ),
                                    ),
                                  ),
                                  validator: _validateConfirmPassword,
                                ),
                              ] else ...[
                                const SizedBox(height: AppSpacing.xs),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    onPressed: _isSubmitting
                                        ? null
                                        : _showForgotPasswordSheet,
                                    child: const Text('Lupa Password?'),
                                  ),
                                ),
                              ],

                              const SizedBox(height: AppSpacing.lg),

                              FilledButton(
                                onPressed: _isSubmitting ? null : _submit,
                                child: Text(
                                  _isRegister
                                      ? (_selectedRole == UserRole.owner
                                          ? 'Daftar sebagai Pemilik Kost'
                                          : 'Daftar sebagai Penghuni Kost')
                                      : 'Masuk ke KostUs',
                                ),
                              ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.lg),

                        // Tautan ganti mode di bawah kartu
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _isRegister
                                  ? 'Sudah punya akun?'
                                  : 'Belum punya akun KostUs?',
                              style: theme.textTheme.bodySmall,
                            ),
                            TextButton(
                              onPressed: _isSubmitting
                                  ? null
                                  : () => _switchMode(
                                        _isRegister
                                            ? _AuthMode.login
                                            : _AuthMode.register,
                                      ),
                              child: Text(
                                _isRegister
                                    ? 'Masuk di sini'
                                    : 'Daftar Sekarang',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthModeSwitcher extends StatelessWidget {
  const _AuthModeSwitcher({required this.mode, required this.onChanged});

  final _AuthMode mode;
  final ValueChanged<_AuthMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentButton(
              label: 'Masuk',
              selected: mode == _AuthMode.login,
              onTap: () => onChanged(_AuthMode.login),
            ),
          ),
          Expanded(
            child: _SegmentButton(
              label: 'Daftar Akun',
              selected: mode == _AuthMode.register,
              onTap: () => onChanged(_AuthMode.register),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      pressedScale: 0.96,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSm + 2),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x280F3D3E),
                    blurRadius: 8,
                    offset: Offset(0, 3),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
        ),
      ),
    );
  }
}

class _RoleOptionCard extends StatelessWidget {
  const _RoleOptionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PressableScale(
      pressedScale: 0.95,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.tint(AppColors.primary, 0.08)
              : AppColors.surfaceSoft,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary
                        : AppColors.tint(AppColors.primary, 0.1),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: selected ? Colors.white : AppColors.primary,
                  ),
                ),
                const Spacer(),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: selected ? AppColors.primary : AppColors.textMuted,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              title,
              style: theme.textTheme.labelMedium?.copyWith(
                color: selected ? AppColors.primary : AppColors.text,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
