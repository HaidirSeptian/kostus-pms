import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/constants/app_env.dart';
import 'core/theme/app_theme.dart';
import 'shared/data/pms_exception.dart';
import 'shared/widgets/empty_state_view.dart';
import 'shared/widgets/status_badge.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Format tanggal & angka lokal Bahasa Indonesia.
  await initializeDateFormatting('id_ID');
  Intl.defaultLocale = 'id_ID';

  String? startupIssue;
  if (!AppEnv.isConfigured) {
    startupIssue = AppEnv.configurationHint;
  } else {
    try {
      await Supabase.initialize(
        url: AppEnv.supabaseUrl.trim(),
        publishableKey: AppEnv.supabaseAnonKey.trim(),
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.pkce,
        ),
      );
    } catch (error) {
      startupIssue = PmsErrorMapper.map(error).message;
    }
  }

  runApp(
    ProviderScope(
      child: KostUsApp(startupIssue: startupIssue),
    ),
  );
}

/// Root widget aplikasi KostUs.
class KostUsApp extends StatelessWidget {
  const KostUsApp({super.key, this.startupIssue});

  /// Terisi bila kredensial Supabase belum dikonfigurasi atau gagal inisialisasi.
  final String? startupIssue;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KostUs',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [
        Locale('id', 'ID'),
        Locale('en', 'US'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: startupIssue != null
          ? _ConfigurationNoticeScreen(message: startupIssue!)
          : const _FoundationReadyScreen(),
    );
  }
}

/// Ditampilkan bila `SUPABASE_URL` / `SUPABASE_ANON_KEY` belum diisi sehingga
/// developer mendapat panduan jelas tanpa crash layar merah.
class _ConfigurationNoticeScreen extends StatelessWidget {
  const _ConfigurationNoticeScreen({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: EmptyStateView(
          icon: Icons.settings_ethernet_rounded,
          iconColor: AppColors.accent,
          title: 'Koneksi Cloud KostUs',
          message: message,
        ),
      ),
    );
  }
}

/// Layar status fondasi produksi Tahap 1 (akan digantikan oleh `AuthGate` pada
/// Tahap 2 tanpa data dummy maupun role switcher buatan).
class _FoundationReadyScreen extends StatelessWidget {
  const _FoundationReadyScreen();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = Supabase.instance.client.auth.currentSession;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                        child: Image.asset(
                          'assets/images/logo_kostus.png',
                          width: 84,
                          height: 84,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => Container(
                            width: 84,
                            height: 84,
                            decoration: BoxDecoration(
                              color: AppColors.tint(AppColors.primary),
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusLg),
                            ),
                            child: const Icon(
                              Icons.apartment_rounded,
                              size: 44,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text('KostUs', style: theme.textTheme.headlineSmall),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Manajemen Operasional Rumah Kost',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      const StatusBadge(
                        label: 'Supabase Terhubung',
                        color: AppColors.success,
                        icon: Icons.cloud_done_rounded,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        session == null
                            ? 'Sesi autentikasi siap (belum ada pengguna masuk).'
                            : 'Sesi aktif: ${session.user.email ?? session.user.id}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
