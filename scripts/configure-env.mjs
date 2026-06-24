#!/usr/bin/env node
/**
 * Interactive .env configuration (API secrets, messaging providers).
 * Run from repo root: npm run configure
 */
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { runEnvWizard } from './lib/env-wizard.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');

await runEnvWizard({ rootDir: ROOT });
