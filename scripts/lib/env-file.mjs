import { readFileSync, writeFileSync, existsSync } from 'node:fs';

/**
 * Parse KEY=value lines into a map (ignores comments and blanks).
 * @param {string} content
 * @returns {Map<string, string>}
 */
export function parseEnvMap(content) {
  const map = new Map();
  for (const line of content.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) continue;
    const eq = trimmed.indexOf('=');
    if (eq <= 0) continue;
    const key = trimmed.slice(0, eq).trim();
    let value = trimmed.slice(eq + 1).trim();
    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }
    map.set(key, value);
  }
  return map;
}

/**
 * @param {string} filePath
 * @returns {Map<string, string>}
 */
export function loadEnvFile(filePath) {
  if (!existsSync(filePath)) return new Map();
  return parseEnvMap(readFileSync(filePath, 'utf8'));
}

/**
 * @param {string} filePath
 * @param {Map<string, string>} map
 * @param {string} headerComment
 */
export function writeEnvFile(filePath, map, headerComment) {
  const lines = [headerComment, ''];
  for (const [key, value] of map.entries()) {
    if (value === '' || value === undefined) continue;
    const safe =
      /[\s#"'\\]/.test(value) ? `"${value.replace(/\\/g, '\\\\').replace(/"/g, '\\"')}"` : value;
    lines.push(`${key}=${safe}`);
  }
  lines.push('');
  writeFileSync(filePath, lines.join('\n'), 'utf8');
}

/** Merge updates into existing map; empty string deletes key. */
export function applyUpdates(map, updates) {
  for (const [key, value] of Object.entries(updates)) {
    if (value === '' || value === undefined || value === null) {
      map.delete(key);
    } else {
      map.set(key, String(value));
    }
  }
}
