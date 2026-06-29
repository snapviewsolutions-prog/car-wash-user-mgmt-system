#!/usr/bin/env node
/** Print a bcrypt hash for an install code (for DynamoDB installCodeHash). */
const path = require('path');
const bcrypt = require(path.join(__dirname, '..', 'lambda', 'node_modules', 'bcryptjs'));

const code = process.argv[2];
if (!code) {
  console.error('Usage: node scripts/hash-install-code.js <install-code>');
  process.exit(1);
}

console.log(bcrypt.hashSync(code.trim(), 10));
