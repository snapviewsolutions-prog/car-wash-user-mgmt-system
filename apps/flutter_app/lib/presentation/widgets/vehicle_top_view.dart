import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/entities/vehicle_capture_segments.dart';
import 'glass_panel.dart';

typedef SegmentTapCallback = void Function(VehicleExteriorSegment segment);

/// Layout fractions tuned to [assets/images/vehicle_top_view.png] (647×1024).
const _vehicleTopViewAspectRatio = 647 / 1024;

/// Center point of each numbered marker on the top-view asset (x, y ∈ 0…1).
const _markerFractions = <VehicleExteriorSegment, Offset>{
  VehicleExteriorSegment.front: Offset(0.50, 0.065),
  VehicleExteriorSegment.bonnet: Offset(0.50, 0.20),
  VehicleExteriorSegment.leftFront: Offset(0.17, 0.31),
  VehicleExteriorSegment.rightFront: Offset(0.83, 0.31),
  VehicleExteriorSegment.top: Offset(0.50, 0.46),
  VehicleExteriorSegment.leftRear: Offset(0.17, 0.66),
  VehicleExteriorSegment.rightRear: Offset(0.83, 0.66),
  VehicleExteriorSegment.rear: Offset(0.50, 0.935),
};

/// Top-down car schematic with numbered balloon markers for each exterior zone.
class VehicleTopView extends StatelessWidget {
  const VehicleTopView({
    required this.captured,
    required this.onSegmentTap,
    this.activeSegment,
    this.busy = false,
    this.segmentThumbnails,
    super.key,
  });

  final Set<VehicleExteriorSegment> captured;
  final VehicleExteriorSegment? activeSegment;
  final SegmentTapCallback onSegmentTap;
  final bool busy;
  final Map<VehicleExteriorSegment, Widget>? segmentThumbnails;

  static const _markerSize = 38.0;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'VEHICLE PHOTOS',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Tap a numbered area to capture that part',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: AspectRatio(
                aspectRatio: _vehicleTopViewAspectRatio,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final h = constraints.maxHeight;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.surfaceElevated,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: Image.asset(
                                'assets/images/vehicle_top_view.png',
                                fit: BoxFit.contain,
                                errorBuilder: (context, error, stackTrace) {
                                  return Center(
                                    child: Icon(
                                      Icons.directions_car_filled_outlined,
                                      size: 120,
                                      color: AppColors.textMuted.withValues(alpha: 0.5),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                        if (busy)
                          Positioned.fill(
                            child: ColoredBox(
                              color: AppColors.background.withValues(alpha: 0.55),
                              child: const Center(child: CircularProgressIndicator()),
                            ),
                          ),
                        ...vehicleExteriorSegments.map((segment) {
                          final fraction = _markerFractions[segment]!;
                          return Positioned(
                            left: w * fraction.dx - _markerSize / 2,
                            top: h * fraction.dy - _markerSize / 2,
                            child: _SegmentMarker(
                              number: segment.number,
                              label: segment.label,
                              captured: captured.contains(segment),
                              active: activeSegment == segment,
                              thumbnail: segmentThumbnails?[segment],
                              onTap: busy ? null : () => onSegmentTap(segment),
                            ),
                          );
                        }),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _SegmentLegend(captured: captured),
        ],
      ),
    );
  }
}

class _SegmentLegend extends StatelessWidget {
  const _SegmentLegend({required this.captured});

  final Set<VehicleExteriorSegment> captured;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: vehicleExteriorSegments.map((segment) {
        final done = captured.contains(segment);
        return Chip(
          avatar: CircleAvatar(
            radius: 10,
            backgroundColor: done ? AppColors.success : AppColors.primary,
            child: Text(
              '${segment.number}',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: done ? AppColors.textPrimary : AppColors.onPrimary,
              ),
            ),
          ),
          label: Text(
            segment.label,
            style: TextStyle(
              fontSize: 11,
              color: done ? AppColors.success : AppColors.textMuted,
              fontWeight: done ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        );
      }).toList(),
    );
  }
}

class _SegmentMarker extends StatelessWidget {
  const _SegmentMarker({
    required this.number,
    required this.label,
    required this.captured,
    required this.active,
    required this.onTap,
    this.thumbnail,
  });

  final int number;
  final String label;
  final bool captured;
  final bool active;
  final VoidCallback? onTap;
  final Widget? thumbnail;

  @override
  Widget build(BuildContext context) {
    final borderColor = captured
        ? AppColors.success
        : active
            ? AppColors.primaryHover
            : AppColors.primary;
    final fillColor = captured
        ? AppColors.success.withValues(alpha: 0.85)
        : active
            ? AppColors.primary.withValues(alpha: 0.9)
            : AppColors.surfaceCard.withValues(alpha: 0.92);

    return Semantics(
      button: true,
      label: '$label, ${captured ? 'captured' : 'not captured'}',
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          elevation: active ? 6 : 2,
          shadowColor: borderColor.withValues(alpha: 0.5),
          shape: const CircleBorder(),
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: fillColor,
                shape: BoxShape.circle,
                border: Border.all(color: borderColor, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.45),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                  if (active)
                    BoxShadow(
                      color: borderColor.withValues(alpha: 0.5),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                ],
              ),
              alignment: Alignment.center,
              child: thumbnail != null
                  ? ClipOval(child: SizedBox.expand(child: thumbnail))
                  : captured
                      ? Icon(Icons.check, size: 18, color: AppColors.textPrimary)
                      : Text(
                          '$number',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Optional interior damage capture slots (max 2).
class VehicleInteriorCaptureRow extends StatelessWidget {
  const VehicleInteriorCaptureRow({
    required this.captured,
    required this.onSlotTap,
    this.activeSlot,
    this.busy = false,
    this.slotThumbnails,
    super.key,
  });

  final Set<VehicleInteriorSlot> captured;
  final VehicleInteriorSlot? activeSlot;
  final void Function(VehicleInteriorSlot slot) onSlotTap;
  final bool busy;
  final Map<VehicleInteriorSlot, Widget>? slotThumbnails;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'INTERIOR (OPTIONAL)',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Up to $maxInteriorPhotos photos to document bad interior condition',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: vehicleInteriorSlots.map((slot) {
              final done = captured.contains(slot);
              final active = activeSlot == slot;
              return _InteriorSlotButton(
                slot: slot,
                captured: done,
                active: active,
                thumbnail: slotThumbnails?[slot],
                onTap: busy ? null : () => onSlotTap(slot),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _InteriorSlotButton extends StatelessWidget {
  const _InteriorSlotButton({
    required this.slot,
    required this.captured,
    required this.active,
    required this.onTap,
    this.thumbnail,
  });

  final VehicleInteriorSlot slot;
  final bool captured;
  final bool active;
  final VoidCallback? onTap;
  final Widget? thumbnail;

  @override
  Widget build(BuildContext context) {
    final borderColor = captured
        ? AppColors.success
        : active
            ? AppColors.primaryHover
            : AppColors.border;

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: OutlinedButton(
          onPressed: onTap,
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textPrimary,
            side: BorderSide(color: borderColor, width: captured || active ? 2 : 1),
            backgroundColor: captured
                ? AppColors.success.withValues(alpha: 0.12)
                : active
                    ? AppColors.primary.withValues(alpha: 0.12)
                    : AppColors.surfaceElevated,
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusControl),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (thumbnail != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: thumbnail,
                  ),
                )
              else
                Icon(
                  captured ? Icons.check_circle : Icons.camera_alt_outlined,
                  color: captured ? AppColors.success : AppColors.primary,
                ),
              const SizedBox(height: 6),
              Text(
                slot.label,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 2),
              Text(
                slot.hint,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 10),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
