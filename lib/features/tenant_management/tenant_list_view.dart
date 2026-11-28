import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';
import 'tenant_check_in_screen.dart';
import 'tenant_detail_screen.dart';

/// Tampilan Manajemen Penghuni: tab Penghuni Aktif & Riwayat Check-Out,
/// pencarian nama/kamar, dan aksi Check-In penghuni baru.
class TenantListView extends ConsumerStatefulWidget {
  const TenantListView({super.key});

  @override
  ConsumerState<TenantListView> createState() => _TenantListViewState();
}

class _TenantListViewState extends ConsumerState<TenantListView> {
  final _searchController = TextEditingController();
  bool _showHistory = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCheckIn() async {
    final checkedIn = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const TenantCheckInScreen()),
    );
    if (checkedIn == true && mounted) {
      ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();
    }
  }

  Future<void> _refresh() async {
    ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();
    await Future.wait([
      ref.read(ownerActiveTenantsProvider.future),
      ref.read(ownerHistoryTenantsProvider.future),
    ]);
  }

  List<TenantModel> _filterTenants(List<TenantModel> list) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((t) {
      return t.fullName.toLowerCase().contains(q) ||
          t.roomNumber.toLowerCase().contains(q) ||
          t.phone.toLowerCase().contains(q) ||
          t.inviteCode.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final activeAsync = ref.watch(ownerActiveTenantsProvider);
    final historyAsync = ref.watch(ownerHistoryTenantsProvider);

    final activeCount = activeAsync.valueOrNull?.length ?? 0;
    final historyCount = historyAsync.valueOrNull?.length ?? 0;
    final targetAsync = _showHistory ? historyAsync : activeAsync;

    return Scaffold(
      body: Column(
        children: [
          // Search Bar & Segmented Filter Aktif / Riwayat
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Cari nama penghuni atau nomor kamar...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                          ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: Center(child: Text('Aktif ($activeCount)')),
                        selected: !_showHistory,
                        onSelected: (_) => setState(() => _showHistory = false),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: ChoiceChip(
                        label:
                            Center(child: Text('Riwayat Keluar ($historyCount)')),
                        selected: _showHistory,
                        onSelected: (_) => setState(() => _showHistory = true),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          Expanded(
            child: targetAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyStateView.error(
                message: error is PmsException
                    ? error.message
                    : PmsErrorMapper.map(error).message,
                onRetry: _refresh,
              ),
              data: (tenants) {
                final filtered = _filterTenants(tenants);

                if (tenants.isEmpty) {
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.52,
                          child: EmptyStateView(
                            icon: _showHistory
                                ? Icons.history_rounded
                                : Icons.people_outline_rounded,
                            title: _showHistory
                                ? 'Belum Ada Riwayat Check-Out'
                                : 'Belum Ada Penghuni Aktif',
                            message: _showHistory
                                ? 'Penghuni yang sudah check-out akan tercatat di sini.'
                                : 'Daftarkan penghuni pertama ke kamar yang tersedia '
                                    'untuk mendapatkan Kode Akses aplikasi.',
                            actionLabel:
                                _showHistory ? null : '+ Check-In Penghuni',
                            actionIcon: Icons.person_add_alt_1_rounded,
                            onAction: _showHistory ? null : _openCheckIn,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                if (filtered.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.search_off_rounded,
                    title: 'Penghuni Tidak Ditemukan',
                    message: 'Tidak ada data yang cocok dengan "$_query".',
                  );
                }

                return RefreshIndicator(
                  onRefresh: _refresh,
                  color: AppColors.primary,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      96,
                    ),
                    itemCount: filtered.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      final tenant = filtered[index];
                      return FadeSlideIn(
                        index: index,
                        child: _TenantListCard(
                          tenant: tenant,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  TenantDetailScreen(tenantId: tenant.id),
                            ),
                          ),
                          onCopyCode: () async {
                            await Clipboard.setData(
                              ClipboardData(text: tenant.inviteCode),
                            );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Kode ${tenant.inviteCode} disalin.',
                                  ),
                                  backgroundColor: AppColors.primary,
                                ),
                              );
                            }
                          },
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_check_in_tenant',
        onPressed: _openCheckIn,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Check-In Penghuni'),
      ),
    );
  }
}

class _TenantListCard extends StatelessWidget {
  const _TenantListCard({
    required this.tenant,
    required this.onTap,
    required this.onCopyCode,
  });

  final TenantModel tenant;
  final VoidCallback onTap;
  final VoidCallback onCopyCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: tenant.isActive
                          ? const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [AppColors.primary, AppColors.primaryLight],
                            )
                          : null,
                      color: tenant.isActive ? null : AppColors.divider,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          tenant.roomNumber,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: tenant.isActive
                                ? Colors.white
                                : AppColors.textSecondary,
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tenant.fullName,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tenant.isActive
                              ? 'Kamar ${tenant.roomNumber} • Masuk ${DateHelper.formatShort(tenant.checkInDate)}'
                              : 'Kamar ${tenant.roomNumber} • Keluar ${DateHelper.formatShort(tenant.checkOutDate)}',
                          style: theme.textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: [
                            StatusBadge(
                              label: tenant.hasClaimedAccount
                                  ? 'Terhubung'
                                  : 'Belum Klaim',
                              color: tenant.hasClaimedAccount
                                  ? AppColors.success
                                  : AppColors.warning,
                              dense: true,
                            ),
                            if (tenant.isActive)
                              PressableScale(
                                pressedScale: 0.93,
                                onTap: onCopyCode,
                                child: StatusBadge(
                                  label: tenant.inviteCode,
                                  color: AppColors.primary,
                                  icon: Icons.copy_rounded,
                                  dense: true,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
