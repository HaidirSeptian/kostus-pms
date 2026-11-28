import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/tenant_providers.dart';
import '../../shared/widgets/widgets.dart';
import '../room_management/room_facility_icons.dart';

/// Halaman "Kamar Saya" di Portal Penghuni:
/// Galeri foto kamar, nomor/lantai/tipe/luas, badge seluruh fasilitas kamar,
/// info sewa & tanggal masuk, serta daftar Tata Tertib Kost dari [KostProfile].
class TenantRoomScreen extends ConsumerStatefulWidget {
  const TenantRoomScreen({super.key});

  @override
  ConsumerState<TenantRoomScreen> createState() => _TenantRoomScreenState();
}

class _TenantRoomScreenState extends ConsumerState<TenantRoomScreen> {
  int _photoIndex = 0;

  void _openPhotoFullscreen(String url) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: const Text('Foto Kamar'),
          ),
          body: InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.contain,
                placeholder: (context, url) =>
                    const CircularProgressIndicator(color: Colors.white),
                errorWidget: (context, url, error) => const Icon(
                  Icons.broken_image_outlined,
                  color: Colors.white54,
                  size: 48,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tenancy = ref.watch(currentTenancyProvider);
    final kost = ref.watch(currentKostProfileProvider);
    final roomAsync = ref.watch(tenantMyRoomProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text('Kamar ${tenancy?.roomNumber ?? '-'}'),
      ),
      body: roomAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView.error(
          message: error is PmsException
              ? error.message
              : PmsErrorMapper.map(error).message,
          onRetry: () => ref.invalidate(tenantMyRoomProvider),
        ),
        data: (room) {
          final photos = room?.photoUrls ?? const <String>[];
          final rules = kost?.rules ?? const <String>[];

          return RefreshIndicator(
            onRefresh: () => ref
                .read(tenantDataControllerProvider)
                .refreshAll(syncOverdue: false),
            color: AppColors.primary,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              children: [
                // 1. Galeri Foto Kamar
                if (photos.isNotEmpty) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
                    child: SizedBox(
                      height: 220,
                      child: Stack(
                        children: [
                          PageView.builder(
                            itemCount: photos.length,
                            onPageChanged: (i) =>
                                setState(() => _photoIndex = i),
                            itemBuilder: (context, index) => GestureDetector(
                              onTap: () => _openPhotoFullscreen(photos[index]),
                              child: CachedNetworkImage(
                                imageUrl: photos[index],
                                fit: BoxFit.cover,
                                width: double.infinity,
                                placeholder: (context, url) => const Center(
                                  child: CircularProgressIndicator(),
                                ),
                                errorWidget: (context, url, error) => Container(
                                  color: AppColors.divider,
                                  child: const Icon(Icons.broken_image_outlined),
                                ),
                              ),
                            ),
                          ),
                          if (photos.length > 1)
                            Positioned(
                              bottom: 10,
                              right: 12,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '${_photoIndex + 1} / ${photos.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],

                // 2. Kartu Spesifikasi Kamar
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Kamar ${room?.roomNumber ?? tenancy?.roomNumber ?? '-'}',
                                    style: theme.textTheme.headlineSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    kost?.name ?? 'KostUs',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            const StatusBadge(
                              label: 'Kamar Anda',
                              color: AppColors.success,
                              icon: Icons.check_circle_rounded,
                            ),
                          ],
                        ),
                        const Divider(height: AppSpacing.xl),
                        if (room != null) ...[
                          Wrap(
                            spacing: AppSpacing.sm,
                            runSpacing: AppSpacing.sm,
                            children: [
                              _SpecPill(
                                icon: Icons.layers_outlined,
                                label: room.floor,
                              ),
                              _SpecPill(
                                icon: Icons.category_outlined,
                                label: room.typeName,
                              ),
                              _SpecPill(
                                icon: Icons.square_foot_rounded,
                                label:
                                    '${room.sizeSqm.toStringAsFixed(room.sizeSqm == room.sizeSqm.roundToDouble() ? 0 : 1)} m²',
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Text('Fasilitas Kamar',
                              style: theme.textTheme.titleSmall),
                          const SizedBox(height: AppSpacing.sm),
                          if (room.facilities.isEmpty)
                            Text(
                              'Belum ada daftar fasilitas yang tercatat.',
                              style: theme.textTheme.bodySmall,
                            )
                          else
                            Wrap(
                              spacing: AppSpacing.xs,
                              runSpacing: AppSpacing.xs,
                              children: room.facilities
                                  .map(
                                    (f) => Chip(
                                      avatar: Icon(
                                        RoomPresets.iconForFacility(f),
                                        size: 16,
                                        color: AppColors.primary,
                                      ),
                                      label: Text(f),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  )
                                  .toList(),
                            ),
                          if (room.notes.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.md),
                            Text('Catatan Kamar',
                                style: theme.textTheme.titleSmall),
                            const SizedBox(height: 4),
                            Text(room.notes, style: theme.textTheme.bodySmall),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),

                // 3. Info Sewa & Tanggal Masuk
                if (tenancy != null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Informasi Sewa Anda',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          _RentInfoRow(
                            label: 'Tanggal Masuk',
                            value: DateHelper.formatMedium(tenancy.checkInDate),
                          ),
                          _RentInfoRow(
                            label: 'Paket Sewa',
                            value:
                                '${tenancy.durationType.label} (${tenancy.occupantsCount} penghuni)',
                          ),
                          _RentInfoRow(
                            label: 'Tanggal Jatuh Tempo',
                            value: 'Setiap tanggal ${tenancy.billingDayOfMonth}',
                          ),
                          if (room != null)
                            _RentInfoRow(
                              label: 'Tarif Sewa',
                              value: CurrencyFormatter.format(
                                room.priceFor(
                                  tenancy.durationType,
                                  occupants: tenancy.occupantsCount,
                                ),
                              ),
                            ),
                          if (tenancy.depositAmount > 0)
                            _RentInfoRow(
                              label: 'Uang Deposit',
                              value: CurrencyFormatter.format(
                                tenancy.depositAmount,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),

                // 4. Tata Tertib Kost dari KostProfile
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.gavel_rounded,
                              size: 20,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                'Tata Tertib Kost',
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        if (rules.isEmpty)
                          Text(
                            'Pemilik kost belum menambahkan poin tata tertib.',
                            style: theme.textTheme.bodySmall,
                          )
                        else
                          Column(
                            children: [
                              for (var i = 0; i < rules.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 24,
                                        height: 24,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: AppColors.tint(
                                            AppColors.primary,
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          '${i + 1}',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Text(
                                          rules[i],
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(height: 1.4),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SpecPill extends StatelessWidget {
  const _SpecPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium,
          ),
        ],
      ),
    );
  }
}

class _RentInfoRow extends StatelessWidget {
  const _RentInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
          const SizedBox(width: AppSpacing.sm),
          Text(
            value,
            textAlign: TextAlign.right,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
