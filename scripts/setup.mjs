#!/usr/bin/env node
/**
 * First-time (or clean) developer machine setup for the carwash monorepo.
 * Run from repo root: npm run setup
 */
import { spawnSync } from 'node:child_process';
import { copyFileSync, existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { runEnvWizard } from './lib/env-wizard.mjs';

const __dirname = dirname(fileURLToPath(import.meta.url));
const ROOT = join(__dirname, '..');

const MIN_NODE_MAJOR = 20;
const MIN_NPM_MAJOR = 10;

function log(msg) {
  console.log(`[setup] ${msg}`);
}

function fail(msg, code = 1) {
  console.error(`[setup] ERROR: ${msg}`);
  process.exit(code);
}

function parseMajor(version) {
  const m = /^v?(\d+)/.exec(String(version).trim());
  return m ? Number(m[1]) : 0;
}

function run(cmd, args, opts = {}) {
  log(`> ${cmd} ${args.join(' ')}`);
  const result = spawnSync(cmd, args, {
    cwd: ROOT,
    stdio: 'inherit',
    shell: process.platform === 'win32',
    ...opts,
  });
  if (result.status !== 0) {
    fail(`Command failed: ${cmd} ${args.join(' ')}`, result.status ?? 1);
  }
}

/**
 * @returns {boolean} true if a new file was created from the example
 */
function copyEnvIfMissing(relDir, exampleName = '.env.example', targetName = '.env') {
  const dir = join(ROOT, relDir);
  const example = join(dir, exampleName);
  const target = join(dir, targetName);
  if (!existsSync(example)) {
    log(`Skip env: no ${relDir}/${exampleName}`);
    return false;
  }
  if (existsSync(target)) {
    log(`Keep existing ${relDir}/${targetName}`);
    return false;
  }
  copyFileSync(example, target);
  log(`Created ${relDir}/${targetName} from ${exampleName}`);
  return true;
}

function checkTool(name, versionArgs, minMajor) {
  const which = process.platform === 'win32' ? 'where' : 'which';
  const found = spawnSync(which, [name], { encoding: 'utf8', shell: true });
  if (found.status !== 0) {
    fail(`${name} not found on PATH. Install Node.js >= ${MIN_NODE_MAJOR} from https://nodejs.org/`);
  }

  const ver = spawnSync(name, versionArgs, { encoding: 'utf8', shell: true });
  if (ver.status !== 0) {
    fail(`Could not read ${name} version`);
  }
  const major = parseMajor((ver.stdout || ver.stderr || '').split('\n')[0]);
  if (major < minMajor) {
    fail(`${name} ${major}.x detected; require >= ${minMajor}.x`);
  }
  log(`${name} OK (${(ver.stdout || '').trim()})`);
}

log('Car Wash Platform — developer setup');
log(`Root: ${ROOT}`);

checkTool('node', ['--version'], MIN_NODE_MAJOR);
checkTool('npm', ['--version'], MIN_NPM_MAJOR);

run('npm', ['install']);

log('Building workspace libraries (shared, design-tokens)…');
run('npm', ['run', 'build', '-w', '@carwash/shared']);
run('npm', ['run', 'build', '-w', '@carwash/design-tokens']);

const createdApiEnv = copyEnvIfMissing('packages/api');
void createdApiEnv;
copyEnvIfMissing('packages/mobile');

if (process.env.CARWASH_SKIP_CONFIGURE !== '1') {
  try {
    await runEnvWizard({ rootDir: ROOT, skipIntro: false });
  } catch (err) {
    console.error('[setup] Environment wizard failed:', err);
    process.exit(1);
  }
}

log('');
log('Setup complete.');
log('');
log('Next steps:');
log('  1. Review packages/api/.env (re-run: npm run configure)');
log('  2. packages/mobile/.env — tenant discovery; configure refreshes client .env headers');
log('  3. Start services (separate terminals):');
log('       npm run api:dev   (AI image jobs run in-process with the API)');
log('       npm run web:dev');
log('       npm run mobile:dev');
log('  4. Optional: npm run typecheck');
log('');
log('See docs/installation/README.md for full install guide (required vs optional).');
log('See docs/MONOREPO.md for workspace commands.');
