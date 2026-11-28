import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';
import '../tenant_management/tenant_check_in_screen.dart';
import '../tenant_management/tenant_detail_screen.dart';
import 'room_facility_icons.dart';
import 'room_form_screen.dart';

/// Tampilan Manajemen Kamar & Fasilitas dengan filter Lantai dinamis,
/// filter Status, dan Grid Kartu Kamar visual.
class RoomListView extends ConsumerStatefulWidget {
  const RoomListView({super.key});

  @override
  ConsumerState<RoomListView> createState() => _RoomListViewState();
}

class _RoomListViewState extends ConsumerState<RoomListView> {
  String? _selectedFloor; // null = Semua Lantai
  RoomStatus? _selectedStatus; // null = Semua Status

  Future<void> _openRoomForm({RoomModel? room}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => RoomFormScreen(room: room)),
    );
    if (saved == true && mounted) {
      ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();
    }
  }

  Future<void> _openCheckIn(String roomId) async {
    final checkedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => TenantCheckInScreen(preselectedRoomId: roomId),
      ),
    );
    if (checkedIn == true && mounted) {
      ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();
    }
  }

  void _openRoomDetailSheet(RoomModel room, TenantModel? activeTenant) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => _RoomDetailSheet(
        room: room,
        activeTenant: activeTenant,
        onEdit: () {
          Navigator.of(sheetCtx).pop();
          _openRoomForm(room: room);
        },
        onCheckIn: () {
          Navigator.of(sheetCtx).pop();
          _openCheckIn(room.id);
        },
        onViewTenant: activeTenant == null
            ? null
            : () {
                Navigator.of(sheetCtx).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => TenantDetailScreen(tenantId: activeTenant.id),
                  ),
                );
              },
      ),
    );
  }

  Future<void> _refresh() =>
      ref.read(ownerDataControllerProvider).refreshAll(syncOverdue: false);

  @override
  Widget build(BuildContext context) {
    final roomsAsync = ref.watch(ownerRoomsProvider);
    final floors = ref.watch(ownerFloorsProvider);
    final activeTenantMap = ref.watch(activeTenantByRoomProvider);

    // Reset filter lantai jika lantai terpilih sudah tidak ada.
    if (_selectedFloor != null && !floors.contains(_selectedFloor)) {
      _selectedFloor = null;
    }

    return Scaffold(
      body: roomsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView.error(
          message: error is PmsException
              ? error.message
              : PmsErrorMapper.map(error).message,
          onRetry: _refresh,
        ),
        data: (rooms) {
          if (rooms.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.65,
                    child: EmptyStateView(
                      icon: Icons.meeting_room_outlined,
                      title: 'Belum Ada Kamar',
                      message:
                          'Tambahkan kamar pertama Anda lengkap dengan tarif '
                          'dan fasilitas untuk mulai menerima penghuni.',
                      actionLabel: '+ Tambah Kamar Pertama',
                      actionIcon: Icons.add_home_work_rounded,
                      onAction: () => _openRoomForm(),
                    ),
                  ),
                ],
              ),
            );
          }

          final filtered = rooms.where((room) {
            if (_selectedFloor != null && room.floor != _selectedFloor) {
              return false;
            }
            if (_selectedStatus != null && room.status != _selectedStatus) {
              return false;
            }
            return true;
          }).toList();

          final availableCount =
              rooms.where((r) => r.status == RoomStatus.available).length;
          final occupiedCount =
              rooms.where((r) => r.status == RoomStatus.occupied).length;
          final maintenanceCount =
              rooms.where((r) => r.status == RoomStatus.maintenance).length;

          return RefreshIndicator(
            onRefresh: _refresh,
            color: AppColors.primary,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                // Bar Filter Lantai & Status
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Filter Lantai Dinamis
                        if (floors.length > 1) ...[
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                ChoiceChip(
                                  label: const Text('Semua Lantai'),
                                  selected: _selectedFloor == null,
                                  onSelected: (_) =>
                                      setState(() => _selectedFloor = null),
                                ),
                                for (final floor in floors) ...[
                                  const SizedBox(width: AppSpacing.xs),
                                  ChoiceChip(
                                    label: Text(floor),
                                    selected: _selectedFloor == floor,
                                    onSelected: (_) =>
                                        setState(() => _selectedFloor = floor),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                        ],

                        // Filter Status
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ChoiceChip(
                                label: Text('Semua (${rooms.length})'),
                                selected: _selectedStatus == null,
                                onSelected: (_) =>
                                    setState(() => _selectedStatus = null),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              ChoiceChip(
                                label: Text('Tersedia ($availableCount)'),
                                selected:
                                    _selectedStatus == RoomStatus.available,
                                onSelected: (_) => setState(
                                  () => _selectedStatus = RoomStatus.available,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              ChoiceChip(
                                label: Text('Terisi ($occupiedCount)'),
                                selected:
                                    _selectedStatus == RoomStatus.occupied,
                                onSelected: (_) => setState(
                                  () => _selectedStatus = RoomStatus.occupied,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.xs),
                              ChoiceChip(
                                label: Text('Perbaikan ($maintenanceCount)'),
                                selected:
                                    _selectedStatus == RoomStatus.maintenance,
                                onSelected: (_) => setState(
                                  () =>
                                      _selectedStatus = RoomStatus.maintenance,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyStateView(
                      icon: Icons.filter_alt_off_outlined,
                      title: 'Tidak Ada Kamar Sesuai Filter',
                      message:
                          'Coba ubah pilihan lantai atau status untuk melihat '
                          'kamar lainnya.',
                      actionLabel: 'Reset Filter',
                      actionIcon: Icons.refresh_rounded,
                      onAction: () => setState(() {
                        _selectedFloor = null;
                        _selectedStatus = null;
                      }),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      96,
                    ),
                    sliver: SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final width = constraints.crossAxisExtent;
                        final crossAxisCount = width >= 960
                            ? 4
                            : width >= 620
                                ? 3
                                : 2;
                        return SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            crossAxisSpacing: AppSpacing.md,
                            mainAxisSpacing: AppSpacing.md,
                            mainAxisExtent: 232,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final room = filtered[index];
                              final tenant = activeTenantMap[room.id];
                              return FadeSlideIn(
                                index: index,
                                child: _RoomGridCard(
                                  room: room,
                                  activeTenant: tenant,
                                  onTap: () =>
                                      _openRoomDetailSheet(room, tenant),
                                ),
                              );
                            },
                            childCount: filtered.length,
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_room',
        onPressed: () => _openRoomForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Tambah Kamar'),
      ),
    );
  }
}

class _RoomGridCard extends StatelessWidget {
  const _RoomGridCard({
    required this.room,
    required this.activeTenant,
    required this.onTap,
  });

  final RoomModel room;
  final TenantModel? activeTenant;
  final VoidCallback onTap;

  Color get _statusColor => switch (room.status) {
        RoomStatus.available => AppColors.success,
        RoomStatus.occupied => AppColors.primary,
        RoomStatus.maintenance => AppColors.danger,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final coverUrl = room.coverPhotoUrl;

    return PressableScale(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
          border: Border.all(color: const Color(0xFFECE6DC)),
          boxShadow: AppShadows.card,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Banner Foto / Indikator Warna Status
                SizedBox(
                  height: 78,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (coverUrl != null)
                        CachedNetworkImage(
                          imageUrl: coverUrl,
                          fit: BoxFit.cover,
                          placeholder: (context, url) => ColoredBox(
                            color: AppColors.tint(_statusColor, 0.12),
                          ),
                          errorWidget: (context, url, error) =>
                              _RoomBannerFallback(
                            color: _statusColor,
                            roomNumber: room.roomNumber,
                          ),
                        )
                      else
                        _RoomBannerFallback(
                          color: _statusColor,
                          roomNumber: room.roomNumber,
                        ),
                      // Strip warna status di tepi atas
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: Container(height: 4, color: _statusColor),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.95),
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusXl),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x14000000),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: StatusBadge.room(room.status, dense: true),
                        ),
                      ),
                    ],
                  ),
                ),

                // Detail Kamar
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kamar ${room.roomNumber}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${room.typeName} • ${room.floor}',
                          style:
                              theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${CurrencyFormatter.format(room.priceMonthly)}/bln',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const Spacer(),

                        // Nama penghuni aktif atau ringkasan fasilitas
                        if (room.isOccupied && activeTenant != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.tint(AppColors.primary, 0.09),
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.person_rounded,
                                  size: 13,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    activeTenant!.fullName,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          _FacilityIconRow(facilities: room.facilities),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoomBannerFallback extends StatelessWidget {
  const _RoomBannerFallback({required this.color, required this.roomNumber});

  final Color color;
  final String roomNumber;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.tint(color, 0.16),
            AppColors.tint(color, 0.05),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -6,
            bottom: -10,
            child: Text(
              roomNumber,
              style: TextStyle(
                fontSize: 42,
                fontWeight: FontWeight.w900,
                color: color.withValues(alpha: 0.10),
                letterSpacing: -1.5,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(
              left: AppSpacing.md,
              top: AppSpacing.sm,
            ),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.bed_rounded,
                  size: 22,
                  color: color.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FacilityIconRow extends StatelessWidget {
  const _FacilityIconRow({required this.facilities});

  final List<String> facilities;

  @override
  Widget build(BuildContext context) {
    if (facilities.isEmpty) {
      return Text(
        'Belum ada fasilitas',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontSize: 11,
              color: AppColors.textMuted,
            ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    final visible = facilities.take(4).toList();
    final extra = facilities.length - visible.length;

    return Row(
      children: [
        for (final item in visible) ...[
          Tooltip(
            message: item,
            child: Container(
              padding: const EdgeInsets.all(4),
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.border),
              ),
              child: Icon(
                RoomPresets.iconForFacility(item),
                size: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
        if (extra > 0)
          Text(
            '+$extra',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
          ),
      ],
    );
  }
}

class _RoomDetailSheet extends StatelessWidget {
  const _RoomDetailSheet({
    required this.room,
    required this.activeTenant,
    required this.onEdit,
    required this.onCheckIn,
    this.onViewTenant,
  });

  final RoomModel room;
  final TenantModel? activeTenant;
  final VoidCallback onEdit;
  final VoidCallback onCheckIn;
  final VoidCallback? onViewTenant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kamar ${room.roomNumber}',
                        style: theme.textTheme.headlineSmall,
                      ),
                      Text(
                        '${room.typeName} • ${room.floor} • ${room.sizeSqm.toStringAsFixed(room.sizeSqm == room.sizeSqm.roundToDouble() ? 0 : 1)} m²',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                StatusBadge.room(room.status),
              ],
            ),
            if (room.photoUrls.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: room.photoUrls.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(width: AppSpacing.sm),
                  itemBuilder: (context, index) => ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    child: CachedNetworkImage(
                      imageUrl: room.photoUrls[index],
                      width: 210,
                      height: 150,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.lg),

            // Tarif
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                _PriceChip(label: 'Bulanan', amount: room.priceMonthly),
                if (room.price6Months > 0)
                  _PriceChip(label: '6 Bulan', amount: room.price6Months),
                if (room.priceYearly > 0)
                  _PriceChip(label: 'Tahunan', amount: room.priceYearly),
                if (room.allowTwoPeople)
                  _PriceChip(
                    label: 'Tambahan Org ke-2',
                    amount: room.extraPersonFee,
                  ),
              ],
            ),

            if (room.facilities.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Text('Fasilitas', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xs),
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
            ],

            if (room.notes.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text('Catatan', style: theme.textTheme.labelLarge),
              const SizedBox(height: 2),
              Text(room.notes, style: theme.textTheme.bodySmall),
            ],

            if (activeTenant != null) ...[
              const SizedBox(height: AppSpacing.lg),
              Card(
                color: AppColors.background,
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    child: const Icon(Icons.person_rounded, size: 20),
                  ),
                  title: Text(activeTenant!.fullName),
                  subtitle: Text(
                    'Kode Akses: ${activeTenant!.inviteCode}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: onViewTenant,
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit Kamar'),
                  ),
                ),
                if (room.isAvailable) ...[
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onCheckIn,
                      icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                      label: const Text('Check-In'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PriceChip extends StatelessWidget {
  const _PriceChip({required this.label, required this.amount});

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: theme.textTheme.labelSmall),
          Text(
            CurrencyFormatter.format(amount),
            style: theme.textTheme.titleSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
