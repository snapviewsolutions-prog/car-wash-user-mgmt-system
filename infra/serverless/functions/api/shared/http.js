const CORS_HEADERS = {
  'Content-Type': 'application/json',
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'Authorization,Content-Type,X-Analytics-Export-Secret',
};

function json(statusCode, body, extraHeaders = {}) {
  return {
    statusCode,
    headers: { ...CORS_HEADERS, ...extraHeaders },
    body: JSON.stringify(body),
  };
}

function ok(body, extraHeaders = {}) {
  return json(200, body, extraHeaders);
}

function created(body, extraHeaders = {}) {
  return json(201, body, extraHeaders);
}

function noContent() {
  return {
    statusCode: 204,
    headers: {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers':
        'Authorization,Content-Type,X-Analytics-Export-Secret',
    },
    body: '',
  };
}

function err(statusCode, message, extra = {}) {
  return json(statusCode, { error: message, ...extra });
}

function parseBody(event) {
  if (!event.body) return {};
  try {
    return JSON.parse(event.body);
  } catch {
    throw new HttpError(400, 'Invalid JSON body');
  }
}

class HttpError extends Error {
  constructor(statusCode, message, extra = {}) {
    super(message);
    this.statusCode = statusCode;
    this.extra = extra;
  }
}

function handleError(error) {
  if (error instanceof HttpError) {
    return err(error.statusCode, error.message, error.extra);
  }
  console.error(error);
  return err(500, 'Internal server error');
}

function pathParam(event, name) {
  return decodeURIComponent(event.pathParameters?.[name] ?? '');
}

function queryParam(event, name) {
  return event.queryStringParameters?.[name] ?? null;
}

/** Strip API Gateway stage prefix (e.g. /prod/health -> /health). */
function requestPath(event) {
  const stage = event.requestContext?.stage;
  let path =
    event.rawPath ||
    event.requestContext?.http?.path ||
    event.path ||
    '/';

  if (stage) {
    const prefix = `/${stage}`;
    if (path === prefix) {
      path = '/';
    } else if (path.startsWith(`${prefix}/`)) {
      path = path.slice(prefix.length) || '/';
    }
  }

  return path;
}

module.exports = {
  CORS_HEADERS,
  json,
  ok,
  created,
  noContent,
  err,
  parseBody,
  HttpError,
  handleError,
  pathParam,
  queryParam,
  requestPath,
};
