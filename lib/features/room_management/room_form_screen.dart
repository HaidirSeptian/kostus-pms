import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/currency_formatter.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/data/storage_service.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';
import 'room_facility_icons.dart';

/// Form Tambah / Edit / Hapus Kamar lengkap dengan chip fasilitas kustom
/// dan unggah foto kamar langsung ke bucket publik `kost-public-media`.
class RoomFormScreen extends ConsumerStatefulWidget {
  const RoomFormScreen({super.key, this.room});

  /// `null` untuk tambah kamar baru; terisi untuk edit kamar.
  final RoomModel? room;

  @override
  ConsumerState<RoomFormScreen> createState() => _RoomFormScreenState();
}

class _RoomFormScreenState extends ConsumerState<RoomFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  late final TextEditingController _roomNumberController;
  late final TextEditingController _floorController;
  late final TextEditingController _typeController;
  late final TextEditingController _sizeController;
  late final TextEditingController _priceMonthlyController;
  late final TextEditingController _price6MonthsController;
  late final TextEditingController _priceYearlyController;
  late final TextEditingController _extraPersonFeeController;
  late final TextEditingController _notesController;
  final _customFacilityController = TextEditingController();

  late List<String> _selectedFacilities;
  late List<String> _existingPhotoUrls;
  final List<Uint8List> _pendingPhotos = [];
  final List<String> _removedPhotoUrls = [];

  late bool _allowTwoPeople;
  late RoomStatus _status;
  bool _isSaving = false;
  String _savingMessage = 'Menyimpan data kamar...';

  bool get _isEditing => widget.room != null;
  bool get _isCurrentlyOccupied => widget.room?.status == RoomStatus.occupied;

  @override
  void initState() {
    super.initState();
    final r = widget.room;
    _roomNumberController = TextEditingController(text: r?.roomNumber ?? '');
    _floorController = TextEditingController(text: r?.floor ?? 'Lantai 1');
    _typeController = TextEditingController(text: r?.typeName ?? 'Standar');
    _sizeController = TextEditingController(
      text: r == null
          ? '9'
          : (r.sizeSqm == r.sizeSqm.roundToDouble()
              ? r.sizeSqm.toInt().toString()
              : r.sizeSqm.toString()),
    );
    _priceMonthlyController = TextEditingController(
      text: r != null && r.priceMonthly > 0
          ? CurrencyFormatter.formatPlain(r.priceMonthly)
          : '',
    );
    _price6MonthsController = TextEditingController(
      text: r != null && r.price6Months > 0
          ? CurrencyFormatter.formatPlain(r.price6Months)
          : '',
    );
    _priceYearlyController = TextEditingController(
      text: r != null && r.priceYearly > 0
          ? CurrencyFormatter.formatPlain(r.priceYearly)
          : '',
    );
    _extraPersonFeeController = TextEditingController(
      text: r != null && r.extraPersonFee > 0
          ? CurrencyFormatter.formatPlain(r.extraPersonFee)
          : '',
    );
    _notesController = TextEditingController(text: r?.notes ?? '');

    _selectedFacilities = List<String>.from(r?.facilities ?? const []);
    _existingPhotoUrls = List<String>.from(r?.photoUrls ?? const []);
    _allowTwoPeople = r?.allowTwoPeople ?? false;
    _status = r?.status ?? RoomStatus.available;
  }

  @override
  void dispose() {
    _roomNumberController.dispose();
    _floorController.dispose();
    _typeController.dispose();
    _sizeController.dispose();
    _priceMonthlyController.dispose();
    _price6MonthsController.dispose();
    _priceYearlyController.dispose();
    _extraPersonFeeController.dispose();
    _notesController.dispose();
    _customFacilityController.dispose();
    super.dispose();
  }

  void _toggleFacility(String name) {
    setState(() {
      if (_selectedFacilities.contains(name)) {
        _selectedFacilities.remove(name);
      } else {
        _selectedFacilities.add(name);
      }
    });
  }

  void _addCustomFacility() {
    final text = _customFacilityController.text.trim();
    if (text.isEmpty) return;
    final exists = _selectedFacilities.any(
      (f) => f.toLowerCase() == text.toLowerCase(),
    );
    if (!exists) {
      setState(() => _selectedFacilities.add(text));
    }
    _customFacilityController.clear();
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
          _showSnackBar(
            'Ukuran foto terlalu besar. Maksimal 5 MB per foto.',
            isError: true,
          );
        }
        return;
      }
      if (mounted) setState(() => _pendingPhotos.add(bytes));
    } catch (_) {
      if (mounted) {
        _showSnackBar('Gagal mengambil foto kamar.', isError: true);
      }
    }
  }

  Future<void> _showPhotoSourceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari Galeri'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickPhoto(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ambil Foto dengan Kamera'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickPhoto(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveRoom() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final kostId = ref.read(ownerKostIdProvider);
    if (kostId == null) {
      _showSnackBar('Profil kost tidak ditemukan.', isError: true);
      return;
    }

    setState(() {
      _isSaving = true;
      _savingMessage = _pendingPhotos.isEmpty
          ? 'Menyimpan data kamar...'
          : 'Mengunggah foto kamar...';
    });

    try {
      final storage = ref.read(storageServiceProvider);
      final repo = ref.read(pmsRepositoryProvider);

      // 1. Unggah seluruh foto kamar baru ke bucket publik `kost-public-media`.
      final uploadedUrls = <String>[];
      for (var i = 0; i < _pendingPhotos.length; i++) {
        if (mounted) {
          setState(
            () => _savingMessage =
                'Mengunggah foto ${i + 1} dari ${_pendingPhotos.length}...',
          );
        }
        final url = await storage.uploadPublicImage(
          kostId: kostId,
          folder: StorageFolders.rooms,
          bytes: _pendingPhotos[i],
        );
        uploadedUrls.add(url);
      }

      if (mounted) setState(() => _savingMessage = 'Menyimpan kamar...');

      final allPhotos = [..._existingPhotoUrls, ...uploadedUrls];
      final sizeSqm = double.tryParse(
            _sizeController.text.trim().replaceAll(',', '.'),
          ) ??
          9.0;
      final now = DateTime.now();

      final model = RoomModel(
        id: widget.room?.id ?? '',
        kostId: kostId,
        roomNumber: _roomNumberController.text.trim(),
        floor: _floorController.text.trim(),
        typeName: _typeController.text.trim(),
        sizeSqm: sizeSqm,
        facilities: _selectedFacilities,
        priceMonthly: CurrencyFormatter.parse(_priceMonthlyController.text),
        price6Months: CurrencyFormatter.parse(_price6MonthsController.text),
        priceYearly: CurrencyFormatter.parse(_priceYearlyController.text),
        allowTwoPeople: _allowTwoPeople,
        extraPersonFee: _allowTwoPeople
            ? CurrencyFormatter.parse(_extraPersonFeeController.text)
            : 0,
        status: _isCurrentlyOccupied ? RoomStatus.occupied : _status,
        photoUrls: allPhotos,
        notes: _notesController.text.trim(),
        createdAt: widget.room?.createdAt ?? now,
        updatedAt: now,
      );

      if (_isEditing) {
        await repo.updateRoom(model);
      } else {
        await repo.createRoom(model);
      }

      // Bersihkan foto lama yang dihapus pengguna di storage (best-effort).
      for (final removedUrl in _removedPhotoUrls) {
        try {
          await storage.deletePublicFile(removedUrl);
        } catch (_) {}
      }

      if (!mounted) return;
      _showSnackBar(
        _isEditing
            ? 'Perubahan Kamar ${model.roomNumber} disimpan.'
            : 'Kamar ${model.roomNumber} berhasil ditambahkan!',
        isError: false,
      );
      Navigator.of(context).pop(true);
    } on PmsException catch (e) {
      if (mounted) _showSnackBar(e.message, isError: true);
    } catch (_) {
      if (mounted) {
        _showSnackBar('Gagal menyimpan kamar. Silakan coba lagi.',
            isError: true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmDeleteRoom() async {
    final room = widget.room;
    if (room == null || _isSaving) return;

    if (room.isOccupied) {
      _showSnackBar(
        'Kamar sedang ditempati penghuni aktif. Lakukan check-out terlebih dahulu.',
        isError: true,
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Hapus Kamar ${room.roomNumber}?'),
        content: const Text(
          'Data kamar ini akan dihapus permanen. Riwayat tagihan lama tetap '
          'aman tersimpan di pembukuan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus Kamar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _isSaving = true;
      _savingMessage = 'Menghapus kamar...';
    });
    try {
      await ref.read(pmsRepositoryProvider).deleteRoom(room.id);
      if (!mounted) return;
      _showSnackBar('Kamar ${room.roomNumber} telah dihapus.', isError: false);
      Navigator.of(context).pop(true);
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
    final theme = Theme.of(context);
    final existingFloors = ref.watch(ownerFloorsProvider);
    final customFacilities = _selectedFacilities
        .where((f) => !RoomPresets.facilities.contains(f))
        .toList();

    return LoadingOverlay(
      isLoading: _isSaving,
      message: _savingMessage,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditing
              ? 'Edit Kamar ${widget.room!.roomNumber}'
              : 'Tambah Kamar Baru'),
          actions: [
            if (_isEditing)
              IconButton(
                tooltip: 'Hapus Kamar',
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.danger,
                ),
                onPressed: _isSaving ? null : _confirmDeleteRoom,
              ),
          ],
        ),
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
              // 1. Foto Kamar
              _SectionTitle(
                title: 'Foto Kamar',
                subtitle: 'Tampil di daftar kamar & portal penghuni (maks. 5 MB/foto)',
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                height: 112,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    // Tombol Tambah Foto
                    InkWell(
                      onTap: _isSaving ? null : _showPhotoSourceSheet,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      child: Container(
                        width: 112,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.4),
                            width: 1.4,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.add_a_photo_outlined,
                              color: AppColors.primary,
                              size: 28,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tambah Foto',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Foto Existing (URL publik)
                    for (var i = 0; i < _existingPhotoUrls.length; i++) ...[
                      const SizedBox(width: AppSpacing.sm),
                      _PhotoThumbTile(
                        child: CachedNetworkImage(
                          imageUrl: _existingPhotoUrls[i],
                          fit: BoxFit.cover,
                          placeholder: (context, url) => const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          errorWidget: (context, url, error) => const Icon(
                            Icons.broken_image_outlined,
                            color: AppColors.textMuted,
                          ),
                        ),
                        onRemove: () => setState(() {
                          _removedPhotoUrls.add(_existingPhotoUrls.removeAt(i));
                        }),
                      ),
                    ],
                    // Foto Baru (Bytes)
                    for (var i = 0; i < _pendingPhotos.length; i++) ...[
                      const SizedBox(width: AppSpacing.sm),
                      _PhotoThumbTile(
                        child: Image.memory(
                          _pendingPhotos[i],
                          fit: BoxFit.cover,
                        ),
                        onRemove: () =>
                            setState(() => _pendingPhotos.removeAt(i)),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 2. Identitas Kamar
              const _SectionTitle(title: 'Identitas & Spesifikasi Kamar'),
              const SizedBox(height: AppSpacing.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _roomNumberController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                        labelText: 'Nomor Kamar *',
                        hintText: 'Mis. 101 / A1',
                        prefixIcon: Icon(Icons.door_front_door_outlined),
                      ),
                      validator: (v) => (v?.trim().isEmpty ?? true)
                          ? 'Nomor kamar wajib diisi.'
                          : null,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _sizeController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Luas (m²) *',
                        hintText: 'Mis. 12',
                        suffixText: 'm²',
                      ),
                      validator: (v) {
                        final parsed = double.tryParse(
                          (v ?? '').trim().replaceAll(',', '.'),
                        );
                        if (parsed == null || parsed <= 0 || parsed >= 1000) {
                          return 'Luas tidak valid.';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              TextFormField(
                controller: _floorController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Lantai *',
                  hintText: 'Contoh: Lantai 1, Lantai 2',
                  prefixIcon: Icon(Icons.layers_outlined),
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Nama lantai wajib diisi.'
                    : null,
              ),
              if (existingFloors.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  children: existingFloors
                      .map(
                        (floor) => ActionChip(
                          label: Text(floor),
                          visualDensity: VisualDensity.compact,
                          onPressed: () =>
                              setState(() => _floorController.text = floor),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: AppSpacing.md),

              TextFormField(
                controller: _typeController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Tipe Kamar *',
                  hintText: 'Standar, Deluxe, VIP, Eksekutif',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                validator: (v) => (v?.trim().isEmpty ?? true)
                    ? 'Tipe kamar wajib diisi.'
                    : null,
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                children: RoomPresets.roomTypes
                    .map(
                      (type) => ActionChip(
                        label: Text(type),
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            setState(() => _typeController.text = type),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 3. Fasilitas Kamar
              const _SectionTitle(
                title: 'Fasilitas Kamar',
                subtitle: 'Pilih fasilitas yang tersedia atau tambahkan sendiri',
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final facility in RoomPresets.facilities)
                    FilterChip(
                      label: Text(facility),
                      selected: _selectedFacilities.contains(facility),
                      onSelected: (_) => _toggleFacility(facility),
                    ),
                  for (final custom in customFacilities)
                    InputChip(
                      label: Text(custom),
                      selected: true,
                      onDeleted: () =>
                          setState(() => _selectedFacilities.remove(custom)),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customFacilityController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addCustomFacility(),
                      decoration: const InputDecoration(
                        hintText: 'Tambah fasilitas kustom (mis. Balkon, TV)',
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  OutlinedButton(
                    onPressed: _addCustomFacility,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                    ),
                    child: const Text('Tambah'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              // 4. Tarif & Kapasitas
              const _SectionTitle(
                title: 'Tarif Sewa & Kapasitas',
                subtitle: 'Tarif 6 bulan & tahunan bersifat opsional',
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _priceMonthlyController,
                keyboardType: TextInputType.number,
                inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                decoration: const InputDecoration(
                  labelText: 'Harga Sewa Bulanan *',
                  prefixText: 'Rp ',
                  prefixIcon: Icon(Icons.payments_outlined),
                ),
                validator: (v) {
                  if (CurrencyFormatter.parse(v) <= 0) {
                    return 'Harga bulanan wajib diisi lebih dari Rp 0.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _price6MonthsController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                      decoration: const InputDecoration(
                        labelText: 'Harga 6 Bulan',
                        prefixText: 'Rp ',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: TextFormField(
                      controller: _priceYearlyController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                      decoration: const InputDecoration(
                        labelText: 'Harga Tahunan',
                        prefixText: 'Rp ',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              Card(
                child: Column(
                  children: [
                    SwitchListTile(
                      value: _allowTwoPeople,
                      onChanged: (v) => setState(() => _allowTwoPeople = v),
                      title: const Text('Izinkan Sekamar Berdua'),
                      subtitle: const Text(
                        'Aktifkan jika kamar boleh dihuni 2 orang',
                      ),
                    ),
                    if (_allowTwoPeople)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          0,
                          AppSpacing.lg,
                          AppSpacing.lg,
                        ),
                        child: TextFormField(
                          controller: _extraPersonFeeController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                          decoration: const InputDecoration(
                            labelText: 'Biaya Tambahan Orang Ke-2',
                            prefixText: 'Rp ',
                            helperText:
                                'Otomatis ditambahkan ke sewa bila dihuni 2 orang',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 5. Status & Catatan
              const _SectionTitle(title: 'Status & Catatan Kamar'),
              const SizedBox(height: AppSpacing.sm),
              if (_isCurrentlyOccupied)
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.tint(AppColors.primary, 0.08),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                    border: Border.all(
                      color: AppColors.tint(AppColors.primary, 0.25),
                    ),
                  ),
                  child: Row(
                    children: [
                      StatusBadge.room(RoomStatus.occupied),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Text(
                          'Status kamar diatur otomatis saat proses Check-in & Check-out.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                )
              else
                DropdownButtonFormField<RoomStatus>(
                  initialValue: _status == RoomStatus.occupied
                      ? RoomStatus.available
                      : _status,
                  decoration: const InputDecoration(
                    labelText: 'Status Kamar',
                    prefixIcon: Icon(Icons.flag_outlined),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: RoomStatus.available,
                      child: Text('Tersedia (Siap Disewa)'),
                    ),
                    DropdownMenuItem(
                      value: RoomStatus.maintenance,
                      child: Text('Perbaikan (Sementara Tidak Disewakan)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _status = v);
                  },
                ),
              const SizedBox(height: AppSpacing.md),

              TextFormField(
                controller: _notesController,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Catatan Tambahan (Opsional)',
                  hintText: 'Mis. Dekat tangga, meteran listrik nomor 014...',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              FilledButton.icon(
                onPressed: _isSaving ? null : _saveRoom,
                icon: const Icon(Icons.save_outlined),
                label: Text(
                  _isEditing ? 'Simpan Perubahan Kamar' : 'Simpan Kamar Baru',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleMedium),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: theme.textTheme.bodySmall),
        ],
      ],
    );
  }
}

class _PhotoThumbTile extends StatelessWidget {
  const _PhotoThumbTile({required this.child, required this.onRemove});

  final Widget child;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: Container(
            width: 112,
            height: 112,
            color: AppColors.divider,
            child: child,
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 16,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
