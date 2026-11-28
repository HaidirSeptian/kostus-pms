import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/data/storage_service.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/widgets/loading_overlay.dart';
import '../auth/splash_screen.dart';

/// Halaman Edit Profil & Branding Kost (nama kost, alamat, nama pemilik,
/// nomor WhatsApp, dan upload/ganti logo kost ke `kost-public-media`).
class EditKostProfileScreen extends ConsumerStatefulWidget {
  const EditKostProfileScreen({super.key, required this.kost});

  final KostProfile kost;

  @override
  ConsumerState<EditKostProfileScreen> createState() =>
      _EditKostProfileScreenState();
}

class _EditKostProfileScreenState
    extends ConsumerState<EditKostProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  late final TextEditingController _nameController;
  late final TextEditingController _addressController;
  late final TextEditingController _ownerNameController;
  late final TextEditingController _whatsappController;

  String? _existingLogoUrl;
  Uint8List? _newLogoBytes;
  bool _removeLogo = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.kost.name);
    _addressController = TextEditingController(text: widget.kost.address);
    _ownerNameController = TextEditingController(text: widget.kost.ownerName);
    _whatsappController =
        TextEditingController(text: widget.kost.whatsappNumber);
    _existingLogoUrl = widget.kost.logoUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _ownerNameController.dispose();
    _whatsappController.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    try {
      final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > StorageService.maxFileSizeBytes) {
        if (mounted) {
          _showSnackBar('Ukuran logo maksimal 5 MB.', isError: true);
        }
        return;
      }
      if (mounted) {
        setState(() {
          _newLogoBytes = bytes;
          _removeLogo = false;
        });
      }
    } catch (_) {
      if (mounted) _showSnackBar('Gagal memilih gambar.', isError: true);
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      final storage = ref.read(storageServiceProvider);
      var logoUrl = _removeLogo ? null : _existingLogoUrl;
      if (_newLogoBytes != null) {
        logoUrl = await storage.uploadPublicImage(
          kostId: widget.kost.id,
          folder: StorageFolders.logo,
          bytes: _newLogoBytes!,
        );
      }

      await ref.read(pmsRepositoryProvider).updateKostFields(widget.kost.id, {
        'name': _nameController.text.trim(),
        'address': _addressController.text.trim(),
        'owner_name': _ownerNameController.text.trim(),
        'whatsapp_number': _whatsappController.text.trim(),
        'logo_url': logoUrl,
      });

      if ((_newLogoBytes != null || _removeLogo) &&
          _existingLogoUrl != null &&
          _existingLogoUrl!.isNotEmpty) {
        try {
          await storage.deletePublicFile(_existingLogoUrl!);
        } catch (_) {}
      }

      await ref.read(authControllerProvider).refreshSessionContext();
      if (!mounted) return;
      _showSnackBar('Profil & branding kost diperbarui.', isError: false);
      Navigator.of(context).pop();
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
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
    final hasAnyLogo = _newLogoBytes != null ||
        (!_removeLogo &&
            _existingLogoUrl != null &&
            _existingLogoUrl!.isNotEmpty);

    return LoadingOverlay(
      isLoading: _isSaving,
      message: 'Menyimpan profil kost...',
      child: Scaffold(
        appBar: AppBar(title: const Text('Profil & Branding Kost')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xxl,
            ),
            children: [
              Center(
                child: Column(
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _newLogoBytes != null
                          ? Image.memory(_newLogoBytes!, fit: BoxFit.cover)
                          : (!_removeLogo &&
                                  _existingLogoUrl != null &&
                                  _existingLogoUrl!.isNotEmpty)
                              ? CachedNetworkImage(
                                  imageUrl: _existingLogoUrl!,
                                  fit: BoxFit.cover,
                                  errorWidget: (context, url, error) =>
                                      const KostUsBrandLogo(size: 104),
                                )
                              : const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: KostUsBrandLogo(size: 72),
                                ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.sm,
                      children: [
                        TextButton.icon(
                          onPressed: _isSaving ? null : _pickLogo,
                          icon: const Icon(Icons.photo_library_outlined,
                              size: 18),
                          label: Text(
                            hasAnyLogo ? 'Ganti Logo Kost' : 'Upload Logo Kost',
                          ),
                        ),
                        if (hasAnyLogo)
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.danger,
                            ),
                            onPressed: _isSaving
                                ? null
                                : () => setState(() {
                                      _newLogoBytes = null;
                                      _removeLogo = true;
                                    }),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18),
                            label: const Text('Hapus'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nama Properti Kost *',
                  helperText:
                      'Nama properti kost yang tampil di header & kwitansi resmi KostUs',
                  prefixIcon: Icon(Icons.apartment_rounded),
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Nama kost wajib diisi.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _addressController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Alamat Lengkap *',
                  prefixIcon: Icon(Icons.location_on_outlined),
                  alignLabelWithHint: true,
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Alamat wajib diisi.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _ownerNameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nama Pemilik / Pengelola *',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Nama pemilik wajib diisi.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _whatsappController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Nomor WhatsApp Pemilik *',
                  prefixIcon: Icon(Icons.chat_outlined),
                ),
                validator: (v) {
                  final text = v?.trim() ?? '';
                  if (text.isEmpty) return 'Nomor WhatsApp wajib diisi.';
                  if (!WhatsAppHelper.isValidPhone(text)) {
                    return 'Nomor WhatsApp tidak valid.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: _isSaving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: const Text('Simpan Perubahan'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
