/** Placeholder phone when customer did not provide a number at entry. */
export const WALKIN_PHONE_SENTINEL = '9000000000';

/** Pickup message for device WhatsApp deep link (wa.me) when Cloud API is unavailable. */
export function buildTreatmentCompleteWhatsAppMessage(plateNumber: string): string {
  return `Hi, Your vehicle ${plateNumber} treatment process is complete and ready for pickup`;
}

/** True when a 10-digit customer phone can receive WhatsApp/SMS notifications. */
export function isNotifyableCustomerPhone(phone: string | undefined | null): boolean {
  const digits = String(phone ?? '').replace(/\D/g, '');
  if (!/^\d{10}$/.test(digits)) return false;
  if (digits === WALKIN_PHONE_SENTINEL || digits === '0000000000') return false;
  return true;
}

/** Opens customer chat in WhatsApp app/web with a pre-filled message (India +91 default). */
export function buildWhatsAppDeepLink(
  phone10: string,
  message: string,
  countryCallingCode = '91',
): string {
  const digits = phone10.replace(/\D/g, '');
  if (!/^\d{10}$/.test(digits)) return '';
  return `https://wa.me/${countryCallingCode}${digits}?text=${encodeURIComponent(message)}`;
}

export function buildTreatmentCompleteWhatsAppLink(
  phone10: string,
  plateNumber: string,
  countryCallingCode = '91',
): string {
  return buildWhatsAppDeepLink(
    phone10,
    buildTreatmentCompleteWhatsAppMessage(plateNumber),
    countryCallingCode,
  );
}
