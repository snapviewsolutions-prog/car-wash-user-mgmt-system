const { SSMClient, GetParameterCommand } = require('@aws-sdk/client-ssm');

let cachedJwtSecret;

async function getJwtSecret() {
  if (cachedJwtSecret) {
    return cachedJwtSecret;
  }
  if (process.env.JWT_SECRET) {
    cachedJwtSecret = process.env.JWT_SECRET;
    return cachedJwtSecret;
  }
  const path = process.env.JWT_SECRET_SSM_PATH;
  if (!path) {
    cachedJwtSecret = 'dev-only-secret';
    return cachedJwtSecret;
  }
  const result = await new SSMClient({}).send(
    new GetParameterCommand({ Name: path, WithDecryption: true }),
  );
  cachedJwtSecret = result.Parameter.Value;
  return cachedJwtSecret;
}

module.exports = { getJwtSecret };
