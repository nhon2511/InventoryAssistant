// Pure validation only. This module never connects, creates or resets a DB.
export const TEST_PROJECT_ID = 'smartwms-business-e2e-01';

function reject() {
  // Never include the offending URL, password, key or token in diagnostics.
  throw new Error('Isolated test target validation failed');
}

function database(value) {
  if (typeof value !== 'string' || !/^postgres(?:ql)?:\/\/[^/]+@127\.0\.0\.1:55422\/postgres(?:\?|$)/.test(value)) reject();
  let url;
  try { url = new URL(value); } catch { reject(); }
  if (!['postgres:', 'postgresql:'].includes(url.protocol) || url.hostname !== '127.0.0.1' ||
      url.port !== '55422' || url.pathname !== '/postgres' || url.hash || !url.password ||
      !['postgres', 'wms_e2e_backend'].includes(url.username)) reject();
  const seen = new Set();
  for (const [key, value] of url.searchParams) {
    if (seen.has(key) || !((key === 'schema' && value === 'public') ||
        (key === 'sslmode' && value === 'disable'))) reject();
    seen.add(key);
  }
}

function exactUrl(value, expected) {
  // Deliberately reject alternate loopback spellings, userinfo, query and fragment.
  if (value !== expected) reject();
}

export function assertIsolatedTestTarget(config) {
  if (!config || config.NODE_ENV !== 'test' || config.WMS_TEST_PROJECT_ID !== TEST_PROJECT_ID) reject();
  database(config.DATABASE_URL);
  database(config.DIRECT_URL);
  exactUrl(config.SUPABASE_URL, 'http://127.0.0.1:55421');
  exactUrl(config.NEST_API_BASE_URL, 'http://127.0.0.1:3301/api/v1');
  exactUrl(config.WEB_BASE_URL, 'http://127.0.0.1:8181');
  // A linked cloud project or ambient libpq service must not influence this run.
  for (const name of ['PGHOST', 'PGHOSTADDR', 'PGPORT', 'PGDATABASE', 'PGSERVICE',
    'PGSERVICEFILE', 'PGPASSFILE', 'PGOPTIONS', 'SUPABASE_ACCESS_TOKEN', 'SUPABASE_PROJECT_ID']) {
    if (config[name]) reject();
  }
  return Object.freeze({ projectId: TEST_PROJECT_ID, dbPort: 55422, apiPort: 55421,
    backendPort: 3301, webPort: 8181 });
}
