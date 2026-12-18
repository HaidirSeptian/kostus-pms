import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_env.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/network_status_banner.dart';
import '../owner_dashboard/owner_main_shell.dart';
import '../tenant_portal/tenant_main_shell.dart';
import 'auth_screen.dart';
import 'owner_onboarding_screen.dart';
import 'splash_screen.dart';
import 'tenant_claim_code_screen.dart';

/// Gerbang routing otomatis berdasarkan sesi Supabase Auth & status profil:
/// - Belum login -> [AuthScreen]
/// - Pemilik belum punya kost -> [OwnerOnboardingScreen]
/// - Pemilik sudah punya kost -> [OwnerMainShell]
/// - Penghuni belum klaim kode akses -> [TenantClaimCodeScreen]
/// - Penghuni sudah terikat kamar aktif -> [TenantMainShell]
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authAsync = ref.watch(authContextProvider);

    return authAsync.when(
      loading: () => const SplashScreen(),
      error: (error, _) {
        final mapped = error is PmsException ? error : PmsErrorMapper.map(error);
        final isConnectionIssue =
            mapped.code == 'timeout' || mapped.code == 'network';
        final host = Uri.tryParse(AppEnv.supabaseUrl)?.host ?? AppEnv.supabaseUrl;
        final rawText = (mapped.rawMessage ?? '').trim();
        final detailParts = <String>[
          mapped.message,
          if (isConnectionIssue)
            'Server: $host\n'
                'Pastikan jaringan internet aktif dan proyek Supabase masih berjalan (tidak paused/terhapus).'
          else if ((mapped.code ?? '').isNotEmpty || rawText.isNotEmpty)
            'Server ($host): ${[
              if ((mapped.code ?? '').isNotEmpty) 'kode ${mapped.code}',
              if (rawText.isNotEmpty && rawText != mapped.message) rawText,
            ].join(' — ')}',
        ];
        final message = detailParts.join('\n\n');
        return Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    EmptyStateView.error(
                      message: message,
                      onRetry: () => ref.invalidate(authContextProvider),
                    ),
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          await ref.read(authControllerProvider).signOut();
                        } catch (_) {
                          ref.invalidate(authContextProvider);
                        }
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                      ),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Keluar & Masuk Ulang'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      data: (state) {
        switch (state.destination) {
          case AuthDestination.unauthenticated:
            return const NetworkStatusBanner(child: AuthScreen());
          case AuthDestination.ownerNeedsOnboarding:
            return OwnerOnboardingScreen(profile: state.profile!);
          case AuthDestination.ownerReady:
            return const OwnerMainShell();
          case AuthDestination.tenantNeedsClaimCode:
            return TenantClaimCodeScreen(
              profile: state.profile!,
              email: state.user?.email,
            );
          case AuthDestination.tenantReady:
            return const TenantMainShell();
        }
      },
    );
  }
}
