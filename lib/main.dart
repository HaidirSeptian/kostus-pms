import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/constants/app_env.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_gate.dart';
import 'shared/data/pms_exception.dart';
import 'shared/widgets/empty_state_view.dart';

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
          : const AuthGate(),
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
