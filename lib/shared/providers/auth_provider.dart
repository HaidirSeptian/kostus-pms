import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/pms_exception.dart';
import '../models/models.dart';
import 'core_providers.dart';

/// Tujuan routing otomatis berdasarkan status autentikasi dan kelengkapan data.
enum AuthDestination {
  /// Belum ada sesi pengguna aktif -> [AuthScreen].
  unauthenticated,

  /// Login sebagai pemilik, belum membuat data di `kost_profiles` -> [OwnerOnboardingScreen].
  ownerNeedsOnboarding,

  /// Login sebagai pemilik dan sudah memiliki kost -> [OwnerMainShell].
  ownerReady,

  /// Login sebagai penghuni, belum terikat ke baris `tenants` aktif -> [TenantClaimCodeScreen].
  tenantNeedsClaimCode,

  /// Login sebagai penghuni aktif -> [TenantMainShell].
  tenantReady,
}

/// Konteks sesi aktif yang telah diselesaikan dari Supabase Auth + PostgreSQL.
class AuthContextState {
  const AuthContextState({
    required this.destination,
    this.user,
    this.profile,
    this.kostProfile,
    this.activeTenancy,
  });

  const AuthContextState.unauthenticated()
      : destination = AuthDestination.unauthenticated,
        user = null,
        profile = null,
        kostProfile = null,
        activeTenancy = null;

  final AuthDestination destination;
  final User? user;
  final UserProfile? profile;

  /// Profil kost milik pemilik atau kost tempat penghuni tinggal.
  final KostProfile? kostProfile;

  /// Data sewa aktif (khusus penghuni yang sudah mengklaim kode akses).
  final TenantModel? activeTenancy;

  bool get isAuthenticated => user != null;
  bool get isOwner => profile?.isOwner ?? false;
  bool get isTenant => profile?.isTenant ?? false;
}

/// Hasil pendaftaran akun baru.
class SignUpResult {
  const SignUpResult({
    required this.requiresEmailConfirmation,
    required this.email,
  });

  /// `true` apabila Supabase mewajibkan konfirmasi email sebelum sesi dibuat.
  final bool requiresEmailConfirmation;
  final String email;
}

/// Stream perubahan status autentikasi langsung dari `Supabase.instance.client`.
final authStateChangesProvider = StreamProvider<AuthState>(
  (ref) => ref.watch(supabaseClientProvider).auth.onAuthStateChange,
);

/// ID pengguna aktif (`auth.uid()`).
///
/// Memisahkan `userId` mencegah pemuatan ulang `authContextProvider` (dan kedipan
/// SplashScreen) saat Supabase melakukan `tokenRefreshed` di latar belakang.
final authUserIdProvider = Provider<String?>((ref) {
  final authAsync = ref.watch(authStateChangesProvider);
  final client = ref.watch(supabaseClientProvider);
  return authAsync.maybeWhen(
    data: (state) => state.session?.user.id,
    orElse: () => client.auth.currentSession?.user.id,
  );
});

/// Resolver otomatis konteks autentikasi:
/// - Memantau `onAuthStateChange` melalui [authUserIdProvider].
/// - Memuat `user_profiles`, lalu memeriksa `kost_profiles` (owner) atau
///   baris `tenants` aktif (tenant).
final authContextProvider = FutureProvider<AuthContextState>((ref) async {
  final userId = ref.watch(authUserIdProvider);
  final client = ref.watch(supabaseClientProvider);
  final user = client.auth.currentSession?.user;

  if (userId == null || user == null) {
    return const AuthContextState.unauthenticated();
  }

  final repo = ref.watch(pmsRepositoryProvider);

  // Tunggu singkat bila trigger `handle_new_auth_user` baru saja berjalan saat
  // registrasi agar tidak gagal karena race condition beberapa milidetik.
  UserProfile? profile;
  for (var attempt = 0; attempt < 3; attempt++) {
    profile = await repo.fetchCurrentUserProfile();
    if (profile != null) break;
    await Future<void>.delayed(const Duration(milliseconds: 350));
  }

  if (profile == null) {
    throw const PmsException(
      'Profil akun belum ditemukan di server. Pastikan migrasi SQL KostUs '
      'sudah dijalankan lalu coba masuk kembali.',
      code: 'profile_missing',
    );
  }

  if (profile.isOwner) {
    final kost = await repo.fetchOwnedKost();
    if (kost == null) {
      return AuthContextState(
        destination: AuthDestination.ownerNeedsOnboarding,
        user: user,
        profile: profile,
      );
    }
    return AuthContextState(
      destination: AuthDestination.ownerReady,
      user: user,
      profile: profile,
      kostProfile: kost,
    );
  }

  // Peran penghuni (tenant)
  final tenancy = await repo.fetchMyActiveTenancy();
  if (tenancy == null) {
    return AuthContextState(
      destination: AuthDestination.tenantNeedsClaimCode,
      user: user,
      profile: profile,
    );
  }

  final kost = await repo.fetchKostById(tenancy.kostId);
  return AuthContextState(
    destination: AuthDestination.tenantReady,
    user: user,
    profile: profile,
    kostProfile: kost,
    activeTenancy: tenancy,
  );
});

/// Shortcut untuk membaca profil pengguna aktif.
final currentUserProfileProvider = Provider<UserProfile?>(
  (ref) => ref.watch(authContextProvider).valueOrNull?.profile,
);

/// Shortcut untuk membaca profil kost aktif (pemilik maupun penghuni).
final currentKostProfileProvider = Provider<KostProfile?>(
  (ref) => ref.watch(authContextProvider).valueOrNull?.kostProfile,
);

/// Shortcut untuk membaca data sewa aktif milik penghuni.
final currentTenancyProvider = Provider<TenantModel?>(
  (ref) => ref.watch(authContextProvider).valueOrNull?.activeTenancy,
);

/// Layanan aksi autentikasi nyata ke Supabase Auth dengan pemetaan error
/// berbahasa Indonesia.
class AuthController {
  AuthController(this._ref);

  final Ref _ref;

  SupabaseClient get _client => _ref.read(supabaseClientProvider);

  static const Duration _authTimeout = Duration(seconds: 20);

  /// Masuk menggunakan email dan kata sandi.
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _client.auth
          .signInWithPassword(
            email: email.trim(),
            password: password,
          )
          .timeout(_authTimeout);
      _ref.invalidate(authContextProvider);
    } catch (error) {
      throw PmsErrorMapper.map(error);
    }
  }

  /// Daftar akun baru sebagai Pemilik Kost atau Penghuni Kost.
  ///
  /// Mengirim metadata `role`, `full_name`, dan `phone` agar trigger database
  /// `handle_new_auth_user()` otomatis mengisi tabel `public.user_profiles`.
  Future<SignUpResult> signUp({
    required String email,
    required String password,
    required UserRole role,
    required String fullName,
    required String phone,
  }) async {
    try {
      final cleanEmail = email.trim();
      final response = await _client.auth
          .signUp(
            email: cleanEmail,
            password: password,
            data: {
              'role': role.value,
              'full_name': fullName.trim(),
              'phone': phone.trim(),
            },
          )
          .timeout(_authTimeout);

      // Pada Supabase, jika email sudah terdaftar dan proteksi enumerasi aktif,
      // daftar identities bisa kosong.
      final identities = response.user?.identities;
      if (identities != null && identities.isEmpty) {
        throw const PmsException(
          'Email sudah terdaftar. Silakan masuk atau gunakan email lain.',
          code: 'user_already_exists',
        );
      }

      if (response.session != null) {
        _ref.invalidate(authContextProvider);
      }

      return SignUpResult(
        requiresEmailConfirmation: response.session == null,
        email: cleanEmail,
      );
    } catch (error) {
      throw PmsErrorMapper.map(error);
    }
  }

  /// Kirim tautan atur ulang kata sandi ke email pengguna.
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _client.auth
          .resetPasswordForEmail(email.trim())
          .timeout(_authTimeout);
    } catch (error) {
      throw PmsErrorMapper.map(error);
    }
  }

  /// Perbarui kata sandi akun yang sedang masuk (digunakan di Pengaturan).
  Future<void> updatePassword(String newPassword) async {
    try {
      await _client.auth
          .updateUser(UserAttributes(password: newPassword))
          .timeout(_authTimeout);
    } catch (error) {
      throw PmsErrorMapper.map(error);
    }
  }

  /// Muat ulang konteks akun (dipanggil setelah onboarding kost atau klaim kode).
  Future<void> refreshSessionContext() async {
    _ref.invalidate(authContextProvider);
    await _ref.read(authContextProvider.future);
  }

  /// Keluar dari akun dan bersihkan seluruh channel Realtime & cache Signed URL.
  /// Tetap menghapus sesi lokal meskipun server sedang tidak dapat dijangkau.
  Future<void> signOut() async {
    _ref.read(storageServiceProvider).clearCache();
    try {
      await _client.removeAllChannels().timeout(const Duration(seconds: 3));
    } catch (_) {}
    try {
      await _client.auth
          .signOut(scope: SignOutScope.local)
          .timeout(const Duration(seconds: 5));
    } catch (error) {
      throw PmsErrorMapper.map(error);
    } finally {
      _ref.invalidate(authContextProvider);
    }
  }
}

final authControllerProvider = Provider<AuthController>(
  (ref) => AuthController(ref),
);
