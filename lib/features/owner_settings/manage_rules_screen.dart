import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/widgets/widgets.dart';

/// Halaman Kelola Tata Tertib Kost (`kost_profiles.rules_json`):
/// Pemilik dapat menambah, mengedit, dan menghapus poin tata tertib yang tampil
/// di Portal Penghuni.
class ManageRulesScreen extends ConsumerStatefulWidget {
  const ManageRulesScreen({super.key, required this.kost});

  final KostProfile kost;

  @override
  ConsumerState<ManageRulesScreen> createState() => _ManageRulesScreenState();
}

class _ManageRulesScreenState extends ConsumerState<ManageRulesScreen> {
  late List<String> _rules;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _rules = List<String>.from(widget.kost.rules);
  }

  Future<void> _persistRules() async {
    setState(() => _isSaving = true);
    try {
      await ref.read(pmsRepositoryProvider).updateKostFields(widget.kost.id, {
        'rules_json': _rules,
      });
      await ref.read(authControllerProvider).refreshSessionContext();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Tata tertib kost diperbarui.'),
              backgroundColor: AppColors.success,
            ),
          );
      }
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

  Future<void> _showRuleDialog({int? editIndex}) async {
    final formKey = GlobalKey<FormState>();
    final controller = TextEditingController(
      text: editIndex == null ? '' : _rules[editIndex],
    );
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          editIndex == null ? 'Tambah Tata Tertib' : 'Edit Tata Tertib',
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            maxLines: 3,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Isi Aturan Kost *',
              hintText: 'Contoh: Jam malam tamu maksimal pukul 22.00 WIB.',
              alignLabelWithHint: true,
            ),
            validator: (v) =>
                (v?.trim().isEmpty ?? true) ? 'Isi aturan wajib diisi.' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              if (!(formKey.currentState?.validate() ?? false)) return;
              Navigator.of(ctx).pop(controller.text.trim());
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (result == null || !mounted) return;
    setState(() {
      if (editIndex == null) {
        _rules.add(result);
      } else {
        _rules[editIndex] = result;
      }
    });
    await _persistRules();
  }

  Future<void> _deleteRule(int index) async {
    setState(() => _rules.removeAt(index));
    await _persistRules();
  }

  @override
  Widget build(BuildContext context) {
    return LoadingOverlay(
      isLoading: _isSaving,
      message: 'Menyimpan tata tertib...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Kelola Tata Tertib Kost')),
        body: _rules.isEmpty
            ? EmptyStateView(
                icon: Icons.gavel_rounded,
                title: 'Belum Ada Tata Tertib',
                message:
                    'Tambahkan poin tata tertib kost agar penghuni memahami '
                    'aturan bersama di halaman Kamar Saya.',
                actionLabel: '+ Tambah Aturan Pertama',
                onAction: () => _showRuleDialog(),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  96,
                ),
                itemCount: _rules.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: AppColors.tint(AppColors.primary),
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Text(_rules[index]),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Edit aturan',
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            onPressed: _isSaving
                                ? null
                                : () => _showRuleDialog(editIndex: index),
                          ),
                          IconButton(
                            tooltip: 'Hapus aturan',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 20,
                              color: AppColors.danger,
                            ),
                            onPressed:
                                _isSaving ? null : () => _deleteRule(index),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'fab_add_rule',
          onPressed: _isSaving ? null : () => _showRuleDialog(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Tambah Aturan'),
        ),
      ),
    );
  }
}
