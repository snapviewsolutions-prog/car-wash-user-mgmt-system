import { createInterface } from 'node:readline/promises';
import { stdin as input, stdout as output } from 'node:process';
import { existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { randomBytes } from 'node:crypto';
import { loadEnvFile, writeEnvFile, applyUpdates } from './env-file.mjs';

const API_HEADER = `# Generated / updated by npm run setup or npm run configure
# NEVER commit this file to git.
`;

const MOBILE_HEADER = `# Generated / updated by npm run setup or npm run configure
# Mobile — runtime discovery (tenant resolve, optional keys below).
`;

function randomSecret(bytes = 32) {
  return randomBytes(bytes).toString('base64');
}

/**
 * @param {import('node:readline/promises').Interface} rl
 * @param {string} question
 * @param {boolean} [defaultYes=false]
 */
async function askYesNo(rl, question, defaultYes = false) {
  const hint = defaultYes ? 'Y/n' : 'y/N';
  const raw = (await rl.question(`${question} [${hint}]: `)).trim().toLowerCase();
  if (!raw) return defaultYes;
  return raw === 'y' || raw === 'yes';
}

/**
 * @param {import('node:readline/promises').Interface} rl
 * @param {string} label
 * @param {string} [current]
 */
async function askValue(rl, label, current = '') {
  const hint = current && !current.includes('change-me') ? ` (current: ${current.slice(0, 8)}…)` : '';
  const raw = (await rl.question(`  ${label}${hint}: `)).trim();
  return raw || current;
}

/**
 * @param {{ rootDir: string; skipIntro?: boolean }} opts
 */
export async function runEnvWizard(opts) {
  const { rootDir, skipIntro = false } = opts;
  const apiPath = join(rootDir, 'packages/api/.env');
  const mobilePath = join(rootDir, 'packages/mobile/.env');
  const examplePath = join(rootDir, 'packages/api/.env.example');

  const rl = createInterface({ input, output });

  try {
    if (!skipIntro) {
      console.log('');
      console.log('=== Car Wash — environment configuration ===');
      console.log('');
    }

    const run = skipIntro ? true : await askYesNo(rl, 'Configure messaging and secrets now?', true);
    if (!run) {
      log('Skipped interactive configuration. Edit packages/api/.env manually.');
      return;
    }

    const apiMap = existsSync(apiPath)
      ? loadEnvFile(apiPath)
      : existsSync(examplePath)
        ? loadEnvFile(examplePath)
        : new Map();

    // --- Core secrets (only if missing or placeholder) ---
    console.log('');
    console.log('--- API secrets (required for startup) ---');

    const jwt = apiMap.get('JWT_SECRET') ?? '';
    if (!jwt || jwt.includes('change-me')) {
      const gen = await askYesNo(rl, 'Generate random JWT_SECRET and JWT_REFRESH_SECRET?', true);
      if (gen) {
        applyUpdates(apiMap, {
          JWT_SECRET: randomSecret(),
          JWT_REFRESH_SECRET: randomSecret(),
        });
        log('Generated JWT secrets.');
      } else {
        applyUpdates(apiMap, {
          JWT_SECRET: await askValue(rl, 'JWT_SECRET', jwt),
          JWT_REFRESH_SECRET: await askValue(
            rl,
            'JWT_REFRESH_SECRET',
            apiMap.get('JWT_REFRESH_SECRET') ?? '',
          ),
        });
      }
    }

    log('Plate Recognizer and Hugging Face are optional (stubs used by default). Set tenant flags in DynamoDB to enable analysis later.');

    // --- Messaging platforms ---
    console.log('');
    console.log('--- Messaging (optional) — check each platform to enable ---');
    console.log('Leave disabled to use mock mode (notifications logged only).');
    console.log('');

    const enableWhatsApp = await askYesNo(rl, '[ ] Enable WhatsApp Cloud API (automated pickup messages)?', false);
    let whatsAppToken = '';
    let whatsAppPhoneId = '';
    if (enableWhatsApp) {
      whatsAppToken = await askValue(
        rl,
        'WhatsApp access token → MESSAGING_API_KEY',
        apiMap.get('MESSAGING_API_KEY') ?? '',
      );
      whatsAppPhoneId = await askValue(
        rl,
        'WhatsApp Phone number ID → WHATSAPP_PHONE_NUMBER_ID',
        apiMap.get('WHATSAPP_PHONE_NUMBER_ID') ?? '',
      );
    }

    const enableSms = await askYesNo(rl, '[ ] Enable Twilio SMS?', false);
    let twilioSid = '';
    let twilioToken = '';
    let twilioFrom = '';
    if (enableSms) {
      twilioSid = await askValue(rl, 'Twilio Account SID', apiMap.get('TWILIO_ACCOUNT_SID') ?? '');
      twilioToken = await askValue(
        rl,
        'Twilio Auth Token → MESSAGING_API_KEY',
        enableWhatsApp ? '' : (apiMap.get('MESSAGING_API_KEY') ?? ''),
      );
      twilioFrom = await askValue(rl, 'Twilio From number', apiMap.get('TWILIO_FROM_NUMBER') ?? '');
    }

    const messagingUpdates = {
      MESSAGING_PROVIDER: 'mock',
      MESSAGING_API_KEY: '',
      WHATSAPP_ACCESS_TOKEN: '',
      WHATSAPP_PHONE_NUMBER_ID: '',
      TWILIO_ACCOUNT_SID: '',
      TWILIO_FROM_NUMBER: '',
    };

    if (enableWhatsApp) {
      messagingUpdates.WHATSAPP_ACCESS_TOKEN = whatsAppToken;
      messagingUpdates.WHATSAPP_PHONE_NUMBER_ID = whatsAppPhoneId;
    }

    if (enableSms) {
      messagingUpdates.TWILIO_ACCOUNT_SID = twilioSid;
      messagingUpdates.TWILIO_FROM_NUMBER = twilioFrom;
      messagingUpdates.MESSAGING_API_KEY = twilioToken;
    }

    if (enableWhatsApp && enableSms) {
      console.log('');
      const primary = (
        await rl.question('Primary API notification channel (1=WhatsApp, 2=SMS) [1]: ')
      ).trim();
      messagingUpdates.MESSAGING_PROVIDER = primary === '2' ? 'sms' : 'whatsapp';
      log('Both platforms saved. API automated notify uses primary; switch MESSAGING_PROVIDER to change.');
    } else if (enableWhatsApp) {
      messagingUpdates.MESSAGING_PROVIDER = 'whatsapp';
      if (!messagingUpdates.MESSAGING_API_KEY) {
        messagingUpdates.MESSAGING_API_KEY = whatsAppToken;
      }
    } else if (enableSms) {
      messagingUpdates.MESSAGING_PROVIDER = 'sms';
    }

    if (!enableWhatsApp && !enableSms) {
      applyUpdates(apiMap, messagingUpdates);
      log('Messaging: mock (no live delivery).');
    } else {
      applyUpdates(apiMap, messagingUpdates);
      log(`Messaging: ${messagingUpdates.MESSAGING_PROVIDER} configured.`);
    }

    // Defaults for dev
    if (!apiMap.get('NODE_ENV')) applyUpdates(apiMap, { NODE_ENV: 'development' });
    if (!apiMap.get('PORT')) applyUpdates(apiMap, { PORT: '3000' });
    if (!apiMap.get('AWS_REGION')) applyUpdates(apiMap, { AWS_REGION: 'ap-south-1' });

    writeEnvFile(apiPath, apiMap, API_HEADER);
    log(`Wrote ${apiPath}`);

    // --- Mobile / web .env (strip legacy WhatsApp UI flags; wa.me uses GET /api/v1/messaging/capabilities) ---
    console.log('');
    console.log('--- Client apps ---');
    log(
      'Queue WhatsApp (wa.me) is automatic when Cloud API is off and customer phone is on file — no EXPO_PUBLIC / VITE flags.',
    );

    const mobileMap = existsSync(mobilePath) ? loadEnvFile(mobilePath) : new Map();
    applyUpdates(mobileMap, { EXPO_PUBLIC_WHATSAPP_ENABLED: '' });
    writeEnvFile(mobilePath, mobileMap, MOBILE_HEADER);
    log(`Wrote ${mobilePath}`);

    const webPath = join(rootDir, 'packages/web/.env');
    const webMap = existsSync(webPath) ? loadEnvFile(webPath) : new Map();
    applyUpdates(webMap, { VITE_WHATSAPP_ENABLED: '' });
    writeEnvFile(webPath, webMap, `# Generated by npm run configure\n`);
    log(`Wrote ${webPath}`);

    console.log('');
    log('Done. Start the API with: npm run api:dev');
  } finally {
    rl.close();
  }
}

function log(msg) {
  console.log(`[configure] ${msg}`);
}
