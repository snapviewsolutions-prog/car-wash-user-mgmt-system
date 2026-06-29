const { SSMClient, GetParameterCommand } = require('@aws-sdk/client-ssm');
const jwt = require('jsonwebtoken');

const ssm = new SSMClient({});
let cachedSecrets;

async function loadSecrets() {
  if (cachedSecrets) return cachedSecrets;
  const path = process.env.JWT_SECRET_SSM_PATH;
  if (process.env.JWT_SECRET) {
    cachedSecrets = {
      jwtSecret: process.env.JWT_SECRET,
      refreshSecret: process.env.JWT_REFRESH_SECRET || `${process.env.JWT_SECRET}_refresh`,
    };
    return cachedSecrets;
  }
  const result = await ssm.send(
    new GetParameterCommand({ Name: path, WithDecryption: true }),
  );
  const jwtSecret = result.Parameter.Value;
  cachedSecrets = {
    jwtSecret,
    refreshSecret: process.env.JWT_REFRESH_SECRET || `${jwtSecret}_refresh`,
  };
  return cachedSecrets;
}

async function signAccessToken(claims) {
  const { jwtSecret } = await loadSecrets();
  const ttl = Number(process.env.JWT_ACCESS_TTL_SECONDS || 86400);
  return jwt.sign(claims, jwtSecret, { algorithm: 'HS256', expiresIn: ttl });
}

async function signRefreshToken(userId) {
  const { refreshSecret } = await loadSecrets();
  const ttl = Number(process.env.JWT_REFRESH_TTL_SECONDS || 2592000);
  return jwt.sign({ userId }, refreshSecret, { algorithm: 'HS256', expiresIn: ttl });
}

async function verifyAccessToken(token) {
  const { jwtSecret } = await loadSecrets();
  return jwt.verify(token, jwtSecret, { algorithms: ['HS256'] });
}

async function verifyRefreshToken(token) {
  const { refreshSecret } = await loadSecrets();
  return jwt.verify(token, refreshSecret, { algorithms: ['HS256'] });
}

async function signEnrollmentToken(payload) {
  const { jwtSecret } = await loadSecrets();
  return jwt.sign(payload, jwtSecret, { algorithm: 'HS256', expiresIn: '24h' });
}

module.exports = {
  loadSecrets,
  signAccessToken,
  signRefreshToken,
  verifyAccessToken,
  verifyRefreshToken,
  signEnrollmentToken,
};
