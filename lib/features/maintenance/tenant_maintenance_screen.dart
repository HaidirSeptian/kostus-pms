import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/data/storage_service.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/tenant_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Halaman Keluhan & Perbaikan Kamar sisi Penghuni Kost:
/// - Daftar tiket kerusakan yang pernah dikirim beserta status & catatan balasan pemilik.
/// - Tombol "+ Lapor Kerusakan" untuk mengirim laporan baru + foto kerusakan privat.
class TenantMaintenanceScreen extends ConsumerStatefulWidget {
  const TenantMaintenanceScreen({super.key});

  @override
  ConsumerState<TenantMaintenanceScreen> createState() =>
      _TenantMaintenanceScreenState();
}

class _TenantMaintenanceScreenState
    extends ConsumerState<TenantMaintenanceScreen> {
  Future<void> _refresh() async {
    ref.invalidate(tenantMyTicketsProvider);
    await ref.read(tenantMyTicketsProvider.future);
  }

  Future<void> _openReportSheet() async {
    final tenancy = ref.read(currentTenancyProvider);
    final authUserId = ref.read(authContextProvider).valueOrNull?.user?.id ??
        ref.read(pmsRepositoryProvider).currentUserId;
    if (tenancy == null || authUserId == null) return;

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CreateTicketSheet(
        tenancy: tenancy,
        authUserId: authUserId,
      ),
    );
    if (created == true && mounted) {
      ref.invalidate(tenantMyTicketsProvider);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Laporan kerusakan terkirim ke pemilik kost!'),
            backgroundColor: AppColors.success,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticketsAsync = ref.watch(tenantMyTicketsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Keluhan & Perbaikan')),
      body: ticketsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView.error(
          message: error is PmsException
              ? error.message
              : PmsErrorMapper.map(error).message,
          onRetry: _refresh,
        ),
        data: (tickets) {
          if (tickets.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.62,
                    child: EmptyStateView(
                      icon: Icons.build_circle_outlined,
                      title: 'Belum Ada Laporan Kerusakan',
                      message:
                          'Jika ada fasilitas kamar yang rusak (AC, lampu, kran, '
                          'kunci, dll.), kirim laporan langsung ke pemilik kost.',
                      actionLabel: '+ Lapor Kerusakan',
                      actionIcon: Icons.add_circle_outline_rounded,
                      onAction: _openReportSheet,
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            color: AppColors.primary,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                96,
              ),
              itemCount: tickets.length,
              separatorBuilder: (context, index) =>
                  const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) =>
                  _TenantTicketCard(ticket: tickets[index]),
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_report_ticket',
        onPressed: _openReportSheet,
        icon: const Icon(Icons.add_rounded),
        label: const Text('+ Lapor Kerusakan'),
      ),
    );
  }
}

class _TenantTicketCard extends StatelessWidget {
  const _TenantTicketCard({required this.ticket});

  final MaintenanceTicket ticket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ticket.title, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        'Dilaporkan ${DateHelper.formatDateTime(ticket.createdAt)}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                StatusBadge.ticket(ticket.status, dense: true),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            StatusBadge.priority(ticket.priority, dense: true),
            const SizedBox(height: AppSpacing.sm),
            Text(
              ticket.description,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
                height: 1.4,
              ),
            ),
            if (ticket.hasPhoto) ...[
              const SizedBox(height: AppSpacing.md),
              PrivateImagePreview(
                path: ticket.photoPath,
                width: double.infinity,
                height: 160,
                heroTag: 'tenant_ticket_${ticket.id}',
              ),
            ],
            if (ticket.ownerNote.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.tint(AppColors.primary, 0.08),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  border: Border.all(
                    color: AppColors.tint(AppColors.primary, 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.reply_rounded,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Catatan Balasan Pemilik',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      ticket.ownerNote,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CreateTicketSheet extends ConsumerStatefulWidget {
  const _CreateTicketSheet({
    required this.tenancy,
    required this.authUserId,
  });

  final TenantModel tenancy;
  final String authUserId;

  @override
  ConsumerState<_CreateTicketSheet> createState() => _CreateTicketSheetState();
}

class _CreateTicketSheetState extends ConsumerState<_CreateTicketSheet> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();
  final _titleController = TextEditingController();
  final _descController = TextEditingController();

  TicketPriority _priority = TicketPriority.medium;
  Uint8List? _photoBytes;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > StorageService.maxFileSizeBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Ukuran foto maksimal 5 MB.'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
        return;
      }
      if (mounted) setState(() => _photoBytes = bytes);
    } catch (_) {}
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);
    try {
      String? photoPath;
      if (_photoBytes != null) {
        photoPath =
            await ref.read(storageServiceProvider).uploadPrivateDocument(
                  kostId: widget.tenancy.kostId,
                  folder: StorageFolders.tickets,
                  bytes: _photoBytes!,
                  userId: widget.authUserId,
                );
      }

      final now = DateTime.now();
      final ticket = MaintenanceTicket(
        id: '',
        kostId: widget.tenancy.kostId,
        tenantId: widget.tenancy.id,
        roomId: widget.tenancy.roomId,
        title: _titleController.text.trim(),
        description: _descController.text.trim(),
        photoPath: photoPath,
        priority: _priority,
        status: TicketStatus.pending,
        createdAt: now,
        updatedAt: now,
      );

      await ref.read(pmsRepositoryProvider).createTicket(ticket);
      if (mounted) Navigator.of(context).pop(true);
    } on PmsException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.xl,
        AppSpacing.xl + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Lapor Kerusakan Kamar',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Kamar ${widget.tenancy.roomNumber} • Laporan akan langsung '
                'diterima pemilik kost.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              TextFormField(
                controller: _titleController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Judul Kerusakan *',
                  hintText: 'Contoh: AC tidak dingin / Keran kamar mandi bocor',
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Judul kerusakan wajib diisi.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _descController,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Deskripsi Kendala *',
                  hintText: 'Jelaskan kondisi kerusakan secara singkat...',
                  alignLabelWithHint: true,
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Deskripsi kerusakan wajib diisi.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Tingkat Prioritas',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              SegmentedButton<TicketPriority>(
                segments: TicketPriority.values
                    .map(
                      (p) => ButtonSegment(value: p, label: Text(p.label)),
                    )
                    .toList(),
                selected: {_priority},
                onSelectionChanged: _isSubmitting
                    ? null
                    : (set) => setState(() => _priority = set.first),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_photoBytes != null)
                Column(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      child: Image.memory(
                        _photoBytes!,
                        height: 150,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.danger,
                      ),
                      onPressed: () => setState(() => _photoBytes = null),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Hapus Foto'),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : () => _pickPhoto(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 18),
                      label: const Text('Foto Kerusakan'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 42),
                      ),
                      onPressed: _isSubmitting
                          ? null
                          : () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 18),
                      label: const Text('Pilih dari Galeri'),
                    ),
                  ],
                ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(_isSubmitting ? 'Mengirim...' : 'Kirim Laporan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
