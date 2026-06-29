const { DynamoDBClient, DescribeTableCommand } = require('@aws-sdk/client-dynamodb');
const {
  ok,
  created,
  noContent,
  err,
  parseBody,
  handleError,
  pathParam,
  queryParam,
  requestPath,
  HttpError,
} = require('./shared/http');
const { authenticate, requireRoles } = require('./shared/auth');
const authService = require('./services/authService');
const enterpriseService = require('./services/enterpriseService');
const centersService = require('./services/centersService');
const usersService = require('./services/usersService');
const vehiclesService = require('./services/vehiclesService');
const jobsService = require('./services/jobsService');
const patronsService = require('./services/patronsService');
const imagesService = require('./services/imagesService');
const analyticsService = require('./services/analyticsService');

const ddb = new DynamoDBClient({});
const enterpriseId = () => process.env.ENTERPRISE_ID;

function matchRoute(method, path) {
  const routes = [
    { method: 'GET', pattern: /^\/health$/, handler: health },
    { method: 'POST', pattern: /^\/auth\/login$/, handler: login },
    { method: 'POST', pattern: /^\/auth\/refresh$/, handler: refresh },
    { method: 'GET', pattern: /^\/auth\/me$/, handler: me, auth: true },
    {
      method: 'GET',
      pattern: /^\/enterprise\/([^/]+)\/bootstrap$/,
      handler: bootstrap,
    },
    {
      method: 'POST',
      pattern: /^\/enterprise\/analytics-settings$/,
      handler: analyticsSettings,
      auth: true,
      roles: ['OWNER'],
    },
    {
      method: 'POST',
      pattern: /^\/enterprise\/device-enrollment$/,
      handler: deviceEnrollment,
      auth: true,
      roles: ['OWNER'],
    },
    { method: 'GET', pattern: /^\/centers$/, handler: listCenters, auth: true },
    { method: 'POST', pattern: /^\/centers$/, handler: createCenter, auth: true, roles: ['OWNER'] },
    { method: 'GET', pattern: /^\/centers\/([^/]+)$/, handler: getCenter, auth: true },
    { method: 'PUT', pattern: /^\/centers\/([^/]+)$/, handler: updateCenter, auth: true, roles: ['OWNER'] },
    { method: 'DELETE', pattern: /^\/centers\/([^/]+)$/, handler: deleteCenter, auth: true, roles: ['OWNER'] },
    { method: 'GET', pattern: /^\/centers\/([^/]+)\/bays$/, handler: listBays, auth: true },
    { method: 'POST', pattern: /^\/centers\/([^/]+)\/bays$/, handler: createBay, auth: true, roles: ['OWNER'] },
    { method: 'GET', pattern: /^\/centers\/([^/]+)\/bays\/([^/]+)$/, handler: getBay, auth: true },
    { method: 'PUT', pattern: /^\/centers\/([^/]+)\/bays\/([^/]+)$/, handler: updateBay, auth: true, roles: ['OWNER'] },
    { method: 'DELETE', pattern: /^\/centers\/([^/]+)\/bays\/([^/]+)$/, handler: deleteBay, auth: true, roles: ['OWNER'] },
    { method: 'GET', pattern: /^\/centers\/([^/]+)\/service-prices$/, handler: listServicePrices, auth: true },
    { method: 'PUT', pattern: /^\/centers\/([^/]+)\/service-prices$/, handler: replaceServicePrices, auth: true, roles: ['OWNER'] },
    { method: 'GET', pattern: /^\/users\/me$/, handler: usersMe, auth: true },
    { method: 'GET', pattern: /^\/users$/, handler: listUsers, auth: true, roles: ['OWNER'] },
    { method: 'POST', pattern: /^\/users$/, handler: createUser, auth: true, roles: ['OWNER'] },
    { method: 'GET', pattern: /^\/users\/([^/]+)$/, handler: getUser, auth: true, roles: ['OWNER'] },
    { method: 'PUT', pattern: /^\/users\/([^/]+)$/, handler: updateUser, auth: true, roles: ['OWNER'] },
    { method: 'DELETE', pattern: /^\/users\/([^/]+)$/, handler: deleteUser, auth: true, roles: ['OWNER'] },
    { method: 'GET', pattern: /^\/vehicles$/, handler: listVehicles, auth: true },
    { method: 'GET', pattern: /^\/vehicles\/lookup$/, handler: lookupVehicle, auth: true },
    { method: 'POST', pattern: /^\/vehicles$/, handler: createVehicle, auth: true },
    { method: 'GET', pattern: /^\/vehicles\/([^/]+)$/, handler: getVehicle, auth: true },
    { method: 'PUT', pattern: /^\/vehicles\/([^/]+)$/, handler: updateVehicle, auth: true },
    { method: 'DELETE', pattern: /^\/vehicles\/([^/]+)$/, handler: deleteVehicle, auth: true },
    { method: 'GET', pattern: /^\/vehicles\/([^/]+)\/images$/, handler: vehicleImages, auth: true },
    { method: 'GET', pattern: /^\/jobs\/queue$/, handler: jobQueue, auth: true },
    { method: 'GET', pattern: /^\/jobs$/, handler: listJobs, auth: true },
    { method: 'POST', pattern: /^\/jobs$/, handler: createJob, auth: true },
    { method: 'GET', pattern: /^\/jobs\/([^/]+)$/, handler: getJob, auth: true },
    { method: 'PATCH', pattern: /^\/jobs\/([^/]+)$/, handler: patchJob, auth: true },
    { method: 'GET', pattern: /^\/jobs\/([^/]+)\/images\/([^/]+)\/download-url$/, handler: downloadUrl, auth: true },
    { method: 'POST', pattern: /^\/jobs\/([^/]+)\/images\/presign$/, handler: presignImage, auth: true },
    { method: 'POST', pattern: /^\/jobs\/([^/]+)\/images\/([^/]+)\/complete$/, handler: completeImage, auth: true },
    { method: 'GET', pattern: /^\/jobs\/([^/]+)\/images\/([^/]+)$/, handler: getImage, auth: true },
    { method: 'GET', pattern: /^\/jobs\/([^/]+)\/images$/, handler: listJobImages, auth: true },
    { method: 'POST', pattern: /^\/jobs\/([^/]+)\/images$/, handler: uploadImage, auth: true },
    { method: 'GET', pattern: /^\/patrons$/, handler: listPatrons, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
    { method: 'GET', pattern: /^\/patrons\/resolve-phone$/, handler: resolvePhone, auth: true },
    { method: 'GET', pattern: /^\/patrons\/lookup-plate$/, handler: lookupPlate, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
    { method: 'GET', pattern: /^\/patrons\/([^/]+)$/, handler: getPatron, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
    { method: 'GET', pattern: /^\/patrons\/([^/]+)\/vehicles$/, handler: patronVehicles, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
    { method: 'POST', pattern: /^\/patrons\/([^/]+)\/secondary-phones$/, handler: addSecondaryPhone, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
    { method: 'DELETE', pattern: /^\/patrons\/([^/]+)\/secondary-phones\/([^/]+)$/, handler: removeSecondaryPhone, auth: true, roles: ['OWNER'] },
    { method: 'PATCH', pattern: /^\/patrons\/([^/]+)\/primary-phone$/, handler: updatePrimaryPhone, auth: true, roles: ['OWNER'] },
    { method: 'GET', pattern: /^\/analytics\/status$/, handler: analyticsStatus, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
    { method: 'POST', pattern: /^\/analytics\/query$/, handler: analyticsQuery, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
    { method: 'POST', pattern: /^\/analytics\/daily-summary$/, handler: analyticsDailySummary, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
    { method: 'POST', pattern: /^\/analytics\/export$/, handler: analyticsExport, auth: false },
    { method: 'POST', pattern: /^\/retention\/purge$/, handler: retentionPurge, auth: true, roles: ['OWNER', 'SUPERVISOR'] },
  ];

  for (const route of routes) {
    if (route.method !== method) continue;
    const m = path.match(route.pattern);
    if (m) return { route, params: m.slice(1) };
  }
  return null;
}

async function health() {
  try {
    await ddb.send(
      new DescribeTableCommand({ TableName: process.env.OPS_TABLE_NAME }),
    );
    return ok({ status: 'ok', runtime: 'serverless', database: 'connected' });
  } catch {
    return ok({ status: 'ok', runtime: 'serverless', database: 'degraded' });
  }
}

async function login(_e, body) {
  return ok(await authService.login(body));
}

async function refresh(_e, body) {
  return ok(await authService.refresh(body));
}

async function me(_e, _b, auth) {
  return ok(await authService.me(auth));
}

async function bootstrap(_e, _b, _a, params) {
  const id = decodeURIComponent(params[0]);
  const result = await enterpriseService.bootstrap(id);
  return ok(result.data, {
    'X-Cache': result.cacheHit ? 'HIT' : 'MISS',
    'X-Cache-Expires-At': result.expiresAt,
  });
}

async function analyticsSettings(_e, body, auth) {
  const settings = await enterpriseService.updateAnalyticsSettings(
    auth.enterpriseId,
    body,
  );
  return ok({ analyticsSettings: settings });
}

async function deviceEnrollment(event, _b, auth) {
  const apiBaseUrl =
    process.env.TENANT_API_URL ||
    `https://${event.requestContext?.domainName}${event.requestContext?.stage ? `/${event.requestContext.stage}` : ''}`;
  return ok(
    await enterpriseService.deviceEnrollment(auth.enterpriseId, apiBaseUrl),
  );
}

async function listCenters(_e, _b, auth) {
  return ok(await centersService.listCenters(auth.enterpriseId));
}

async function createCenter(_e, body, auth) {
  return created(await centersService.createCenter(auth.enterpriseId, body));
}

async function getCenter(_e, _b, auth, params) {
  return ok(await centersService.getCenter(auth.enterpriseId, params[0]));
}

async function updateCenter(_e, body, auth, params) {
  return ok(await centersService.updateCenter(auth.enterpriseId, params[0], body));
}

async function deleteCenter(_e, _b, auth, params) {
  await centersService.deleteCenter(auth.enterpriseId, params[0]);
  return noContent();
}

async function listBays(_e, _b, auth, params) {
  return ok(await centersService.listBays(auth.enterpriseId, params[0]));
}

async function createBay(_e, body, auth, params) {
  return created(
    await centersService.createBay(auth.enterpriseId, params[0], body),
  );
}

async function getBay(_e, _b, auth, params) {
  const bays = await centersService.listBays(auth.enterpriseId, params[0]);
  const bay = bays.find((b) => b.bayId === params[1]);
  if (!bay) throw new HttpError(404, 'Bay not found');
  return ok(bay);
}

async function updateBay(_e, body, auth, params) {
  return ok(
    await centersService.updateBay(auth.enterpriseId, params[0], params[1], body),
  );
}

async function deleteBay(_e, _b, auth, params) {
  await centersService.deleteBay(auth.enterpriseId, params[0], params[1]);
  return noContent();
}

async function listServicePrices(_e, _b, auth, params) {
  return ok(await centersService.listServicePrices(auth.enterpriseId, params[0]));
}

async function replaceServicePrices(_e, body, auth, params) {
  return ok(
    await centersService.replaceServicePrices(auth.enterpriseId, params[0], body),
  );
}

async function usersMe(_e, _b, auth) {
  return ok(await usersService.getUserById(auth.enterpriseId, auth.userId));
}

async function listUsers(_e, _b, auth) {
  return ok(await usersService.listUsers(auth.enterpriseId));
}

async function createUser(_e, body, auth) {
  return created(await usersService.createUser(auth.enterpriseId, body));
}

async function getUser(_e, _b, auth, params) {
  return ok(await usersService.getUserById(auth.enterpriseId, params[0]));
}

async function updateUser(_e, body, auth, params) {
  return ok(
    await usersService.updateUser(auth.enterpriseId, params[0], body, auth),
  );
}

async function deleteUser(_e, _b, auth, params) {
  await usersService.deleteUser(auth.enterpriseId, params[0], auth);
  return noContent();
}

async function listVehicles(event, _b, auth) {
  return ok(
    await vehiclesService.listVehicles(auth.enterpriseId, {
      registrationNumber: queryParam(event, 'registrationNumber'),
      centerId: queryParam(event, 'centerId'),
    }),
  );
}

async function lookupVehicle(event, _b, auth) {
  const plate = queryParam(event, 'registrationNumber');
  if (!plate) throw new HttpError(400, 'registrationNumber is required');
  const result = await vehiclesService.lookupVehicle(auth.enterpriseId, plate);
  return ok(result);
}

async function createVehicle(_e, body, auth) {
  return created(await vehiclesService.createVehicle(auth.enterpriseId, body));
}

async function getVehicle(_e, _b, auth, params) {
  return ok(await vehiclesService.getVehicle(auth.enterpriseId, params[0]));
}

async function updateVehicle(_e, body, auth, params) {
  return ok(
    await vehiclesService.updateVehicle(auth.enterpriseId, params[0], body),
  );
}

async function deleteVehicle(_e, _b, auth, params) {
  await vehiclesService.deleteVehicle(auth.enterpriseId, params[0]);
  return noContent();
}

async function vehicleImages(event, _b, auth, params) {
  const limit = Number(queryParam(event, 'limit') || 20);
  return ok(
    await vehiclesService.listVehicleImages(auth.enterpriseId, params[0], limit),
  );
}

async function jobQueue(event, _b, auth) {
  const centerId = queryParam(event, 'centerId');
  if (!centerId) throw new HttpError(400, 'centerId is required');
  return ok(await jobsService.liveQueue(auth.enterpriseId, centerId));
}

async function listJobs(event, _b, auth) {
  return ok(
    await jobsService.listJobs(auth.enterpriseId, {
      centerId: queryParam(event, 'centerId'),
      status: queryParam(event, 'status'),
      vehicleId: queryParam(event, 'vehicleId'),
    }),
  );
}

async function createJob(_e, body, auth) {
  return created(await jobsService.createJob(auth.enterpriseId, body, auth));
}

async function getJob(_e, _b, auth, params) {
  return ok(await jobsService.getJob(auth.enterpriseId, params[0]));
}

async function patchJob(_e, body, auth, params) {
  return ok(await jobsService.patchJob(auth.enterpriseId, params[0], body));
}

async function listJobImages(_e, _b, auth, params) {
  return ok(await imagesService.listJobImages(auth.enterpriseId, params[0]));
}

async function uploadImage(_e, body, auth, params) {
  return created(
    await imagesService.uploadBase64(auth.enterpriseId, params[0], body),
  );
}

async function presignImage(_e, body, auth, params) {
  return ok(await imagesService.presignUpload(auth.enterpriseId, params[0], body));
}

async function completeImage(_e, body, auth, params) {
  return created(
    await imagesService.completeUpload(
      auth.enterpriseId,
      params[0],
      params[1],
      body,
      auth,
    ),
  );
}

async function getImage(_e, _b, auth, params) {
  return ok(
    await imagesService.getImageContent(auth.enterpriseId, params[0], params[1]),
  );
}

async function downloadUrl(_e, _b, auth, params) {
  return ok(
    await imagesService.getDownloadUrl(auth.enterpriseId, params[0], params[1]),
  );
}

async function listPatrons(event, _b, auth) {
  return ok(
    await patronsService.listPatrons(
      auth.enterpriseId,
      {
        phone: queryParam(event, 'phone'),
        tier: queryParam(event, 'tier'),
        q: queryParam(event, 'q'),
      },
      auth.role,
    ),
  );
}

async function resolvePhone(event, _b, auth) {
  const phone = queryParam(event, 'phone');
  if (!phone) throw new HttpError(400, 'phone is required');
  return ok(await patronsService.resolvePhone(auth.enterpriseId, phone));
}

async function lookupPlate(event, _b, auth) {
  const plate = queryParam(event, 'registrationNumber');
  if (!plate) throw new HttpError(400, 'registrationNumber is required');
  return ok(await patronsService.lookupPlate(auth.enterpriseId, plate));
}

async function getPatron(_e, _b, auth, params) {
  return ok(
    await patronsService.getPatron(auth.enterpriseId, params[0], auth.role),
  );
}

async function patronVehicles(_e, _b, auth, params) {
  return ok(await patronsService.patronVehicles(auth.enterpriseId, params[0]));
}

async function addSecondaryPhone(_e, body, auth, params) {
  return created(
    await patronsService.addSecondaryPhone(auth.enterpriseId, params[0], body.phone),
  );
}

async function removeSecondaryPhone(_e, _b, auth, params) {
  await patronsService.removeSecondaryPhone(auth.enterpriseId, params[0], params[1]);
  return noContent();
}

async function updatePrimaryPhone(_e, body, auth, params) {
  await patronsService.updatePrimaryPhone(auth.enterpriseId, params[0], body.phone);
  return ok({ patronId: params[0], primaryPhone: body.phone });
}

async function analyticsStatus(_e, _b, auth) {
  return ok(await analyticsService.analyticsStatus(auth.enterpriseId, auth));
}

async function analyticsQuery(_e, body, auth) {
  const result = await analyticsService.analyticsQuery(
    auth.enterpriseId,
    auth,
    body,
  );
  return ok(result.data, result.headers);
}

async function analyticsDailySummary(_e, body, auth) {
  const result = await analyticsService.analyticsDailySummary(
    auth.enterpriseId,
    auth,
    body,
  );
  return ok(result.data, result.headers);
}

async function analyticsExport(event) {
  const secret = event.headers?.['x-analytics-export-secret'];
  if (
    process.env.ANALYTICS_EXPORT_SECRET &&
    secret !== process.env.ANALYTICS_EXPORT_SECRET
  ) {
    throw new HttpError(403, 'Forbidden');
  }
  const { exportJobsForDate } = require('./services/exportInline');
  const date = queryParam(event, 'date');
  const result = await exportJobsForDate(date);
  return ok(result);
}

async function retentionPurge(_e, body, auth) {
  const { enqueuePurge } = require('./services/imagesService');
  if (body.vehicleId) {
    await enqueuePurge(auth.enterpriseId, body.vehicleId);
  }
  return ok({ accepted: true });
}

exports.handler = async (event) => {
  try {
    const method = event.requestContext?.http?.method || event.httpMethod;
    const path = requestPath(event);
    if (method === 'OPTIONS') {
      return { statusCode: 204, headers: require('./shared/http').CORS_HEADERS, body: '' };
    }

    const matched = matchRoute(method, path);
    if (!matched) return err(404, 'Not found');

    const body = method === 'GET' || method === 'DELETE' ? {} : parseBody(event);
    let auth = null;
    if (matched.route.auth) {
      auth = await authenticate(event);
      if (matched.route.roles) requireRoles(auth, ...matched.route.roles);
    }

    return await matched.route.handler(event, body, auth, matched.params);
  } catch (error) {
    return handleError(error);
  }
};
