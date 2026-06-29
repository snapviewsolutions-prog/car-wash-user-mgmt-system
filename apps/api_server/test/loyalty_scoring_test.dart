import 'package:test/test.dart';

import 'package:api_server/patrons/loyalty_scoring.dart';

void main() {
  group('loyalty scoring', () {
    test('frequency boundaries', () {
      expect(scoreFrequency(0), 0);
      expect(scoreFrequency(1), 1);
      expect(scoreFrequency(2), 1);
      expect(scoreFrequency(3), 2);
      expect(scoreFrequency(5), 2);
      expect(scoreFrequency(6), 3);
      expect(scoreFrequency(11), 3);
      expect(scoreFrequency(12), 4);
      expect(scoreFrequency(23), 4);
      expect(scoreFrequency(24), 5);
      expect(scoreFrequency(100), 5);
    });

    test('monetary boundaries in INR', () {
      expect(scoreMonetary(0), 0);
      expect(scoreMonetary(1199), 1);
      expect(scoreMonetary(1200), 2);
      expect(scoreMonetary(3499), 2);
      expect(scoreMonetary(3500), 3);
      expect(scoreMonetary(6999), 3);
      expect(scoreMonetary(7000), 4);
      expect(scoreMonetary(14999), 4);
      expect(scoreMonetary(15000), 5);
    });

    test('weighted score and tier mapping', () {
      expect(weightedScore(5, 5), 5.0);
      expect(scoreToTier(5.0), 'Diamond');
      expect(scoreToTier(4.5), 'Diamond');
      expect(scoreToTier(4.4), 'Platinum');
      expect(scoreToTier(3.6), 'Platinum');
      expect(scoreToTier(3.5), 'Gold');
      expect(scoreToTier(2.6), 'Gold');
      expect(scoreToTier(2.5), 'Silver');
      expect(scoreToTier(1.6), 'Silver');
      expect(scoreToTier(1.5), 'Bronze');
      expect(scoreToTier(0.0), 'Bronze');
    });

    test('fast-track floor applies only when higher', () {
      expect(applyTierFloor('Bronze', 'Gold'), 'Gold');
      expect(applyTierFloor('Platinum', 'Gold'), 'Platinum');
      expect(applyTierFloor('Silver', null), 'Silver');
    });

    test('effective spend subtracts refunds', () {
      expect(
        effectiveSpend(amountPaid: 5000, refundedAmount: 500),
        4500,
      );
      expect(
        effectiveSpend(amountPaid: 100, refundedAmount: 200),
        0,
      );
    });
  });
}
