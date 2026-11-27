import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kostus/core/constants/app_env.dart';
import 'package:kostus/core/theme/app_theme.dart';
import 'package:kostus/core/utils/currency_formatter.dart';
import 'package:kostus/core/utils/date_helper.dart';
import 'package:kostus/core/utils/whatsapp_helper.dart';
import 'package:kostus/features/auth/auth_gate.dart';
import 'package:kostus/features/auth/auth_screen.dart';
import 'package:kostus/features/auth/owner_onboarding_screen.dart';
import 'package:kostus/features/auth/splash_screen.dart';
import 'package:kostus/features/auth/tenant_claim_code_screen.dart';
import 'package:kostus/features/owner_dashboard/owner_main_shell.dart';
import 'package:kostus/features/tenant_portal/tenant_main_shell.dart';
import 'package:kostus/main.dart';
import 'package:kostus/shared/models/models.dart';
import 'package:kostus/shared/providers/auth_provider.dart';
import 'package:kostus/shared/widgets/widgets.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('id_ID');
  });

  group('Utilitas KostUs (Tahap 1)', () {
    test('CurrencyFormatter memformat Rupiah penuh & ringkas dengan akurat', () {
      expect(CurrencyFormatter.format(1500000), 'Rp 1.500.000');
      expect(CurrencyFormatter.compact(750000), '750 rb');
      expect(CurrencyFormatter.compact(1500000), '1,5 jt');
      expect(CurrencyFormatter.parse('Rp 1.500.000'), 1500000);
    });

    test('DateHelper menghitung tenggat H-3 dan keterlambatan dengan tepat', () {
      final anchor = DateTime(2026, 11, 28);
      final hMinus3 = DateHelper.dueCountdown(DateTime(2026, 12, 1), from: anchor);
      expect(hMinus3.shortLabel, 'H-3');
      expect(hMinus3.severity, DueSeverity.approaching);

      final late5 = DateHelper.dueCountdown(DateTime(2026, 11, 23), from: anchor);
      expect(late5.isOverdue, isTrue);
      expect(late5.shortLabel, 'Telat 5 hari');

      final periods = DateHelper.periodOptions(
        monthsBack: 2,
        monthsForward: 1,
        anchor: anchor,
      );
      expect(periods.length, 4);
      expect(periods.first.label, 'Desember 2026');
    });

    test('WhatsAppHelper menormalisasi nomor Indonesia & menyusun URI wa.me', () {
      expect(WhatsAppHelper.normalizePhone('0812-3456-7890'), '6281234567890');
      expect(WhatsAppHelper.normalizePhone('+62 812 3456 7890'), '6281234567890');
      final uri = WhatsAppHelper.buildUri('081234567890', 'Halo KostUs');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/6281234567890');
      expect(uri.queryParameters['text'], 'Halo KostUs');
    });
  });

  group('Model 8 Tabel SQL (Tahap 1)', () {
    test('InvoiceModel menghitung total & mengecualikan kolom GENERATED saat tulis', () {
      final invoice = InvoiceModel.fromJson({
        'id': 'inv-1',
        'kost_id': 'kost-1',
        'tenant_id': 'ten-1',
        'room_id': 'room-1',
        'invoice_number': 'INV-202612-101-ABCD',
        'period_label': 'Desember 2026',
        'billing_year': 2026,
        'billing_month': 12,
        'rent_amount': 1500000,
        'electricity_fee': 150000,
        'water_fee': 50000,
        'wifi_fee': 100000,
        'other_fee': 0,
        'late_fee': 25000,
        'paid_amount': 500000,
        'due_date': '2026-12-05',
        'status': 'partial',
        'payment_method': 'transfer',
        'tenants': {'full_name': 'Budi Santoso', 'phone': '081234567890'},
        'rooms': {'room_number': '101'},
      });

      expect(invoice.totalAmount, 1825000);
      expect(invoice.remainingAmount, 1325000);
      expect(invoice.tenantName, 'Budi Santoso');
      expect(invoice.roomNumber, '101');
      expect(invoice.toWriteJson().containsKey('total_amount'), isFalse);

      final updated = invoice.copyWith(lateFee: 50000, rejectionNote: null);
      expect(updated.totalAmount, 1850000);
    });
  });

  group('Widget Reusable & Autentikasi (Tahap 1 & 2)', () {
    final now = DateTime(2026, 11, 28);
    final ownerProfile = UserProfile(
      id: 'owner-1',
      role: UserRole.owner,
      fullName: 'Ibu Sari',
      phone: '081234567890',
      createdAt: now,
      updatedAt: now,
    );
    final tenantProfile = UserProfile(
      id: 'tenant-1',
      role: UserRole.tenant,
      fullName: 'Andi Pratama',
      phone: '081298765432',
      createdAt: now,
      updatedAt: now,
    );
    final kostProfile = KostProfile(
      id: 'kost-1',
      ownerUserId: 'owner-1',
      name: 'Kost Harmoni',
      address: 'Jl. Melati No. 10',
      ownerName: 'Ibu Sari',
      whatsappNumber: '081234567890',
      createdAt: now,
      updatedAt: now,
    );
    final tenancy = TenantModel(
      id: 'tenancy-1',
      kostId: 'kost-1',
      roomId: 'room-1',
      authUserId: 'tenant-1',
      fullName: 'Andi Pratama',
      phone: '081298765432',
      inviteCode: 'KST-A4B9C2',
      checkInDate: now,
      createdAt: now,
      updatedAt: now,
      room: RoomModel(
        id: 'room-1',
        kostId: 'kost-1',
        roomNumber: '101',
        createdAt: now,
        updatedAt: now,
      ),
    );

    testWidgets('KostUsApp menampilkan panduan konfigurasi & widget reusable',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: KostUsApp(startupIssue: AppEnv.configurationHint),
        ),
      );
      await tester.pump();

      expect(find.text('Koneksi Cloud KostUs'), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Column(
                children: [
                  StatusBadge.invoice(InvoiceStatus.paid),
                  const KpiSummaryCard(
                    title: 'Okupansi',
                    value: '80%',
                    subtitle: '8 dari 10 kamar',
                    icon: Icons.meeting_room_rounded,
                    progress: 0.8,
                  ),
                  const SizedBox(
                    height: 120,
                    child: PrivateImagePreview(path: null),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Lunas'), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      expect(find.text('Belum ada foto'), findsOneWidget);
    });

    testWidgets('SplashScreen tampil dengan merek KostUs', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const SplashScreen(),
        ),
      );
      await tester.pump();

      expect(find.text('KostUs'), findsOneWidget);
      expect(find.text('Manajemen Kost Modern'), findsOneWidget);
    });

    testWidgets('AuthGate mengarahkan ke AuthScreen, Onboarding, Claim Code, & MainShells',
        (tester) async {
      // 1. Belum login -> AuthScreen
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('route-unauthenticated'),
          overrides: [
            authContextProvider.overrideWith(
              (ref) async => const AuthContextState.unauthenticated(),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const AuthGate()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(find.text('Masuk ke KostUs'), findsOneWidget);

      // Beralih ke tab Daftar Akun & cek 2 pilihan peran
      await tester.tap(find.text('Daftar Akun'));
      await tester.pumpAndSettle();
      expect(find.text('Daftar sebagai Pemilik Kost'), findsWidgets);
      expect(find.text('Daftar sebagai Penghuni Kost'), findsOneWidget);

      // 2. Owner belum punya kost -> OwnerOnboardingScreen
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('route-owner-onboarding'),
          overrides: [
            authContextProvider.overrideWith(
              (ref) async => AuthContextState(
                destination: AuthDestination.ownerNeedsOnboarding,
                profile: ownerProfile,
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const AuthGate()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OwnerOnboardingScreen), findsOneWidget);
      expect(find.text('Langkah 1 dari 2'), findsOneWidget);

      // 3. Owner sudah punya kost -> OwnerMainShell (5 tab)
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('route-owner-shell'),
          overrides: [
            authContextProvider.overrideWith(
              (ref) async => AuthContextState(
                destination: AuthDestination.ownerReady,
                profile: ownerProfile,
                kostProfile: kostProfile,
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const AuthGate()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(OwnerMainShell), findsOneWidget);
      for (final label in ['Beranda', 'Kamar', 'Tagihan', 'Keluhan', 'Pengaturan']) {
        expect(find.text(label), findsOneWidget);
      }

      // 4. Tenant belum klaim kode -> TenantClaimCodeScreen
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('route-tenant-claim'),
          overrides: [
            authContextProvider.overrideWith(
              (ref) async => AuthContextState(
                destination: AuthDestination.tenantNeedsClaimCode,
                profile: tenantProfile,
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const AuthGate()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TenantClaimCodeScreen), findsOneWidget);
      expect(find.text('Hubungkan ke Kamar Saya'), findsOneWidget);

      // 5. Tenant aktif -> TenantMainShell (5 tab)
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('route-tenant-shell'),
          overrides: [
            authContextProvider.overrideWith(
              (ref) async => AuthContextState(
                destination: AuthDestination.tenantReady,
                profile: tenantProfile,
                kostProfile: kostProfile,
                activeTenancy: tenancy,
              ),
            ),
          ],
          child: MaterialApp(theme: AppTheme.light, home: const AuthGate()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TenantMainShell), findsOneWidget);
      for (final label in ['Beranda', 'Tagihan', 'Kamar', 'Keluhan', 'Profil']) {
        expect(find.text(label), findsOneWidget);
      }
    });
  });
}
