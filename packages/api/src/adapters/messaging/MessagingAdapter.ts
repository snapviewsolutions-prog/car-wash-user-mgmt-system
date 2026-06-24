import { AppError } from '../../shared/errors';
import { resolveMessagingProvider, isWhatsAppConfigured, type MessagingProviderMode } from './messagingConfig';

export type MessagingChannel = 'whatsapp' | 'sms';

export interface SendMessageResult {
  providerMessageId: string;
  channel: MessagingChannel;
}

/**
 * WhatsApp Cloud API or Twilio SMS; secrets from env (never logged).
 * WhatsApp and SMS are optional — unset or incomplete config uses mock delivery.
 */
export class MessagingAdapter {
  private maxRetries = 3;

  private resolveChannel(): MessagingChannel {
    const provider = resolveMessagingProvider();
    return provider === 'whatsapp' ? 'whatsapp' : 'sms';
  }

  async sendMessage(phone: string, message: string): Promise<SendMessageResult> {
    const channel = this.resolveChannel();
    let attempts = 0;
    let lastError: Error | null = null;

    while (attempts < this.maxRetries) {
      try {
        attempts++;
        const result = await this.dispatch(channel, phone, message);
        return result;
      } catch (err: unknown) {
        lastError = err instanceof Error ? err : new Error(String(err));
        await new Promise((r) => setTimeout(r, 50 * attempts));
      }
    }

    throw new AppError(
      502,
      'NOTIFICATION_PROVIDER_ERROR',
      `Failed to send notification after ${this.maxRetries} attempts: ${lastError?.message}`,
    );
  }

  private async dispatch(channel: MessagingChannel, phone: string, message: string): Promise<SendMessageResult> {
    if (phone === 'fail-phone') {
      throw new Error('Network timeout');
    }

    const provider = resolveMessagingProvider();
    if (provider === 'mock' || process.env.NODE_ENV === 'test') {
      return { providerMessageId: `mock-${Date.now()}`, channel };
    }

    if (provider === 'whatsapp') {
      const apiKey =
        process.env.WHATSAPP_ACCESS_TOKEN?.trim() || process.env.MESSAGING_API_KEY || '';
      return this.sendWhatsApp(phone, message, apiKey);
    }
    return this.sendTwilioSms(phone, message, process.env.MESSAGING_API_KEY!);
  }

  private async sendWhatsApp(phone: string, message: string, apiKey: string): Promise<SendMessageResult> {
    const phoneNumberId = process.env.WHATSAPP_PHONE_NUMBER_ID;
    if (!phoneNumberId) {
      throw new AppError(500, 'MESSAGING_NOT_CONFIGURED', 'WHATSAPP_PHONE_NUMBER_ID missing.');
    }
    const to = phone.replace(/\D/g, '');
    const res = await fetch(`https://graph.facebook.com/v18.0/${phoneNumberId}/messages`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        messaging_product: 'whatsapp',
        to,
        type: 'text',
        text: { body: message },
      }),
    });
    if (!res.ok) {
      throw new Error(`WhatsApp API HTTP ${res.status}`);
    }
    const data = (await res.json()) as { messages?: { id: string }[] };
    return {
      providerMessageId: data.messages?.[0]?.id ?? `wa-${Date.now()}`,
      channel: 'whatsapp',
    };
  }

  private async sendTwilioSms(phone: string, message: string, apiKey: string): Promise<SendMessageResult> {
    const accountSid = process.env.TWILIO_ACCOUNT_SID;
    const from = process.env.TWILIO_FROM_NUMBER;
    if (!accountSid || !from) {
      throw new AppError(500, 'MESSAGING_NOT_CONFIGURED', 'TWILIO_ACCOUNT_SID / TWILIO_FROM_NUMBER missing.');
    }
    const auth = Buffer.from(`${accountSid}:${apiKey}`).toString('base64');
    const body = new URLSearchParams({
      To: phone.startsWith('+') ? phone : `+91${phone.replace(/\D/g, '')}`,
      From: from,
      Body: message,
    });
    const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${accountSid}/Messages.json`, {
      method: 'POST',
      headers: {
        Authorization: `Basic ${auth}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: body.toString(),
    });
    if (!res.ok) {
      throw new Error(`Twilio HTTP ${res.status}`);
    }
    const data = (await res.json()) as { sid?: string };
    return { providerMessageId: data.sid ?? `tw-${Date.now()}`, channel: 'sms' };
  }
}

export { isWhatsAppConfigured, resolveMessagingProvider, type MessagingProviderMode };
export const messagingAdapterInstance = new MessagingAdapter();
