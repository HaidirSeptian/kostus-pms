import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_helper.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Halaman Keluhan & Perbaikan Kamar sisi Pemilik Kost:
/// - Filter status (`Semua`, `Menunggu`, `Diproses`, `Selesai`).
/// - Pratinjau foto kerusakan (Signed URL) via [PrivateImagePreview].
/// - Form ubah status + tulis catatan pengerjaan untuk penghuni.
class OwnerMaintenanceScreen extends ConsumerStatefulWidget {
  const OwnerMaintenanceScreen({super.key});

  @override
  ConsumerState<OwnerMaintenanceScreen> createState() =>
      _OwnerMaintenanceScreenState();
}

class _OwnerMaintenanceScreenState
    extends ConsumerState<OwnerMaintenanceScreen> {
  Future<void> _refresh() async {
    ref.invalidate(ownerTicketsProvider);
    await ref.read(ownerTicketsProvider.future);
  }

  Future<void> _openTicketDetailSheet(MaintenanceTicket ticket) async {
    final updated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _OwnerTicketUpdateSheet(ticket: ticket),
    );
    if (updated == true && mounted) {
      ref.invalidate(ownerTicketsProvider);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Status keluhan berhasil diperbarui.'),
            backgroundColor: AppColors.success,
          ),
        );
    }
  }

  Future<void> _chatTenant(MaintenanceTicket ticket) async {
    final phone = ticket.tenantPhone;
    if (phone == null || phone.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nomor WhatsApp penghuni tidak tersedia.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }
    try {
      await WhatsAppHelper.open(
        phone,
        'Halo Kak ${ticket.tenantName ?? ''}, mengenai laporan kerusakan '
        '"${ticket.title}" di Kamar ${ticket.roomNumber ?? '-'}, ',
      );
    } on WhatsAppLaunchException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticketsAsync = ref.watch(ownerTicketsProvider);
    final allTickets = ticketsAsync.valueOrNull ?? const <MaintenanceTicket>[];

    final pendingList =
        allTickets.where((t) => t.status == TicketStatus.pending).toList();
    final inProgressList =
        allTickets.where((t) => t.status == TicketStatus.inProgress).toList();
    final resolvedList =
        allTickets.where((t) => t.status == TicketStatus.resolved).toList();

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Keluhan & Perbaikan'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Menunggu'),
                    if (pendingList.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.danger,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${pendingList.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Tab(text: 'Diproses (${inProgressList.length})'),
              Tab(text: 'Selesai (${resolvedList.length})'),
              Tab(text: 'Semua (${allTickets.length})'),
            ],
          ),
        ),
        body: ticketsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyStateView.error(
            message: error is PmsException
                ? error.message
                : PmsErrorMapper.map(error).message,
            onRetry: _refresh,
          ),
          data: (_) => TabBarView(
            children: [
              _OwnerTicketList(
                tickets: pendingList,
                emptyTitle: 'Tidak Ada Keluhan Menunggu',
                emptyMessage: 'Keluhan baru dari penghuni akan muncul di sini.',
                onRefresh: _refresh,
                onTapTicket: _openTicketDetailSheet,
                onChatTenant: _chatTenant,
              ),
              _OwnerTicketList(
                tickets: inProgressList,
                emptyTitle: 'Tidak Ada Keluhan Diproses',
                emptyMessage: 'Perbaikan yang sedang ditangani tampil di sini.',
                onRefresh: _refresh,
                onTapTicket: _openTicketDetailSheet,
                onChatTenant: _chatTenant,
              ),
              _OwnerTicketList(
                tickets: resolvedList,
                emptyTitle: 'Belum Ada Perbaikan Selesai',
                emptyMessage:
                    'Riwayat keluhan yang telah diselesaikan tampil di sini.',
                onRefresh: _refresh,
                onTapTicket: _openTicketDetailSheet,
                onChatTenant: _chatTenant,
              ),
              _OwnerTicketList(
                tickets: allTickets,
                emptyTitle: 'Belum Ada Keluhan Masuk',
                emptyMessage:
                    'Belum ada laporan kerusakan kamar dari penghuni kost.',
                onRefresh: _refresh,
                onTapTicket: _openTicketDetailSheet,
                onChatTenant: _chatTenant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OwnerTicketList extends StatelessWidget {
  const _OwnerTicketList({
    required this.tickets,
    required this.emptyTitle,
    required this.emptyMessage,
    required this.onRefresh,
    required this.onTapTicket,
    required this.onChatTenant,
  });

  final List<MaintenanceTicket> tickets;
  final String emptyTitle;
  final String emptyMessage;
  final Future<void> Function() onRefresh;
  final ValueChanged<MaintenanceTicket> onTapTicket;
  final ValueChanged<MaintenanceTicket> onChatTenant;

  @override
  Widget build(BuildContext context) {
    if (tickets.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.55,
              child: EmptyStateView(
                icon: Icons.build_circle_outlined,
                title: emptyTitle,
                message: emptyMessage,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppColors.primary,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        itemCount: tickets.length,
        separatorBuilder: (context, index) =>
            const SizedBox(height: AppSpacing.sm),
        itemBuilder: (context, index) {
          final ticket = tickets[index];
          return _OwnerTicketCard(
            ticket: ticket,
            onTap: () => onTapTicket(ticket),
            onChat: () => onChatTenant(ticket),
          );
        },
      ),
    );
  }
}

class _OwnerTicketCard extends StatelessWidget {
  const _OwnerTicketCard({
    required this.ticket,
    required this.onTap,
    required this.onChat,
  });

  final MaintenanceTicket ticket;
  final VoidCallback onTap;
  final VoidCallback onChat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.tint(AppColors.primary, 0.1),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    ),
                    child: Text(
                      ticket.roomNumber ?? '-',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ticket.title,
                          style: theme.textTheme.titleSmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${ticket.tenantName ?? 'Penghuni'} • '
                          '${DateHelper.relative(ticket.createdAt)}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Chat Penghuni via WA',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.chat_rounded,
                      size: 20,
                      color: AppColors.success,
                    ),
                    onPressed: onChat,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  StatusBadge.ticket(ticket.status, dense: true),
                  StatusBadge.priority(ticket.priority, dense: true),
                  if (ticket.hasPhoto)
                    const StatusBadge(
                      label: 'Ada Foto',
                      color: AppColors.info,
                      icon: Icons.image_outlined,
                      dense: true,
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                ticket.description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (ticket.ownerNote.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Catatan Anda: ${ticket.ownerNote}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _OwnerTicketUpdateSheet extends ConsumerStatefulWidget {
  const _OwnerTicketUpdateSheet({required this.ticket});

  final MaintenanceTicket ticket;

  @override
  ConsumerState<_OwnerTicketUpdateSheet> createState() =>
      _OwnerTicketUpdateSheetState();
}

class _OwnerTicketUpdateSheetState
    extends ConsumerState<_OwnerTicketUpdateSheet> {
  late TicketStatus _status;
  late final TextEditingController _noteController;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _status = widget.ticket.status;
    _noteController = TextEditingController(text: widget.ticket.ownerNote);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await ref.read(pmsRepositoryProvider).updateTicketStatus(
            ticketId: widget.ticket.id,
            status: _status,
            ownerNote: _noteController.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(true);
    } on PmsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.xl + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.ticket.title,
                        style: theme.textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Kamar ${widget.ticket.roomNumber ?? '-'} • '
                        '${widget.ticket.tenantName ?? 'Penghuni'} • '
                        '${DateHelper.formatDateTime(widget.ticket.createdAt)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                StatusBadge.priority(widget.ticket.priority, dense: true),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              widget.ticket.description,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
            ),
            if (widget.ticket.hasPhoto) ...[
              const SizedBox(height: AppSpacing.md),
              PrivateImagePreview(
                path: widget.ticket.photoPath,
                width: double.infinity,
                height: 200,
                heroTag: 'owner_ticket_${widget.ticket.id}',
              ),
            ],
            const Divider(height: AppSpacing.xl),
            Text('Ubah Status Pengerjaan', style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<TicketStatus>(
              segments: TicketStatus.values
                  .map((s) => ButtonSegment(value: s, label: Text(s.label)))
                  .toList(),
              selected: {_status},
              onSelectionChanged: _isSaving
                  ? null
                  : (set) => setState(() => _status = set.first),
            ),
            const SizedBox(height: AppSpacing.md),
            TextFormField(
              controller: _noteController,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Catatan Pengerjaan untuk Penghuni',
                hintText:
                    'Mis. Teknisi dijadwalkan datang besok pukul 10.00 WIB...',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton.icon(
              onPressed: _isSaving ? null : _save,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(_isSaving ? 'Menyimpan...' : 'Simpan Pembaruan'),
            ),
          ],
        ),
      ),
    );
  }
}
