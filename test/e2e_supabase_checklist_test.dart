import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kostus/core/constants/app_env.dart';
import 'package:kostus/core/utils/receipt_pdf_generator.dart';
import 'package:kostus/shared/data/storage_service.dart';
import 'package:kostus/shared/data/supabase_pms_repository.dart';
import 'package:kostus/shared/models/models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Penyimpanan sesi in-memory terisolasi agar 3 klien Supabase dalam 1 proses
/// benar-benar merepresentasikan 3 HP fisik terpisah (HP Pemilik A, HP Penghuni,
/// dan HP Pemilik B).
class _IsolatedMemoryGotrueStorage extends GotrueAsyncStorage {
  final Map<String, String> _store = {};

  @override
  Future<String?> getItem({required String key}) async => _store[key];

  @override
  Future<void> removeItem({required String key}) async {
    _store.remove(key);
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    _store[key] = value;
  }
}

/// PNG 1x1 piksel valid (untuk uji upload foto kamar, QRIS, KTP & bukti bayar).
final Uint8List _validTinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

SupabaseClient _createDeviceClient() {
  return SupabaseClient(
    AppEnv.supabaseUrl.trim(),
    AppEnv.supabaseAnonKey.trim(),
    authOptions: AuthClientOptions(
      authFlowType: AuthFlowType.implicit,
      pkceAsyncStorage: _IsolatedMemoryGotrueStorage(),
    ),
  );
}

/// Pengujian otomatis seluruh **7 Poin Checklist Wajib 2 HP + Isolasi RLS**
/// langsung terhadap server Supabase nyata.
///
/// Cara menjalankan terhadap proyek Supabase Anda:
/// ```powershell
/// flutter test test/e2e_supabase_checklist_test.dart `
///   --dart-define=SUPABASE_URL=https://PROJECT_REF.supabase.co `
///   --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
/// ```
/// *(Catatan: Matikan sementara "Confirm email" di Authentication -> Providers -> Email
/// agar akun simulasi langsung memperoleh sesi aktif).*
void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  test(
    'Simulasi Penuh 7 Checklist Pra-Rilis (HP 1 Pemilik, HP 2 Penghuni, & Isolasi Kost B)',
    () async {
      if (!AppEnv.isConfigured) {
        markTestSkipped(
          'Lewati E2E live: jalankan dengan --dart-define=SUPABASE_URL=... '
          'dan --dart-define=SUPABASE_ANON_KEY=... untuk menguji langsung ke server Supabase.',
        );
        return;
      }

      final stamp = DateTime.now().millisecondsSinceEpoch;
      final ownerAEmail = 'owner.a.$stamp@kostus-test.local';
      final tenantEmail = 'tenant.101.$stamp@kostus-test.local';
      final ownerBEmail = 'owner.b.$stamp@kostus-test.local';
      const password = 'KostUs#2026!Secure';

      final hp1Client = _createDeviceClient();
      final hp2Client = _createDeviceClient();
      final hp3Client = _createDeviceClient();

      final ownerARepo = SupabasePmsRepository(hp1Client);
      final ownerAStorage = StorageService(hp1Client);

      final tenantRepo = SupabasePmsRepository(hp2Client);
      final tenantStorage = StorageService(hp2Client);

      final ownerBRepo = SupabasePmsRepository(hp3Client);
      final ownerBStorage = StorageService(hp3Client);

      String? kostAId;
      String? kostBId;

      try {
        // =====================================================================
        // 1. HP 1 (Pemilik A): Daftar -> Profil Kost, Rekening, QRIS -> 2 Kamar + Foto
        // =====================================================================
        final ownerASignUp = await hp1Client.auth.signUp(
          email: ownerAEmail,
          password: password,
          data: {
            'role': 'owner',
            'full_name': 'Pemilik Kost A',
            'phone': '081211112222',
          },
        );
        expect(
          ownerASignUp.session,
          isNotNull,
          reason:
              'Sesi kosong. Pastikan opsi "Confirm email" dimatikan sementara di Supabase Auth.',
        );

        final now = DateTime.now();
        var kostA = await ownerARepo.createKostProfile(
          KostProfile(
            id: '',
            ownerUserId: ownerASignUp.user!.id,
            name: 'Kost Harmoni A ($stamp)',
            address: 'Jl. Merdeka No. 101',
            ownerName: 'Bapak Budi',
            whatsappNumber: '081211112222',
            bankName: 'BCA',
            bankAccountNumber: '8881234567',
            bankAccountHolder: 'Budi Hartono',
            lateFeePerDay: 25000,
            defaultElectricityFee: 100000,
            defaultWifiFee: 50000,
            createdAt: now,
            updatedAt: now,
          ),
        );
        kostAId = kostA.id;

        final qrisUrl = await ownerAStorage.uploadPublicImage(
          kostId: kostA.id,
          folder: StorageFolders.qris,
          bytes: _validTinyPng,
        );
        kostA = await ownerARepo.updateKostFields(kostA.id, {
          'qris_image_url': qrisUrl,
        });
        expect(kostA.hasQris, isTrue);

        final roomPhotoUrl = await ownerAStorage.uploadPublicImage(
          kostId: kostA.id,
          folder: StorageFolders.rooms,
          bytes: _validTinyPng,
        );

        final room101 = await ownerARepo.createRoom(
          RoomModel(
            id: '',
            kostId: kostA.id,
            roomNumber: '101',
            floor: 'Lantai 1',
            typeName: 'Deluxe',
            sizeSqm: 12,
            facilities: const ['AC', 'KM Dalam', 'WiFi'],
            priceMonthly: 1500000,
            photoUrls: [roomPhotoUrl],
            createdAt: now,
            updatedAt: now,
          ),
        );
        await ownerARepo.createRoom(
          RoomModel(
            id: '',
            kostId: kostA.id,
            roomNumber: '102',
            floor: 'Lantai 1',
            typeName: 'Standar',
            sizeSqm: 9,
            facilities: const ['Kasur', 'WiFi'],
            priceMonthly: 1100000,
            photoUrls: [roomPhotoUrl],
            createdAt: now,
            updatedAt: now,
          ),
        );

        // =====================================================================
        // 2. HP 1 (Pemilik A): Check-in penghuni ke Kamar 101 + foto KTP privat
        // =====================================================================
        final ktpPath = await ownerAStorage.uploadPrivateDocument(
          kostId: kostA.id,
          folder: StorageFolders.ktp,
          bytes: _validTinyPng,
        );
        final checkIn = await ownerARepo.checkInTenant(
          kostId: kostA.id,
          roomId: room101.id,
          fullName: 'Andi Penghuni',
          phone: '081299998888',
          billingDay: 5,
          ktpPhotoPath: ktpPath,
        );
        expect(checkIn.inviteCode, startsWith('KST-'));
        expect(checkIn.roomNumber, '101');

        // =====================================================================
        // 3. HP 2 (Penghuni): Daftar -> Klaim Kode Akses -> Cek Kamar 101 & Foto
        // =====================================================================
        final tenantSignUp = await hp2Client.auth.signUp(
          email: tenantEmail,
          password: password,
          data: {
            'role': 'tenant',
            'full_name': 'Andi Penghuni',
            'phone': '081299998888',
          },
        );
        expect(tenantSignUp.session, isNotNull);

        final claimed =
            await tenantRepo.claimTenantInviteCode(checkIn.inviteCode);
        expect(claimed.kostId, kostA.id);
        expect(claimed.roomId, room101.id);

        final tenantRoom = await tenantRepo.fetchMyRoom(room101.id);
        expect(tenantRoom, isNotNull);
        expect(tenantRoom!.roomNumber, '101');
        expect(tenantRoom.facilities, containsAll(['AC', 'KM Dalam', 'WiFi']));
        expect(tenantRoom.photoUrls, contains(roomPhotoUrl));

        // =====================================================================
        // 4. HP 1 (Pemilik A): Buat Tagihan Massal -> Cek muncul di HP 2
        // =====================================================================
        final createdInvoices = await ownerARepo.generateMonthlyInvoices(
          kostId: kostA.id,
          billingYear: now.year,
          billingMonth: now.month,
          electricityFee: 100000,
          wifiFee: 50000,
        );
        expect(createdInvoices, 1);

        final tenantInvoices =
            await tenantRepo.fetchTenantInvoices(claimed.tenantId);
        expect(tenantInvoices.length, 1);
        expect(tenantInvoices.first.totalAmount, 1650000);

        // =====================================================================
        // 5. HP 2 (Penghuni): Lihat rekening/QRIS -> Unggah Bukti Transfer -> Cek HP 1
        // =====================================================================
        final kostSeenByTenant = await tenantRepo.fetchKostById(kostA.id);
        expect(kostSeenByTenant?.bankAccountNumber, '8881234567');
        expect(kostSeenByTenant?.qrisImageUrl, qrisUrl);

        final proofPath = await tenantStorage.uploadPrivateDocument(
          kostId: kostA.id,
          folder: StorageFolders.payments,
          bytes: _validTinyPng,
          userId: tenantSignUp.user!.id,
        );
        await tenantRepo.submitPaymentProof(
          invoiceId: tenantInvoices.first.id,
          proofPath: proofPath,
          method: PaymentMethod.qris,
        );

        final pendingForOwner = await ownerARepo.fetchInvoices(
          kostA.id,
          statuses: [InvoiceStatus.pendingVerification],
        );
        expect(pendingForOwner.length, 1);

        // =====================================================================
        // 6. HP 1 (Pemilik A): Buka Signed URL -> Setujui Lunas -> Kwitansi PDF 2 HP
        // =====================================================================
        final signedProofUrl = await ownerAStorage.getSignedUrl(proofPath);
        expect(signedProofUrl, contains('token='));

        final verified = await ownerARepo.verifyInvoicePayment(
          invoiceId: pendingForOwner.first.id,
          approve: true,
          method: PaymentMethod.qris,
        );
        expect(verified.status, InvoiceStatus.paid);

        final refreshedTenantInv =
            (await tenantRepo.fetchTenantInvoices(claimed.tenantId)).first;
        expect(refreshedTenantInv.status, InvoiceStatus.paid);

        final ownerPdf = await ReceiptPdfGenerator.buildBytes(
          invoice: verified,
          kost: kostA,
        );
        final tenantPdf = await ReceiptPdfGenerator.buildBytes(
          invoice: refreshedTenantInv,
          kost: kostSeenByTenant!,
        );
        expect(ownerPdf.length, greaterThan(500));
        expect(tenantPdf.length, greaterThan(500));

        // =====================================================================
        // 7. Uji Isolasi Keamanan: Pemilik Kost B TIDAK BISA melihat data Kost A
        // =====================================================================
        final ownerBSignUp = await hp3Client.auth.signUp(
          email: ownerBEmail,
          password: password,
          data: {
            'role': 'owner',
            'full_name': 'Pemilik Kost B',
            'phone': '081377776666',
          },
        );
        expect(ownerBSignUp.session, isNotNull);

        final kostB = await ownerBRepo.createKostProfile(
          KostProfile(
            id: '',
            ownerUserId: ownerBSignUp.user!.id,
            name: 'Kost Melati B ($stamp)',
            createdAt: now,
            updatedAt: now,
          ),
        );
        kostBId = kostB.id;

        expect(await ownerBRepo.fetchRooms(kostA.id), isEmpty);
        expect(await ownerBRepo.fetchTenants(kostA.id, isActive: null), isEmpty);
        expect(await ownerBRepo.fetchInvoices(kostA.id), isEmpty);
        expect(
          () => ownerBStorage.getSignedUrl(ktpPath),
          throwsA(isA<PmsException>()),
        );
        expect(
          () => ownerBStorage.getSignedUrl(proofPath),
          throwsA(isA<PmsException>()),
        );
      } finally {
        // Bersihkan data uji di database agar proyek Supabase tetap bersih.
        if (kostAId != null) {
          try {
            await hp1Client.from('kost_profiles').delete().eq('id', kostAId);
          } catch (_) {}
        }
        if (kostBId != null) {
          try {
            await hp3Client.from('kost_profiles').delete().eq('id', kostBId);
          } catch (_) {}
        }
        await hp1Client.dispose();
        await hp2Client.dispose();
        await hp3Client.dispose();
      }
    },
  );
}
