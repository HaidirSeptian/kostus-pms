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

/// Halaman Masuk & Daftar Akun KostUs (100% Supabase Auth nyata).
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
      debugPrint(
        '[AuthError] code=${e.code} | msg=${e.message} | raw=${e.rawMessage} | cause=${e.cause}',
      );
      if (mounted) {
        _showSnackBar(
          e.message,
          isError: true,
          duration: const Duration(seconds: 6),
        );
      }
    } catch (e) {
      debugPrint('[AuthUnexpectedError] $e');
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
          size: 42,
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
                  _FieldLabel(label: 'Alamat Email'),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: resetEmailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.email],
                    enabled: !isSending,
                    decoration: const InputDecoration(
                      hintText: 'nama@email.com',
                      prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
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
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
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

  void _showSnackBar(
    String message, {
    required bool isError,
    Duration duration = const Duration(seconds: 4),
  }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: duration,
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
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 28,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Identitas Aplikasi KostUs (selalu kontras tinggi di atas permukaan terang)
                    FadeSlideIn(
                      index: 0,
                      child: Column(
                        children: [
                          PressableScale(
                            pressedScale: 0.94,
                            onTap: () {},
                            child: Container(
                              width: 60,
                              height: 60,
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.border),
                                boxShadow: AppShadows.card,
                              ),
                              child: const KostUsBrandLogo(size: 42),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'KostUs',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: AppColors.text,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: Text(
                              _isRegister
                                  ? 'Buat akun untuk mengelola atau menghuni kost Anda'
                                  : 'Kelola kamar, penghuni, dan tagihan kost lebih rapi',
                              key: ValueKey<bool>(_isRegister),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Kartu Form Autentikasi Bersih
                    FadeSlideIn(
                      index: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppColors.border),
                          boxShadow: AppShadows.card,
                        ),
                        padding: const EdgeInsets.all(20),
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Segmented Control Interaktif dengan Sliding Indicator
                                _AuthModeSwitcher(
                                  mode: _mode,
                                  onChanged: _switchMode,
                                ),
                                const SizedBox(height: 20),

                                if (_isRegister) ...[
                                  const _FieldLabel(label: 'Daftar Sebagai'),
                                  const SizedBox(height: 8),
                                  IntrinsicHeight(
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: _RoleOptionCard(
                                            title:
                                                'Daftar sebagai Pemilik Kost',
                                            subtitle:
                                                'Kelola kamar & keuangan',
                                            icon: Icons.apartment_rounded,
                                            selected: _selectedRole ==
                                                UserRole.owner,
                                            onTap: () => setState(
                                              () => _selectedRole =
                                                  UserRole.owner,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: _RoleOptionCard(
                                            title:
                                                'Daftar sebagai Penghuni Kost',
                                            subtitle:
                                                'Cek tagihan & kwitansi',
                                            icon: Icons.vpn_key_outlined,
                                            selected: _selectedRole ==
                                                UserRole.tenant,
                                            onTap: () => setState(
                                              () => _selectedRole =
                                                  UserRole.tenant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  const _FieldLabel(label: 'Nama Lengkap'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _fullNameController,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.name],
                                    decoration: const InputDecoration(
                                      hintText: 'Masukkan nama lengkap',
                                      prefixIcon: Icon(
                                        Icons.person_outline_rounded,
                                        size: 20,
                                      ),
                                    ),
                                    validator: _validateFullName,
                                  ),
                                  const SizedBox(height: 14),
                                  const _FieldLabel(
                                      label: 'Nomor WhatsApp / HP'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _phoneController,
                                    keyboardType: TextInputType.phone,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [
                                      AutofillHints.telephoneNumber,
                                    ],
                                    decoration: const InputDecoration(
                                      hintText: '081234567890',
                                      prefixIcon: Icon(
                                        Icons.phone_outlined,
                                        size: 20,
                                      ),
                                    ),
                                    validator: _validatePhone,
                                  ),
                                  const SizedBox(height: 14),
                                ],

                                // Email
                                const _FieldLabel(label: 'Email'),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  decoration: const InputDecoration(
                                    hintText: 'nama@email.com',
                                    prefixIcon: Icon(
                                      Icons.mail_outline_rounded,
                                      size: 20,
                                    ),
                                  ),
                                  validator: _validateEmail,
                                ),
                                const SizedBox(height: 14),

                                // Password + Lupa Password sebaris rapi
                                Row(
                                  children: [
                                    const Expanded(
                                      child: _FieldLabel(label: 'Kata Sandi'),
                                    ),
                                    if (!_isRegister)
                                      GestureDetector(
                                        onTap: _isSubmitting
                                            ? null
                                            : _showForgotPasswordSheet,
                                        child: Text(
                                          'Lupa Password?',
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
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
                                    hintText: 'Minimal 6 karakter',
                                    prefixIcon: const Icon(
                                      Icons.lock_outline_rounded,
                                      size: 20,
                                    ),
                                    suffixIcon: IconButton(
                                      tooltip: _obscurePassword
                                          ? 'Tampilkan kata sandi'
                                          : 'Sembunyikan kata sandi',
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                        size: 20,
                                      ),
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                    ),
                                  ),
                                  validator: _validatePassword,
                                ),

                                if (_isRegister) ...[
                                  const SizedBox(height: 14),
                                  const _FieldLabel(
                                      label: 'Konfirmasi Kata Sandi'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    controller: _confirmPasswordController,
                                    obscureText: _obscureConfirmPassword,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => _submit(),
                                    decoration: InputDecoration(
                                      hintText: 'Ulangi kata sandi',
                                      prefixIcon: const Icon(
                                        Icons.lock_reset_rounded,
                                        size: 20,
                                      ),
                                      suffixIcon: IconButton(
                                        tooltip: _obscureConfirmPassword
                                            ? 'Tampilkan kata sandi'
                                            : 'Sembunyikan kata sandi',
                                        icon: Icon(
                                          _obscureConfirmPassword
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                          size: 20,
                                        ),
                                        onPressed: () => setState(
                                          () => _obscureConfirmPassword =
                                              !_obscureConfirmPassword,
                                        ),
                                      ),
                                    ),
                                    validator: _validateConfirmPassword,
                                  ),
                                ],

                                const SizedBox(height: 22),

                                PressableScale(
                                  pressedScale: 0.98,
                                  onTap: _isSubmitting ? null : _submit,
                                  child: FilledButton(
                                    onPressed: _isSubmitting ? null : _submit,
                                    child: Text(
                                      _isRegister
                                          ? (_selectedRole == UserRole.owner
                                              ? 'Daftar sebagai Pemilik Kost'
                                              : 'Daftar sebagai Penghuni Kost')
                                          : 'Masuk ke KostUs',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Tautan beralih mode di bawah kartu
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      children: [
                        Text(
                          _isRegister
                              ? 'Sudah punya akun?'
                              : 'Belum punya akun KostUs?',
                          style: theme.textTheme.bodySmall,
                        ),
                        GestureDetector(
                          onTap: _isSubmitting
                              ? null
                              : () => _switchMode(
                                    _isRegister
                                        ? _AuthMode.login
                                        : _AuthMode.register,
                                  ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 4,
                            ),
                            child: Text(
                              _isRegister ? 'Masuk di sini' : 'Daftar Sekarang',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: AppColors.primary,
                                fontSize: 13,
                              ),
                            ),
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
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: AppColors.text,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
    );
  }
}

/// Segmented control interaktif dengan indikator putih yang meluncur mulus.
class _AuthModeSwitcher extends StatelessWidget {
  const _AuthModeSwitcher({required this.mode, required this.onChanged});

  final _AuthMode mode;
  final ValueChanged<_AuthMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final isLogin = mode == _AuthMode.login;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F2EE),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: isLogin ? Alignment.centerLeft : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x120F172A),
                      blurRadius: 6,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _SegmentButton(
                  label: 'Masuk',
                  selected: isLogin,
                  onTap: () => onChanged(_AuthMode.login),
                ),
              ),
              Expanded(
                child: _SegmentButton(
                  label: 'Daftar Akun',
                  selected: !isLogin,
                  onTap: () => onChanged(_AuthMode.register),
                ),
              ),
            ],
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
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: AnimatedDefaultTextStyle(
          duration: const Duration(milliseconds: 180),
          style: Theme.of(context).textTheme.labelLarge!.copyWith(
                fontSize: 13.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                color: selected ? AppColors.text : AppColors.textSecondary,
              ),
          child: Text(label, textAlign: TextAlign.center),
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
      pressedScale: 0.96,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.tint(AppColors.primary, 0.06)
              : AppColors.surfaceSoft,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary
                        : AppColors.tint(AppColors.primary, 0.09),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    icon,
                    size: 17,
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
            const SizedBox(height: 10),
            Text(
              title,
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.text,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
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
