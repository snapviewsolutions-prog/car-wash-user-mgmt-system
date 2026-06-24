import { isWhatsAppConfigured, resolveMessagingProvider } from '../src/adapters/messaging/messagingConfig';

describe('messagingConfig', () => {
  const keys = [
    'MESSAGING_PROVIDER',
    'MESSAGING_API_KEY',
    'WHATSAPP_ACCESS_TOKEN',
    'WHATSAPP_PHONE_NUMBER_ID',
  ] as const;
  const saved: Partial<Record<(typeof keys)[number], string | undefined>> = {};

  beforeEach(() => {
    for (const k of keys) {
      saved[k] = process.env[k];
      delete process.env[k];
    }
  });

  afterEach(() => {
    for (const k of keys) {
      if (saved[k] === undefined) delete process.env[k];
      else process.env[k] = saved[k];
    }
  });

  it('treats WhatsApp as unconfigured when provider is whatsapp but creds missing', () => {
    process.env.MESSAGING_PROVIDER = 'whatsapp';
    expect(isWhatsAppConfigured()).toBe(false);
    expect(resolveMessagingProvider()).toBe('mock');
  });

  it('uses whatsapp when provider and creds are set', () => {
    process.env.MESSAGING_PROVIDER = 'whatsapp';
    process.env.WHATSAPP_ACCESS_TOKEN = 'token';
    process.env.WHATSAPP_PHONE_NUMBER_ID = '12345';
    expect(isWhatsAppConfigured()).toBe(true);
    expect(resolveMessagingProvider()).toBe('whatsapp');
  });
});
