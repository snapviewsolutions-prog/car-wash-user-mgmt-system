import 'package:flutter/material.dart';

const loyaltyTierColors = <String, Color>{
  'Diamond': Color(0xFF5CE1E6),
  'Platinum': Color(0xFFB8B8D1),
  'Gold': Color(0xFFFFD700),
  'Silver': Color(0xFFC0C0C0),
  'Bronze': Color(0xFFCD7F32),
};

class LoyaltyTierBadge extends StatelessWidget {
  const LoyaltyTierBadge({
    required this.tier,
    super.key,
    this.compact = false,
  });

  final String tier;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = loyaltyTierColors[tier] ?? loyaltyTierColors['Bronze']!;
    final label = compact && tier.isNotEmpty ? tier[0] : tier;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
