import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/storage_service.dart';
import '../data/supabase_pms_repository.dart';

/// Klien Supabase yang sudah diinisialisasi di `main()`.
final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

/// Layanan Supabase Storage (bucket publik & privat).
final storageServiceProvider = Provider<StorageService>(
  (ref) => StorageService(ref.watch(supabaseClientProvider)),
);

/// Repository data PMS (CRUD + 6 RPC atomik).
final pmsRepositoryProvider = Provider<SupabasePmsRepository>(
  (ref) => SupabasePmsRepository(ref.watch(supabaseClientProvider)),
);

/// Signed URL (berlaku 1 jam, di-cache di [StorageService]) untuk file pada
/// bucket privat `kost-private-docs`, berdasarkan path objeknya.
final signedUrlProvider = FutureProvider.autoDispose.family<String, String>(
  (ref, path) => ref.watch(storageServiceProvider).getSignedUrl(path),
);
