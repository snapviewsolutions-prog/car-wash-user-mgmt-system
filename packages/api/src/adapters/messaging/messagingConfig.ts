export type MessagingProviderMode = 'mock' | 'whatsapp' | 'sms';

/** True when WhatsApp Cloud API env is complete and provider is set to whatsapp. */
export function isWhatsAppConfigured(): boolean {
  if ((process.env.MESSAGING_PROVIDER || 'mock').toLowerCase() !== 'whatsapp') {
    return false;
  }
  const token =
    process.env.WHATSAPP_ACCESS_TOKEN?.trim() || process.env.MESSAGING_API_KEY?.trim();
  return Boolean(token && process.env.WHATSAPP_PHONE_NUMBER_ID?.trim());
}

export function isSmsConfigured(): boolean {
  if ((process.env.MESSAGING_PROVIDER || 'mock').toLowerCase() !== 'sms') {
    return false;
  }
  return Boolean(
    process.env.MESSAGING_API_KEY?.trim() &&
      process.env.TWILIO_ACCOUNT_SID?.trim() &&
      process.env.TWILIO_FROM_NUMBER?.trim(),
  );
}

/** Active provider after optional fallbacks (missing WhatsApp/SMS creds → mock). */
export function resolveMessagingProvider(): MessagingProviderMode {
  const requested = (process.env.MESSAGING_PROVIDER || 'mock').toLowerCase();
  if (requested === 'whatsapp') {
    return isWhatsAppConfigured() ? 'whatsapp' : 'mock';
  }
  if (requested === 'sms') {
    return isSmsConfigured() ? 'sms' : 'mock';
  }
  return 'mock';
}
