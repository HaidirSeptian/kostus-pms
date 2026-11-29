import 'package:flutter/material.dart';

import '../../core/constants/app_enums.dart';
import '../../core/theme/app_theme.dart';

/// Badge status ringkas (pill) dengan warna semantik KostUs.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.dense = false,
  });

  /// Status tagihan: Lunas, Menunggu Verifikasi, DP, Belum Bayar, Menunggak.
  factory StatusBadge.invoice(InvoiceStatus status, {Key? key, bool dense = false}) {
    final (color, icon) = switch (status) {
      InvoiceStatus.paid => (AppColors.success, Icons.check_circle_rounded),
      InvoiceStatus.pendingVerification => (AppColors.warning, Icons.hourglass_top_rounded),
      InvoiceStatus.partial => (AppColors.info, Icons.pie_chart_rounded),
      InvoiceStatus.unpaid => (AppColors.textSecondary, Icons.receipt_long_rounded),
      InvoiceStatus.overdue => (AppColors.danger, Icons.error_rounded),
    };
    return StatusBadge(key: key, label: status.label, color: color, icon: icon, dense: dense);
  }

  /// Status kamar: Tersedia, Terisi, Perbaikan.
  factory StatusBadge.room(RoomStatus status, {Key? key, bool dense = false}) {
    final (color, icon) = switch (status) {
      RoomStatus.available => (AppColors.success, Icons.meeting_room_rounded),
      RoomStatus.occupied => (AppColors.primary, Icons.person_rounded),
      RoomStatus.maintenance => (AppColors.danger, Icons.build_rounded),
    };
    return StatusBadge(key: key, label: status.label, color: color, icon: icon, dense: dense);
  }

  /// Status tiket keluhan: Menunggu, Diproses, Selesai.
  factory StatusBadge.ticket(TicketStatus status, {Key? key, bool dense = false}) {
    final (color, icon) = switch (status) {
      TicketStatus.pending => (AppColors.danger, Icons.report_rounded),
      TicketStatus.inProgress => (AppColors.warning, Icons.engineering_rounded),
      TicketStatus.resolved => (AppColors.success, Icons.task_alt_rounded),
    };
    return StatusBadge(key: key, label: status.label, color: color, icon: icon, dense: dense);
  }

  /// Prioritas tiket: Rendah, Sedang, Tinggi.
  factory StatusBadge.priority(TicketPriority priority, {Key? key, bool dense = false}) {
    final color = switch (priority) {
      TicketPriority.low => AppColors.success,
      TicketPriority.medium => AppColors.warning,
      TicketPriority.high => AppColors.danger,
    };
    return StatusBadge(
      key: key,
      label: 'Prioritas ${priority.label}',
      color: color,
      icon: Icons.flag_rounded,
      dense: dense,
    );
  }

  final String label;
  final Color color;
  final IconData? icon;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final textStyle = Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: dense ? 10.5 : 11.5,
          letterSpacing: 0.2,
        );
    return Semantics(
      label: 'Status: $label',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 176),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: dense ? 8 : 10,
            vertical: dense ? 3 : 5,
          ),
          decoration: BoxDecoration(
            color: AppColors.tint(color),
            borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
            border: Border.all(color: AppColors.tint(color, 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: dense ? 12 : 14, color: color),
                SizedBox(width: dense ? 3 : 4),
              ],
              Flexible(
                child: Text(
                  label,
                  style: textStyle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
