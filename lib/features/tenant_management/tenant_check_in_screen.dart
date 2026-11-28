import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/clipboard_helper.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_helper.dart';
import '../../core/utils/whatsapp_helper.dart';
import '../../shared/data/pms_exception.dart';
import '../../shared/data/storage_service.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/auth_provider.dart';
import '../../shared/providers/core_providers.dart';
import '../../shared/providers/owner_providers.dart';
import '../../shared/widgets/widgets.dart';
import '../room_management/room_form_screen.dart';

/// Form Check-In Penghuni Baru yang memanggil RPC atomik `check_in_tenant`
/// serta mengunggah foto KTP secara privat ke `kost-private-docs`.
class TenantCheckInScreen extends ConsumerStatefulWidget {
  const TenantCheckInScreen({super.key, this.preselectedRoomId});

  final String? preselectedRoomId;

  @override
  ConsumerState<TenantCheckInScreen> createState() =>
      _TenantCheckInScreenState();
}

class _TenantCheckInScreenState extends ConsumerState<TenantCheckInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();

  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emergencyNameController = TextEditingController();
  final _emergencyPhoneController = TextEditingController();
  final _depositController = TextEditingController(text: '0');

  String? _selectedRoomId;
  DateTime _checkInDate = DateHelper.today();
  late int _billingDay;
  DurationType _durationType = DurationType.monthly;
  int _occupantsCount = 1;
  Uint8List? _ktpBytes;

  bool _isSubmitting = false;
  String _submittingMessage = 'Memproses check-in...';

  @override
  void initState() {
    super.initState();
    _selectedRoomId = widget.preselectedRoomId;
    _billingDay = _checkInDate.day.clamp(1, 28);
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _phoneController.dispose();
    _emergencyNameController.dispose();
    _emergencyPhoneController.dispose();
    _depositController.dispose();
    super.dispose();
  }

  Future<void> _pickCheckInDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _checkInDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      locale: const Locale('id', 'ID'),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _checkInDate = picked;
      _billingDay = picked.day.clamp(1, 28);
    });
  }

  Future<void> _pickKtpPhoto(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.lengthInBytes > StorageService.maxFileSizeBytes) {
        if (mounted) {
          _showSnackBar(
            'Ukuran foto KTP terlalu besar. Maksimal 5 MB.',
            isError: true,
          );
        }
        return;
      }
      if (mounted) setState(() => _ktpBytes = bytes);
    } catch (_) {
      if (mounted) {
        _showSnackBar('Gagal mengambil foto KTP.', isError: true);
      }
    }
  }

  Future<void> _showKtpSourceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Foto KTP dengan Kamera'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickKtpPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih Foto KTP dari Galeri'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickKtpPhoto(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitCheckIn(RoomModel selectedRoom) async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final kost = ref.read(currentKostProfileProvider);
    if (kost == null) {
      _showSnackBar('Profil kost tidak ditemukan.', isError: true);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submittingMessage = _ktpBytes != null
          ? 'Mengunggah foto KTP secara terenkripsi...'
          : 'Mendaftarkan penghuni ke kamar...';
    });

    try {
      String? ktpPath;
      if (_ktpBytes != null) {
        ktpPath = await ref.read(storageServiceProvider).uploadPrivateDocument(
              kostId: kost.id,
              folder: StorageFolders.ktp,
              bytes: _ktpBytes!,
            );
      }

      if (mounted) {
        setState(() => _submittingMessage = 'Menyimpan data check-in...');
      }

      final result = await ref.read(pmsRepositoryProvider).checkInTenant(
            kostId: kost.id,
            roomId: selectedRoom.id,
            fullName: _fullNameController.text.trim(),
            phone: _phoneController.text.trim(),
            emergencyName: _emergencyNameController.text.trim(),
            emergencyPhone: _emergencyPhoneController.text.trim(),
            checkInDate: _checkInDate,
            billingDay: _billingDay,
            durationType: _durationType,
            occupantsCount: selectedRoom.allowTwoPeople ? _occupantsCount : 1,
            depositAmount: CurrencyFormatter.parse(_depositController.text),
            ktpPhotoPath: ktpPath,
          );

      ref.read(ownerDataControllerProvider).invalidateRoomsAndTenants();

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      await _showCheckInSuccessDialog(
        tenantName: _fullNameController.text.trim(),
        tenantPhone: _phoneController.text.trim(),
        inviteCode: result.inviteCode,
        roomNumber: result.roomNumber,
        kostName: kost.name,
      );

      if (mounted) Navigator.of(context).pop(true);
    } on PmsException catch (e) {
      final cause = e.cause;
      if (cause is PostgrestException) {
        debugPrint(
          '[CheckIn PostgrestException] code=${cause.code} | '
          'message=${cause.message} | details=${cause.details} | hint=${cause.hint}',
        );
      } else {
        debugPrint(
          '[CheckIn Error] code=${e.code} | message=${e.rawMessage ?? e.message}',
        );
      }
      if (mounted) {
        _showSnackBar(
          e.diagnosticMessage,
          isError: true,
          duration: const Duration(seconds: 6),
        );
      }
    } on PostgrestException catch (e) {
      debugPrint(
        '[CheckIn PostgrestException] code=${e.code} | '
        'message=${e.message} | details=${e.details} | hint=${e.hint}',
      );
      if (mounted) {
        _showSnackBar(
          'Gagal check-in [${e.code ?? '-'}]: ${e.message}',
          isError: true,
          duration: const Duration(seconds: 6),
        );
      }
    } catch (e) {
      debugPrint('[CheckIn Unexpected Error] $e');
      if (mounted) {
        _showSnackBar(
          'Gagal memproses check-in: $e',
          isError: true,
          duration: const Duration(seconds: 6),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _showCheckInSuccessDialog({
    required String tenantName,
    required String tenantPhone,
    required String inviteCode,
    required String roomNumber,
    required String kostName,
  }) {
    var codeCopied = false;
    String? dialogFeedback;

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final theme = Theme.of(ctx);
            return AlertDialog(
              icon: const Icon(
                Icons.check_circle_rounded,
                color: AppColors.success,
                size: 48,
              ),
              title: const Text('Check-In Berhasil!'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '$tenantName kini tercatat menghuni Kamar $roomNumber.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      decoration: BoxDecoration(
                        color: AppColors.tint(AppColors.primary, 0.08),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusMd),
                        border: Border.all(
                          color: AppColors.accent,
                          width: 1.5,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            'KODE AKSES PENGHUNI',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.textSecondary,
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SelectableText(
                            inviteCode,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 2.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Bagikan kode ini ke penghuni agar mereka dapat menghubungkan '
                      'akun di aplikasi KostUs.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                    if (dialogFeedback != null) ...[
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: AppColors.tint(AppColors.success, 0.12),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusSm),
                          border: Border.all(
                            color: AppColors.success.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: AppColors.success,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                dialogFeedback!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.text,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await ClipboardHelper.copyWithFeedback(
                          ctx,
                          text: inviteCode,
                          successMessage:
                              'Kode $inviteCode disalin ke Clipboard.',
                          fallbackTitle: 'Salin Kode Akses',
                        );
                        if (ctx.mounted && ok) {
                          setDialogState(() {
                            codeCopied = true;
                            dialogFeedback =
                                'Kode akses $inviteCode berhasil disalin ke Clipboard.';
                          });
                        }
                      },
                      icon: Icon(
                        codeCopied ? Icons.check_rounded : Icons.copy_rounded,
                        size: 18,
                      ),
                      label: Text(
                        codeCopied ? 'Kode Tersalin!' : 'Salin Kode',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.success,
                      ),
                      onPressed: () async {
                        final res = await WhatsAppHelper.launchWithFeedback(
                          ctx,
                          () => WhatsAppHelper.sendInviteCode(
                            tenantPhone: tenantPhone,
                            tenantName: tenantName,
                            inviteCode: inviteCode,
                            roomNumber: roomNumber,
                            kostName: kostName,
                          ),
                        );
                        if (ctx.mounted && res != null) {
                          setDialogState(() {
                            dialogFeedback = res.wasCopiedFallback
                                ? 'Pembuka WA diblokir pratinjau. Pesan WA lengkap '
                                    '(tujuan +${res.normalizedPhone}) sudah otomatis '
                                    'disalin ke Clipboard — silakan tempel di WhatsApp.'
                                : 'Membuka WhatsApp ke nomor +${res.normalizedPhone}...';
                          });
                        }
                      },
                      icon: const Icon(Icons.chat_rounded, size: 18),
                      label: const Text('Kirim Kode ke WhatsApp Penghuni'),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Selesai'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showSnackBar(
    String message, {
    required bool isError,
    Duration duration = const Duration(seconds: 4),
  }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: duration,
          backgroundColor: isError ? AppColors.danger : AppColors.success,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final roomsAsync = ref.watch(ownerRoomsProvider);
    final theme = Theme.of(context);

    return LoadingOverlay(
      isLoading: _isSubmitting,
      message: _submittingMessage,
      child: Scaffold(
        appBar: AppBar(title: const Text('Check-In Penghuni Baru')),
        body: roomsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyStateView.error(
            message: error is PmsException
                ? error.message
                : PmsErrorMapper.map(error).message,
            onRetry: () => ref.invalidate(ownerRoomsProvider),
          ),
          data: (rooms) {
            final availableRooms = rooms.where((r) => r.isAvailable).toList();

            if (availableRooms.isEmpty) {
              return EmptyStateView(
                icon: Icons.no_meeting_room_outlined,
                title: 'Tidak Ada Kamar Tersedia',
                message:
                    'Seluruh kamar sedang terisi atau dalam perbaikan. '
                    'Tambahkan kamar baru terlebih dahulu untuk melakukan check-in.',
                actionLabel: '+ Tambah Kamar Baru',
                onAction: () async {
                  final created = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(builder: (_) => const RoomFormScreen()),
                  );
                  if (created == true && mounted) {
                    ref
                        .read(ownerDataControllerProvider)
                        .invalidateRoomsAndTenants();
                  }
                },
              );
            }

            // Pastikan kamar terpilih ada dalam daftar kamar tersedia.
            final selectedRoom = availableRooms.firstWhere(
              (r) => r.id == _selectedRoomId,
              orElse: () => availableRooms.first,
            );
            _selectedRoomId = selectedRoom.id;
            if (!selectedRoom.allowTwoPeople && _occupantsCount > 1) {
              _occupantsCount = 1;
            }

            final estimatedRent = selectedRoom.priceFor(
              _durationType,
              occupants: _occupantsCount,
            );

            return Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: [
                  // 1. Pilih Kamar Tersedia
                  Text('Pilih Kamar Tersedia', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  DropdownButtonFormField<String>(
                    initialValue: selectedRoom.id,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Kamar *',
                      prefixIcon: Icon(Icons.meeting_room_outlined),
                    ),
                    items: availableRooms
                        .map(
                          (room) => DropdownMenuItem<String>(
                            value: room.id,
                            child: Text(
                              'Kamar ${room.roomNumber} (${room.typeName}) • '
                              '${CurrencyFormatter.format(room.priceMonthly)}/bln',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      final target = availableRooms.firstWhere((r) => r.id == id);
                      setState(() {
                        _selectedRoomId = id;
                        if (!target.allowTwoPeople) _occupantsCount = 1;
                      });
                    },
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // 2. Data Diri Penghuni
                  Text('Data Penghuni', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: _fullNameController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nama Lengkap Penghuni *',
                      hintText: 'Sesuai KTP',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true)
                        ? 'Nama penghuni wajib diisi.'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),

                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Nomor WhatsApp / HP *',
                      hintText: 'Contoh: 081234567890',
                      prefixIcon: Icon(Icons.phone_outlined),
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
                  const SizedBox(height: AppSpacing.md),

                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _emergencyNameController,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Kontak Darurat',
                            hintText: 'Nama orang tua/wali',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: TextFormField(
                          controller: _emergencyPhoneController,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'HP Darurat',
                            hintText: '08xxxxxxxxxx',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // 3. Ketentuan Sewa
                  Text('Ketentuan Sewa', style: theme.textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.md),

                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: _pickCheckInDate,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Tanggal Masuk',
                            ),
                            child: Text(
                              DateHelper.formatShort(_checkInDate),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _billingDay,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Tgl Jatuh Tempo',
                          ),
                          items: [
                            for (var d = 1; d <= 28; d++)
                              DropdownMenuItem(
                                value: d,
                                child: Text(
                                  'Tanggal $d',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _billingDay = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<DurationType>(
                          initialValue: _durationType,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Durasi Sewa',
                          ),
                          items: DurationType.values
                              .map(
                                (d) => DropdownMenuItem(
                                  value: d,
                                  child: Text(
                                    d.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _durationType = v);
                          },
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _occupantsCount,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Jumlah Penghuni',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 1,
                              child: Text(
                                '1 Orang',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (selectedRoom.allowTwoPeople)
                              const DropdownMenuItem(
                                value: 2,
                                child: Text(
                                  '2 Orang',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _occupantsCount = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),

                  TextFormField(
                    controller: _depositController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [RupiahInputFormatter(maxDigits: 9)],
                    decoration: const InputDecoration(
                      labelText: 'Uang Deposit / Jaminan (Opsional)',
                      prefixText: 'Rp ',
                      prefixIcon: Icon(Icons.savings_outlined),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),

                  // Estimasi Tarif Kamar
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
                        const Icon(
                          Icons.payments_outlined,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Tarif Sewa (${_durationType.label}, $_occupantsCount orang)',
                                style: theme.textTheme.bodySmall,
                              ),
                              Text(
                                CurrencyFormatter.format(estimatedRent),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xl),

                  // 4. Foto KTP Privat
                  Text(
                    'Foto KTP Penghuni (Opsional — Tersimpan Privat)',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Foto KTP disimpan di penyimpanan privat khusus Pemilik Kost '
                    'dan hanya dapat diakses menggunakan Signed URL.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),

                  if (_ktpBytes != null)
                    Column(
                      children: [
                        ClipRRect(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusMd),
                          child: Container(
                            height: 180,
                            width: double.infinity,
                            color: AppColors.divider,
                            child: Image.memory(_ktpBytes!, fit: BoxFit.cover),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Wrap(
                          spacing: AppSpacing.sm,
                          children: [
                            TextButton.icon(
                              onPressed: _showKtpSourceSheet,
                              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                              label: const Text('Ganti Foto KTP'),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.danger,
                              ),
                              onPressed: () => setState(() => _ktpBytes = null),
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 18),
                              label: const Text('Hapus'),
                            ),
                          ],
                        ),
                      ],
                    )
                  else
                    OutlinedButton.icon(
                      onPressed: _showKtpSourceSheet,
                      icon: const Icon(Icons.badge_outlined),
                      label: const Text('Unggah Foto KTP'),
                    ),

                  const SizedBox(height: AppSpacing.xl),

                  FilledButton.icon(
                    onPressed: _isSubmitting
                        ? null
                        : () => _submitCheckIn(selectedRoom),
                    icon: const Icon(Icons.how_to_reg_rounded),
                    label: const Text('Proses Check-In & Buat Kode Akses'),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
