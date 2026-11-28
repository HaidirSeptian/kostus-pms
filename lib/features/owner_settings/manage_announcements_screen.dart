import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/date_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Halaman Kelola Pengumuman Kost (`announcements`):
/// Buat pengumuman baru, edit, toggle Pin, dan hapus pengumuman.
class ManageAnnouncementsScreen extends ConsumerStatefulWidget {
  const ManageAnnouncementsScreen({super.key, required this.kostId});

  final String kostId;

  @override
  ConsumerState<ManageAnnouncementsScreen> createState() =>
      _ManageAnnouncementsScreenState();
}

class _ManageAnnouncementsScreenState
    extends ConsumerState<ManageAnnouncementsScreen> {
  bool _isBusy = false;

  Future<void> _refresh() async {
    ref.invalidate(ownerAnnouncementsProvider);
    await ref.read(ownerAnnouncementsProvider.future);
  }

  Future<void> _openAnnouncementForm({AnnouncementModel? existing}) async {
    final formKey = GlobalKey<FormState>();
    final titleController = TextEditingController(text: existing?.title ?? '');
    final bodyController = TextEditingController(text: existing?.body ?? '');
    var isPinned = existing?.isPinned ?? false;
    var isSaving = false;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.sm,
              AppSpacing.xl,
              AppSpacing.xl + bottomInset,
            ),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      existing == null
                          ? 'Buat Pengumuman Baru'
                          : 'Edit Pengumuman',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: titleController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Judul Pengumuman *',
                        hintText: 'Contoh: Pembersihan Tandon Air / Info WiFi',
                      ),
                      validator: (v) => (v?.trim().isEmpty ?? true)
                          ? 'Judul pengumuman wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextFormField(
                      controller: bodyController,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Isi Pengumuman *',
                        hintText: 'Tulis informasi untuk seluruh penghuni...',
                        alignLabelWithHint: true,
                      ),
                      validator: (v) => (v?.trim().isEmpty ?? true)
                          ? 'Isi pengumuman wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: isPinned,
                      onChanged: isSaving
                          ? null
                          : (v) => setSheetState(() => isPinned = v),
                      title: const Text('Sematkan di Paling Atas (Pin)'),
                      subtitle: const Text(
                        'Pengumuman penting tampil paling atas di beranda penghuni',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.icon(
                      onPressed: isSaving
                          ? null
                          : () async {
                              if (!(formKey.currentState?.validate() ??
                                  false)) {
                                return;
                              }
                              setSheetState(() => isSaving = true);
                              try {
                                final repo = ref.read(pmsRepositoryProvider);
                                if (existing == null) {
                                  await repo.createAnnouncement(
                                    AnnouncementModel(
                                      id: '',
                                      kostId: widget.kostId,
                                      title: titleController.text.trim(),
                                      body: bodyController.text.trim(),
                                      isPinned: isPinned,
                                      createdAt: DateTime.now(),
                                    ),
                                  );
                                } else {
                                  await repo.updateAnnouncement(
                                    existing.copyWith(
                                      title: titleController.text.trim(),
                                      body: bodyController.text.trim(),
                                      isPinned: isPinned,
                                    ),
                                  );
                                }
                                if (ctx.mounted) Navigator.of(ctx).pop(true);
                              } on PmsException catch (e) {
                                if (ctx.mounted) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                      content: Text(e.message),
                                      backgroundColor: AppColors.danger,
                                    ),
                                  );
                                }
                              } finally {
                                if (ctx.mounted) {
                                  setSheetState(() => isSaving = false);
                                }
                              }
                            },
                      icon: const Icon(Icons.campaign_rounded),
                      label: Text(
                        isSaving ? 'Menyimpan...' : 'Simpan Pengumuman',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    titleController.dispose();
    bodyController.dispose();

    if (saved == true && mounted) {
      ref.invalidate(ownerAnnouncementsProvider);
      _showSnackBar('Pengumuman diterbitkan!', isError: false);
    }
  }

  Future<void> _togglePin(AnnouncementModel item) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await ref
          .read(pmsRepositoryProvider)
          .setAnnouncementPinned(item.id, !item.isPinned);
      ref.invalidate(ownerAnnouncementsProvider);
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteAnnouncement(AnnouncementModel item) async {
    if (_isBusy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Pengumuman?'),
        content: Text('Pengumuman "${item.title}" akan dihapus permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isBusy = true);
    try {
      await ref.read(pmsRepositoryProvider).deleteAnnouncement(item.id);
      ref.invalidate(ownerAnnouncementsProvider);
      if (mounted) _showSnackBar('Pengumuman dihapus.', isError: false);
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.danger : AppColors.success,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final announcementsAsync = ref.watch(ownerAnnouncementsProvider);
    final theme = Theme.of(context);

    return LoadingOverlay(
      isLoading: _isBusy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Kelola Pengumuman Kost')),
      body: announcementsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView.error(
          message: error is PmsException
              ? error.message
              : PmsErrorMapper.map(error).message,
          onRetry: _refresh,
        ),
        data: (items) {
          if (items.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  SizedBox(
                    height: MediaQuery.of(context).size.height * 0.62,
                    child: EmptyStateView(
                      icon: Icons.campaign_outlined,
                      title: 'Belum Ada Pengumuman',
                      message:
                          'Buat pengumuman untuk memberi tahu seluruh penghuni '
                          'mengenai perawatan, jadwal bersih-bersih, atau info kost.',
                      actionLabel: '+ Buat Pengumuman',
                      onAction: () => _openAnnouncementForm(),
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
              itemCount: items.length,
              separatorBuilder: (context, index) =>
                  const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final item = items[index];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (item.isPinned) ...[
                              const Icon(
                                Icons.push_pin_rounded,
                                size: 16,
                                color: AppColors.accent,
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                item.title,
                                style: theme.textTheme.titleSmall,
                              ),
                            ),
                            IconButton(
                              tooltip: item.isPinned
                                  ? 'Lepas Pin'
                                  : 'Sematkan di Atas',
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                item.isPinned
                                    ? Icons.push_pin_rounded
                                    : Icons.push_pin_outlined,
                                size: 20,
                                color: item.isPinned
                                    ? AppColors.accent
                                    : AppColors.textMuted,
                              ),
                              onPressed: () => _togglePin(item),
                            ),
                            IconButton(
                              tooltip: 'Edit',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () =>
                                  _openAnnouncementForm(existing: item),
                            ),
                            IconButton(
                              tooltip: 'Hapus',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: AppColors.danger,
                              ),
                              onPressed: () => _deleteAnnouncement(item),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.body,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          DateHelper.formatDateTime(item.createdAt),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_add_announcement',
        onPressed: _isBusy ? null : () => _openAnnouncementForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Buat Pengumuman'),
      ),
    ),
    );
  }
}
