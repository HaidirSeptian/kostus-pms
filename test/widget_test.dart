import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:kostus/core/constants/app_env.dart';
import 'package:kostus/core/theme/app_theme.dart';
import 'package:kostus/core/utils/clipboard_helper.dart';
import 'package:kostus/core/utils/currency_formatter.dart';
import 'package:kostus/core/utils/date_helper.dart';
import 'package:kostus/core/utils/finance_report_pdf_generator.dart';
import 'package:kostus/core/utils/network_health_monitor.dart';
import 'package:kostus/core/utils/receipt_pdf_generator.dart';
import 'package:kostus/core/utils/whatsapp_helper.dart';
import 'package:kostus/shared/data/pms_exception.dart';
import 'package:kostus/features/auth/auth_gate.dart';
import 'package:kostus/features/auth/auth_screen.dart';
import 'package:kostus/features/auth/owner_onboarding_screen.dart';
import 'package:kostus/features/auth/splash_screen.dart';
import 'package:kostus/features/auth/tenant_claim_code_screen.dart';
import 'package:kostus/features/billing_finance/billing_screen.dart';
import 'package:kostus/features/billing_finance/finance_report_screen.dart';
import 'package:kostus/features/billing_finance/invoice_detail_owner_screen.dart';
import 'package:kostus/features/maintenance/owner_maintenance_screen.dart';
import 'package:kostus/features/maintenance/tenant_maintenance_screen.dart';
import 'package:kostus/features/owner_dashboard/owner_dashboard_screen.dart';
import 'package:kostus/features/owner_dashboard/owner_main_shell.dart';
import 'package:kostus/features/owner_settings/edit_billing_rules_screen.dart';
import 'package:kostus/features/owner_settings/edit_kost_profile_screen.dart';
import 'package:kostus/features/owner_settings/edit_payment_settings_screen.dart';
import 'package:kostus/features/owner_settings/manage_announcements_screen.dart';
import 'package:kostus/features/owner_settings/manage_rules_screen.dart';
import 'package:kostus/features/owner_settings/owner_settings_screen.dart';
import 'package:kostus/features/room_management/room_form_screen.dart';
import 'package:kostus/features/room_management/room_list_view.dart';
import 'package:kostus/features/tenant_management/tenant_check_in_screen.dart';
import 'package:kostus/features/tenant_management/tenant_detail_screen.dart';
import 'package:kostus/features/tenant_management/tenant_list_view.dart';
import 'package:kostus/features/tenant_portal/tenant_billing_screen.dart';
import 'package:kostus/features/tenant_portal/tenant_home_screen.dart';
import 'package:kostus/features/tenant_portal/tenant_invoice_detail_screen.dart';
import 'package:kostus/features/tenant_portal/tenant_main_shell.dart';
import 'package:kostus/features/tenant_portal/tenant_profile_screen.dart';
import 'package:kostus/features/tenant_portal/tenant_room_screen.dart';
import 'package:kostus/main.dart';
import 'package:kostus/shared/models/models.dart';
import 'package:kostus/shared/providers/auth_provider.dart';
import 'package:kostus/shared/providers/owner_providers.dart';
import 'package:kostus/shared/providers/realtime_provider.dart';
import 'package:kostus/shared/providers/tenant_providers.dart';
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

    test('WhatsAppHelper menormalisasi nomor Indonesia, menyusun URI wa.me & fallback Clipboard',
        () async {
      expect(WhatsAppHelper.normalizePhone('0812-3456-7890'), '6281234567890');
      expect(WhatsAppHelper.normalizePhone('0896 1234 5678'), '6289612345678');
      expect(WhatsAppHelper.normalizePhone('+62 812 3456 7890'), '6281234567890');
      expect(WhatsAppHelper.normalizePhone('+62 0812-3456-7890'), '6281234567890');
      expect(WhatsAppHelper.normalizePhone('0062 812 3456 7890'), '6281234567890');
      expect(WhatsAppHelper.normalizePhone('81234567890'), '6281234567890');

      final uri = WhatsAppHelper.buildUri('0896-1234-5678', 'Halo KostUs');
      expect(uri.scheme, 'https');
      expect(uri.host, 'wa.me');
      expect(uri.path, '/6289612345678');
      expect(uri.queryParameters['text'], 'Halo KostUs');
      expect(uri.toString(), 'https://wa.me/6289612345678?text=Halo%20KostUs');
    });

    test('PmsErrorMapper memetakan error jaringan Auth & trigger database dengan jelas',
        () {
      final netErr = PmsErrorMapper.map(
        AuthRetryableFetchException(
          message: 'ClientException: Failed to fetch, uri=https://example.supabase.co/auth/v1/signup',
        ),
      );
      expect(netErr.code, 'network');
      expect(netErr.message, contains('Tidak dapat terhubung ke server Supabase'));

      final triggerErr = PmsErrorMapper.map(
        AuthRetryableFetchException(
          message: '{"code":"unexpected_failure","message":"Database error saving new user"}',
          statusCode: '500',
        ),
      );
      expect(triggerErr.message, contains('001_kostus_pms_schema.sql'));

      final grantErr = PmsErrorMapper.map(
        const PostgrestException(
          code: '42501',
          message: 'permission denied for table user_profiles',
          hint: 'GRANT SELECT ON public.user_profiles TO authenticated;',
        ),
      );
      expect(grantErr.code, '42501');
      expect(grantErr.message, contains('002_fix_rpc_functions.sql'));
      expect(grantErr.rawMessage, contains('permission denied for table user_profiles'));

      final http403Err = PmsErrorMapper.map(
        const PostgrestException(
          code: '403',
          message: 'Forbidden',
        ),
      );
      expect(http403Err.code, '403');
      expect(http403Err.message, contains('kode 403'));
      expect(http403Err.rawMessage, 'Forbidden');

      final badJwtErr = PmsErrorMapper.map(
        const AuthApiException(
          'invalid JWT: signature is invalid',
          code: 'bad_jwt',
          statusCode: '403',
        ),
      );
      expect(badJwtErr.message, contains('Sesi Anda telah berakhir'));
    });

    testWidgets(
      'WhatsAppHelper.launchWithFeedback otomatis menyalin pesan ke Clipboard saat launchUrl diblokir',
      (tester) async {
        String? lastClipboardText;
        WhatsAppHelper.debugLaunchOverride = (uri) async => false;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<dynamic, dynamic>;
              lastClipboardText = args['text'] as String?;
              return null;
            }
            if (call.method == 'Clipboard.getData') {
              return <String, dynamic>{'text': lastClipboardText};
            }
            return null;
          },
        );
        addTearDown(() {
          WhatsAppHelper.debugLaunchOverride = null;
          tester.binding.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => WhatsAppHelper.launchWithFeedback(
                        ctx,
                        () => WhatsAppHelper.sendInviteCode(
                          tenantPhone: '0896-1234-5678',
                          tenantName: 'Andi',
                          inviteCode: 'KST-998877',
                          roomNumber: '101',
                          kostName: 'Kost Harmoni',
                        ),
                      ),
                      child: const Text('Tes WA'),
                    ),
                    ElevatedButton(
                      onPressed: () => ClipboardHelper.copyWithFeedback(
                        ctx,
                        text: 'KST-998877',
                        successMessage: 'Kode berhasil disalin!',
                      ),
                      child: const Text('Tes Salin'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        // 1. Klik Tes Salin -> tersalin ke Clipboard + SnackBar muncul
        await tester.tap(find.text('Tes Salin'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();
        expect(lastClipboardText, 'KST-998877');
        expect(find.text('Kode berhasil disalin!'), findsOneWidget);

        // 2. Klik Tes WA (launchUrl diblokir -> otomatis fallback menyalin pesan
        //    lengkap ke Clipboard + SnackBar)
        ScaffoldMessenger.of(tester.element(find.text('Tes WA')))
            .removeCurrentSnackBar();
        await tester.pump();
        await tester.tap(find.text('Tes WA'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();
        expect(lastClipboardText, contains('KST-998877'));
        expect(lastClipboardText, contains('KostUs'));
        expect(find.textContaining('+6289612345678'), findsOneWidget);
      },
    );
  });

  group('Model 8 Tabel SQL & Metrik Dashboard (Tahap 1 & 3)', () {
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

    test('OwnerDashboardMetrics menghitung okupansi, arus kas & tindakan mendesak', () {
      final anchor = DateTime(2026, 11, 28);
      final rooms = [
        RoomModel(
          id: 'r1',
          kostId: 'k1',
          roomNumber: '101',
          status: RoomStatus.occupied,
          priceMonthly: 1500000,
          createdAt: anchor,
          updatedAt: anchor,
        ),
        RoomModel(
          id: 'r2',
          kostId: 'k1',
          roomNumber: '102',
          status: RoomStatus.available,
          priceMonthly: 1500000,
          createdAt: anchor,
          updatedAt: anchor,
        ),
      ];
      final invoices = [
        InvoiceModel(
          id: 'i1',
          kostId: 'k1',
          tenantId: 't1',
          roomId: 'r1',
          invoiceNumber: 'INV-1',
          periodLabel: 'November 2026',
          billingYear: 2026,
          billingMonth: 11,
          rentAmount: 1500000,
          paidAmount: 1500000,
          dueDate: DateTime(2026, 11, 5),
          status: InvoiceStatus.paid,
          paidAt: DateTime(2026, 11, 4),
          createdAt: anchor,
          updatedAt: anchor,
        ),
        InvoiceModel(
          id: 'i2',
          kostId: 'k1',
          tenantId: 't2',
          roomId: 'r2',
          invoiceNumber: 'INV-2',
          periodLabel: 'November 2026',
          billingYear: 2026,
          billingMonth: 11,
          rentAmount: 1200000,
          lateFee: 50000,
          paidAmount: 0,
          dueDate: DateTime(2026, 11, 10),
          status: InvoiceStatus.overdue,
          createdAt: anchor,
          updatedAt: anchor,
        ),
      ];
      final expenses = [
        ExpenseModel(
          id: 'e1',
          kostId: 'k1',
          category: ExpenseCategory.electricity,
          title: 'Token Listrik Umum',
          amount: 400000,
          expenseDate: DateTime(2026, 11, 12),
          createdAt: anchor,
        ),
      ];
      final tickets = [
        MaintenanceTicket(
          id: 'tk1',
          kostId: 'k1',
          tenantId: 't1',
          roomId: 'r1',
          title: 'AC tidak dingin',
          description: 'Sudah 2 hari kurang dingin',
          priority: TicketPriority.high,
          status: TicketStatus.pending,
          createdAt: anchor,
          updatedAt: anchor,
        ),
      ];

      final metrics = OwnerDashboardMetrics.compute(
        rooms: rooms,
        invoices: invoices,
        expenses: expenses,
        tickets: tickets,
        now: anchor,
      );

      expect(metrics.occupancyPercent, 50);
      expect(metrics.monthlyPaidIncome, 1500000);
      expect(metrics.totalOutstandingAmount, 1250000);
      expect(metrics.overdueCount, 1);
      expect(metrics.pendingTickets.length, 1);
      expect(metrics.cashflow6Months.length, 6);
      expect(metrics.cashflow6Months.last.income, 1500000);
      expect(metrics.cashflow6Months.last.expense, 400000);
    });
  });

  group('Widget Reusable, Autentikasi & Modul Operasional Pemilik (Tahap 1–3)', () {
    final now = DateTime(2026, 11, 28);

    setUp(() {
      DateHelper.clock = () => now;
    });

    tearDown(() {
      DateHelper.clock = DateTime.now;
    });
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
      bankName: 'BCA',
      bankAccountNumber: '1234567890',
      bankAccountHolder: 'Sari Dewi',
      rules: const ['Tamu maksimal pukul 22.00 WIB', 'Dilarang merokok di kamar'],
      createdAt: now,
      updatedAt: now,
    );
    final sampleRoomOccupied = RoomModel(
      id: 'room-1',
      kostId: 'kost-1',
      roomNumber: '101',
      floor: 'Lantai 1',
      typeName: 'Deluxe',
      sizeSqm: 12,
      facilities: const ['AC', 'KM Dalam', 'WiFi', 'Kasur', 'Lemari'],
      priceMonthly: 1500000,
      status: RoomStatus.occupied,
      createdAt: now,
      updatedAt: now,
    );
    final sampleRoomAvailable = RoomModel(
      id: 'room-2',
      kostId: 'kost-1',
      roomNumber: '201',
      floor: 'Lantai 2',
      typeName: 'Standar',
      sizeSqm: 9,
      facilities: const ['Kasur', 'WiFi'],
      priceMonthly: 1100000,
      allowTwoPeople: true,
      extraPersonFee: 250000,
      status: RoomStatus.available,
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
      room: sampleRoomOccupied,
    );

    List<Override> ownerDataOverrides({
      List<RoomModel>? rooms,
      List<TenantModel>? activeTenants,
    }) =>
        [
          authContextProvider.overrideWith(
            (ref) async => AuthContextState(
              destination: AuthDestination.ownerReady,
              profile: ownerProfile,
              kostProfile: kostProfile,
            ),
          ),
          ownerRoomsProvider.overrideWith(
            (ref) async => rooms ?? [sampleRoomOccupied, sampleRoomAvailable],
          ),
          ownerActiveTenantsProvider.overrideWith(
            (ref) async => activeTenants ?? [tenancy],
          ),
          ownerHistoryTenantsProvider.overrideWith((ref) async => const []),
          ownerInvoicesProvider.overrideWith((ref) async => const []),
          ownerExpensesProvider.overrideWith((ref) async => const []),
          ownerTicketsProvider.overrideWith((ref) async => const []),
          ownerAnnouncementsProvider.overrideWith((ref) async => const []),
          tenantInvoicesProvider(tenancy.id).overrideWith((ref) async => const []),
        ];

    List<Override> tenantDataOverrides({
      List<InvoiceModel>? invoices,
      List<MaintenanceTicket>? tickets,
      List<AnnouncementModel>? announcements,
    }) =>
        [
          authContextProvider.overrideWith(
            (ref) async => AuthContextState(
              destination: AuthDestination.tenantReady,
              profile: tenantProfile,
              kostProfile: kostProfile,
              activeTenancy: tenancy,
            ),
          ),
          tenantMyInvoicesProvider.overrideWith(
            (ref) async => invoices ?? const [],
          ),
          tenantMyRoomProvider.overrideWith((ref) async => sampleRoomOccupied),
          tenantMyTicketsProvider.overrideWith(
            (ref) async => tickets ?? const [],
          ),
          tenantAnnouncementsProvider.overrideWith(
            (ref) async => announcements ?? const [],
          ),
        ];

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

    testWidgets('AuthGate mengarahkan ke seluruh rute dengan tepat',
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
          overrides: ownerDataOverrides(),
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
          overrides: tenantDataOverrides(),
          child: MaterialApp(theme: AppTheme.light, home: const AuthGate()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TenantMainShell), findsOneWidget);
      for (final label in ['Beranda', 'Tagihan', 'Kamar', 'Keluhan', 'Profil']) {
        expect(find.text(label), findsOneWidget);
      }
    });

    testWidgets(
      'Dashboard Pemilik, Grid Kamar, Form Kamar & Penghuni bebas overflow di layar 360dp',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        // 1. Dashboard Pemilik
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s3-dashboard'),
            overrides: ownerDataOverrides(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const OwnerDashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kost Harmoni'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('Arus Kas 6 Bulan Terakhir'), findsOneWidget);

        // 2. Manajemen Kamar (Grid + Filter Lantai & Status)
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s3-rooms'),
            overrides: ownerDataOverrides(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const RoomListView(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kamar 101'), findsOneWidget);
        expect(find.text('Kamar 201'), findsOneWidget);
        expect(find.text('Andi Pratama'), findsOneWidget);

        // 3. Form Tambah Kamar
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s3-room-form'),
            overrides: ownerDataOverrides(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const RoomFormScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Tambah Kamar Baru'), findsOneWidget);

        // 4. Daftar Penghuni + Check-In + Detail Penghuni
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s3-tenants'),
            overrides: ownerDataOverrides(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const TenantListView(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Andi Pratama'), findsOneWidget);
        expect(find.text('KST-A4B9C2'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s3-check-in'),
            overrides: ownerDataOverrides(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const TenantCheckInScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Check-In Penghuni Baru'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s3-tenant-detail'),
            overrides: ownerDataOverrides(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: TenantDetailScreen(tenantId: tenancy.id),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kode Akses Aplikasi Penghuni'), findsOneWidget);
        expect(find.text('KST-A4B9C2'), findsOneWidget);
      },
    );

    test('Generator PDF Kwitansi & Laporan Laba Rugi menghasilkan dokumen PDF valid',
        () async {
      final paidInvoice = InvoiceModel(
        id: 'inv-paid',
        kostId: kostProfile.id,
        tenantId: tenancy.id,
        roomId: sampleRoomOccupied.id,
        invoiceNumber: 'INV-202611-101-AA11',
        periodLabel: 'November 2026',
        billingYear: 2026,
        billingMonth: 11,
        rentAmount: 1500000,
        electricityFee: 100000,
        wifiFee: 50000,
        paidAmount: 1650000,
        dueDate: DateTime(2026, 11, 5),
        status: InvoiceStatus.paid,
        paymentMethod: PaymentMethod.transfer,
        paidAt: DateTime(2026, 11, 4),
        createdAt: now,
        updatedAt: now,
        tenantName: 'Andi Pratama',
        tenantPhone: '081298765432',
        roomNumber: '101',
      );
      final partialInvoice = paidInvoice.copyWith(
        id: 'inv-dp',
        invoiceNumber: 'INV-202611-101-BB22',
        paidAmount: 500000,
        status: InvoiceStatus.partial,
      );
      final sampleExpense = ExpenseModel(
        id: 'exp-1',
        kostId: kostProfile.id,
        category: ExpenseCategory.electricity,
        title: 'Token Listrik Koridor',
        amount: 350000,
        expenseDate: DateTime(2026, 11, 10),
        notes: 'PLN Prabayar',
        createdAt: now,
      );

      final receiptPaidBytes = await ReceiptPdfGenerator.buildBytes(
        invoice: paidInvoice,
        kost: kostProfile,
      );
      expect(receiptPaidBytes.length, greaterThan(500));
      expect(String.fromCharCodes(receiptPaidBytes.take(5)), '%PDF-');

      final receiptDpBytes = await ReceiptPdfGenerator.buildBytes(
        invoice: partialInvoice,
        kost: kostProfile,
      );
      expect(receiptDpBytes.length, greaterThan(500));
      expect(String.fromCharCodes(receiptDpBytes.take(5)), '%PDF-');

      final reportBytes = await FinanceReportPdfGenerator.buildBytes(
        kost: kostProfile,
        periodLabel: 'November 2026',
        paidInvoices: [paidInvoice, partialInvoice],
        expenses: [sampleExpense],
      );
      expect(reportBytes.length, greaterThan(500));
      expect(String.fromCharCodes(reportBytes.take(5)), '%PDF-');
    });

    testWidgets(
      'Modul Tagihan, Detail Verifikasi & Laporan Laba Rugi bebas overflow di layar 360dp',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final pendingInvoice = InvoiceModel(
          id: 'inv-pending',
          kostId: kostProfile.id,
          tenantId: tenancy.id,
          roomId: sampleRoomOccupied.id,
          invoiceNumber: 'INV-202611-101-CC33',
          periodLabel: 'November 2026',
          billingYear: 2026,
          billingMonth: 11,
          rentAmount: 1500000,
          electricityFee: 100000,
          paidAmount: 0,
          dueDate: DateTime(2026, 11, 5),
          status: InvoiceStatus.pendingVerification,
          paymentMethod: PaymentMethod.transfer,
          createdAt: now,
          updatedAt: now,
          tenantName: 'Andi Pratama',
          tenantPhone: '081298765432',
          roomNumber: '101',
        );
        final paidInvoice = InvoiceModel(
          id: 'inv-paid-2',
          kostId: kostProfile.id,
          tenantId: tenancy.id,
          roomId: sampleRoomOccupied.id,
          invoiceNumber: 'INV-202610-101-DD44',
          periodLabel: 'Oktober 2026',
          billingYear: 2026,
          billingMonth: 10,
          rentAmount: 1500000,
          paidAmount: 1500000,
          dueDate: DateTime(2026, 10, 5),
          status: InvoiceStatus.paid,
          paymentMethod: PaymentMethod.qris,
          paidAt: DateTime(2026, 11, 3),
          createdAt: now,
          updatedAt: now,
          tenantName: 'Andi Pratama',
          tenantPhone: '081298765432',
          roomNumber: '101',
        );
        final expense = ExpenseModel(
          id: 'exp-1',
          kostId: kostProfile.id,
          category: ExpenseCategory.maintenance,
          title: 'Servis AC Kamar 101',
          amount: 250000,
          expenseDate: DateTime(2026, 11, 14),
          createdAt: now,
        );

        final stage4Overrides = [
          ...ownerDataOverrides(),
          ownerInvoicesProvider.overrideWith(
            (ref) async => [pendingInvoice, paidInvoice],
          ),
          ownerExpensesProvider.overrideWith((ref) async => [expense]),
        ];

        // 1. BillingScreen
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s4-billing'),
            overrides: stage4Overrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const BillingScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Buat Tagihan Massal'), findsOneWidget);
        expect(find.text('Menunggu Verifikasi'), findsWidgets);
        expect(find.text('Andi Pratama'), findsOneWidget);

        // 2. InvoiceDetailOwnerScreen
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s4-invoice-detail'),
            overrides: stage4Overrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: InvoiceDetailOwnerScreen(invoiceId: pendingInvoice.id),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Setujui Lunas Penuh'), 200);
        expect(find.text('Setujui Lunas Penuh'), findsOneWidget);
        expect(find.text('Catat Pembayaran Sebagian / DP'), findsOneWidget);

        // 3. FinanceReportScreen
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s4-finance'),
            overrides: stage4Overrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const FinanceReportScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Laporan Laba Rugi'), findsOneWidget);
        expect(find.text('Ekspor Laporan Laba Rugi PDF'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Servis AC Kamar 101'), 200);
        expect(find.text('Servis AC Kamar 101'), findsOneWidget);
      },
    );

    testWidgets(
      'Portal Penghuni, Keluhan 2 Arah & Pengaturan Pemilik bebas overflow di layar 360dp',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final activeInvoice = InvoiceModel(
          id: 'inv-active',
          kostId: kostProfile.id,
          tenantId: tenancy.id,
          roomId: sampleRoomOccupied.id,
          invoiceNumber: 'INV-202611-101-EE55',
          periodLabel: 'November 2026',
          billingYear: 2026,
          billingMonth: 11,
          rentAmount: 1500000,
          electricityFee: 100000,
          paidAmount: 500000,
          dueDate: DateTime(2026, 12, 1),
          status: InvoiceStatus.partial,
          rejectionNote: 'Foto bukti sebelumnya buram',
          createdAt: now,
          updatedAt: now,
          tenantName: 'Andi Pratama',
          roomNumber: '101',
        );
        final paidInvoice = activeInvoice.copyWith(
          id: 'inv-paid-3',
          invoiceNumber: 'INV-202610-101-FF66',
          periodLabel: 'Oktober 2026',
          paidAmount: 1600000,
          status: InvoiceStatus.paid,
          rejectionNote: null,
          paidAt: DateTime(2026, 10, 4),
        );
        final sampleTicket = MaintenanceTicket(
          id: 'tk-1',
          kostId: kostProfile.id,
          tenantId: tenancy.id,
          roomId: sampleRoomOccupied.id,
          title: 'Kran Air Menetes',
          description: 'Kran wastafel kamar mandi terus menetes.',
          priority: TicketPriority.medium,
          status: TicketStatus.inProgress,
          ownerNote: 'Tukang dijadwalkan besok pagi.',
          createdAt: now,
          updatedAt: now,
          tenantName: 'Andi Pratama',
          tenantPhone: '081298765432',
          roomNumber: '101',
        );
        final sampleAnnouncement = AnnouncementModel(
          id: 'ann-1',
          kostId: kostProfile.id,
          title: 'Kuras Tandon Air Minggu Ini',
          body: 'Air akan dimatikan sementara pukul 09.00-11.00 WIB.',
          isPinned: true,
          createdAt: now,
        );

        final tenantOverrides = tenantDataOverrides(
          invoices: [activeInvoice, paidInvoice],
          tickets: [sampleTicket],
          announcements: [sampleAnnouncement],
        );

        // 1. TenantHomeScreen
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s5-tenant-home'),
            overrides: tenantOverrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const TenantHomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Bayar Sekarang'), findsOneWidget);
        expect(find.text('Lapor Kerusakan'), findsOneWidget);
        expect(find.text('Chat Pemilik (WA)'), findsOneWidget);

        // 2. TenantBillingScreen & TenantInvoiceDetailScreen
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s5-tenant-billing'),
            overrides: tenantOverrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const TenantBillingScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('November 2026'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s5-tenant-invoice-detail'),
            overrides: tenantOverrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: TenantInvoiceDetailScreen(invoiceId: activeInvoice.id),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Unggah Bukti Transfer'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Unggah Bukti Transfer'), findsOneWidget);
        expect(find.text('1234567890'), findsOneWidget);

        // 3. TenantRoomScreen & TenantProfileScreen
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s5-tenant-room'),
            overrides: tenantOverrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const TenantRoomScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Tata Tertib Kost'), 200);
        expect(find.text('Tata Tertib Kost'), findsOneWidget);

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s5-tenant-profile'),
            overrides: tenantOverrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const TenantProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kontak Darurat'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Keluar dari Akun'), 200);
        expect(find.text('Keluar dari Akun'), findsOneWidget);

        // 4. Maintenance (Tenant & Owner)
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s5-tenant-tickets'),
            overrides: tenantOverrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const TenantMaintenanceScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kran Air Menetes'), findsOneWidget);
        expect(find.text('Catatan Balasan Pemilik'), findsOneWidget);

        final ownerStage5Overrides = [
          ...ownerDataOverrides(),
          ownerTicketsProvider.overrideWith((ref) async => [sampleTicket]),
          ownerAnnouncementsProvider.overrideWith(
            (ref) async => [sampleAnnouncement],
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s5-owner-tickets'),
            overrides: ownerStage5Overrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const OwnerMaintenanceScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Keluhan & Perbaikan'), findsOneWidget);

        // 5. OwnerSettingsScreen + Sub-halaman
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s5-owner-settings'),
            overrides: ownerStage5Overrides,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const OwnerSettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Profil & Branding Kost'), findsOneWidget);
        expect(find.text('Rekening & QRIS Pembayaran'), findsOneWidget);
        expect(find.text('Kelola Pengumuman Kost'), findsOneWidget);

        for (final (idx, screen) in <Widget>[
          EditKostProfileScreen(kost: kostProfile),
          EditPaymentSettingsScreen(kost: kostProfile),
          EditBillingRulesScreen(kost: kostProfile),
          ManageRulesScreen(kost: kostProfile),
          ManageAnnouncementsScreen(kostId: kostProfile.id),
        ].indexed) {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey('s5-settings-sub-$idx'),
              overrides: ownerStage5Overrides,
              child: MaterialApp(theme: AppTheme.light, home: screen),
            ),
          );
          await tester.pumpAndSettle();
        }
      },
    );

    test('Realtime dispatcher menyegarkan provider yang tepat untuk Pemilik & Penghuni',
        () {
      final ownerInvalidated = <ProviderOrFamily>[];
      for (final table in RealtimeSyncedTable.values) {
        dispatchRealtimeTableInvalidation(
          table: table,
          role: UserRole.owner,
          invalidate: ownerInvalidated.add,
        );
      }
      expect(ownerInvalidated, contains(ownerRoomsProvider));
      expect(ownerInvalidated, contains(ownerInvoicesProvider));
      expect(ownerInvalidated, contains(ownerTicketsProvider));
      expect(ownerInvalidated, contains(ownerAnnouncementsProvider));

      final tenantInvalidated = <ProviderOrFamily>[];
      for (final table in RealtimeSyncedTable.values) {
        dispatchRealtimeTableInvalidation(
          table: table,
          role: UserRole.tenant,
          invalidate: tenantInvalidated.add,
        );
      }
      expect(tenantInvalidated, contains(tenantMyRoomProvider));
      expect(tenantInvalidated, contains(tenantMyInvoicesProvider));
      expect(tenantInvalidated, contains(tenantMyTicketsProvider));
      expect(tenantInvalidated, contains(tenantAnnouncementsProvider));
    });

    testWidgets(
      'NetworkStatusBanner menampilkan peringatan offline/timeout ramah di layar 360dp',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          NetworkHealthMonitor.instance.reportOnline();
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey('s6-network-banner'),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const Scaffold(
                body: NetworkStatusBanner(
                  child: Center(child: Text('Konten Utama')),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Koneksi internet terputus. Periksa jaringan Anda.'),
            findsNothing);

        NetworkHealthMonitor.instance.reportOffline();
        await tester.pumpAndSettle();
        expect(find.text('Koneksi internet terputus. Periksa jaringan Anda.'),
            findsOneWidget);
        expect(find.text('Coba Lagi'), findsOneWidget);

        NetworkHealthMonitor.instance.reportTimeout();
        await tester.pumpAndSettle();
        expect(
          find.text('Koneksi ke server lambat (timeout). Silakan coba lagi.'),
          findsOneWidget,
        );

        NetworkHealthMonitor.instance.reportOnline();
        await tester.pumpAndSettle();
        expect(find.text('Koneksi internet kembali terhubung.'), findsOneWidget);
      },
    );
  });
}
