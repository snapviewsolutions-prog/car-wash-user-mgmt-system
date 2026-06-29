const loyaltyTiers = ['Bronze', 'Silver', 'Gold', 'Platinum', 'Diamond'];

const fastTrackThresholdInr = 5000;
const fastTrackFloorTier = 'Gold';
const fastTrackMonths = 6;

int scoreFrequency(int visits) {
  if (visits >= 24) return 5;
  if (visits >= 12) return 4;
  if (visits >= 6) return 3;
  if (visits >= 3) return 2;
  if (visits >= 1) return 1;
  return 0;
}

int scoreMonetary(num spend) {
  final value = spend.toDouble();
  if (value >= 15000) return 5;
  if (value >= 7000) return 4;
  if (value >= 3500) return 3;
  if (value >= 1200) return 2;
  if (value > 0) return 1;
  return 0;
}

double weightedScore(int frequencyPoints, int monetaryPoints) {
  return frequencyPoints * 0.4 + monetaryPoints * 0.6;
}

String scoreToTier(double weighted) {
  if (weighted >= 4.5) return 'Diamond';
  if (weighted >= 3.6) return 'Platinum';
  if (weighted >= 2.6) return 'Gold';
  if (weighted >= 1.6) return 'Silver';
  return 'Bronze';
}

int tierRank(String tier) {
  switch (tier) {
    case 'Diamond':
      return 5;
    case 'Platinum':
      return 4;
    case 'Gold':
      return 3;
    case 'Silver':
      return 2;
    default:
      return 1;
  }
}

String applyTierFloor(String calculatedTier, String? floorTier) {
  if (floorTier == null) {
    return calculatedTier;
  }
  return tierRank(floorTier) > tierRank(calculatedTier)
      ? floorTier
      : calculatedTier;
}

num effectiveSpend({required num? amountPaid, required num? refundedAmount}) {
  final paid = amountPaid ?? 0;
  final refunded = refundedAmount ?? 0;
  final net = paid - refunded;
  return net < 0 ? 0 : net;
}
