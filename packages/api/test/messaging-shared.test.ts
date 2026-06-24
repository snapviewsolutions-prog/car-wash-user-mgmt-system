import {
  buildTreatmentCompleteWhatsAppLink,
  buildTreatmentCompleteWhatsAppMessage,
  isNotifyableCustomerPhone,
  WALKIN_PHONE_SENTINEL,
} from '@carwash/shared';

describe('@carwash/shared messaging helpers', () => {
  it('builds treatment-complete message with plate', () => {
    expect(buildTreatmentCompleteWhatsAppMessage('KA-03-MY-4123')).toBe(
      'Hi, Your vehicle KA-03-MY-4123 treatment process is complete and ready for pickup',
    );
  });

  it('builds wa.me link', () => {
    const url = buildTreatmentCompleteWhatsAppLink('9876543210', 'KA-03-MY-4123');
    expect(url).toMatch(/^https:\/\/wa\.me\/919876543210\?text=/);
  });

  it('rejects walk-in phone', () => {
    expect(isNotifyableCustomerPhone(WALKIN_PHONE_SENTINEL)).toBe(false);
  });
});
