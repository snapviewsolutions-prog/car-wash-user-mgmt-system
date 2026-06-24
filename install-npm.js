/**
 * Downloads and installs npm using Node's built-in https module.
 * This bootstraps npm in environments where only node.exe is available.
 */
const https = require('https');
const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');

const npmInstallDir = 'C:\\Users\\sreer\\AppData\\Roaming\\npm-bootstrap';
const npmCliPath = path.join(npmInstallDir, 'npm-cli.js');

// Check if already bootstrapped
if (fs.existsSync(npmCliPath)) {
  console.log('npm already bootstrapped at:', npmCliPath);
  process.exit(0);
}

// Download npm from registry
const npmVersion = '10.8.2';
const tarballUrl = `https://registry.npmjs.org/npm/-/npm-${npmVersion}.tgz`;

console.log('Downloading npm', npmVersion, '...');

// Use node's https to download
const download = (url, dest) => new Promise((resolve, reject) => {
  const file = fs.createWriteStream(dest);
  https.get(url, (response) => {
    if (response.statusCode === 302 || response.statusCode === 301) {
      file.close();
      fs.unlinkSync(dest);
      download(response.headers.location, dest).then(resolve).catch(reject);
      return;
    }
    response.pipe(file);
    file.on('finish', () => { file.close(); resolve(); });
  }).on('error', (err) => {
    fs.unlinkSync(dest);
    reject(err);
  });
});

const tmpTarball = path.join(require('os').tmpdir(), 'npm.tgz');

download(tarballUrl, tmpTarball)
  .then(() => {
    console.log('Downloaded to:', tmpTarball);
    // Extract using tar (available on Windows 10+)
    fs.mkdirSync(npmInstallDir, { recursive: true });
    execSync(`tar -xzf "${tmpTarball}" -C "${npmInstallDir}" --strip-components=1`);
    console.log('Extracted npm to:', npmInstallDir);
    console.log('npm-cli.js path:', npmCliPath);
    fs.unlinkSync(tmpTarball);
    console.log('Done! Run with: node', npmCliPath);
  })
  .catch(err => {
    console.error('Failed:', err.message);
    process.exit(1);
  });
