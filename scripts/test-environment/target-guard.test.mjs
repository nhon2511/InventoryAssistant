import { test } from 'node:test';
import assert from 'node:assert/strict';
import { assertIsolatedTestTarget, TEST_PROJECT_ID } from './target-guard.mjs';

const config = () => ({ NODE_ENV: 'test', WMS_TEST_PROJECT_ID: TEST_PROJECT_ID,
  DATABASE_URL: 'postgresql://wms_e2e_backend:synthetic@127.0.0.1:55422/postgres?schema=public',
  DIRECT_URL: 'postgresql://postgres:synthetic@127.0.0.1:55422/postgres?sslmode=disable',
  SUPABASE_URL: 'http://127.0.0.1:55421',
  NEST_API_BASE_URL: 'http://127.0.0.1:3301/api/v1', WEB_BASE_URL: 'http://127.0.0.1:8181' });

test('accepts only the specified local test endpoints without making network calls', () => {
  assert.equal(assertIsolatedTestTarget(config()).projectId, TEST_PROJECT_ID);
});

for (const [name, change] of [
  ['production mode', { NODE_ENV: 'production' }],
  ['missing identity', { WMS_TEST_PROJECT_ID: undefined }],
  ['legacy project identity', { WMS_TEST_PROJECT_ID: 'smartwms-phase35-local' }],
  ['cloud database', { DATABASE_URL: 'postgresql://postgres:synthetic@db.example.supabase.co:5432/postgres' }],
  ['mixed local DB/cloud Auth', { SUPABASE_URL: 'https://example.supabase.co' }],
  ['production API', { NEST_API_BASE_URL: 'https://smart-wms-api.onrender.com/api/v1' }],
  ['existing local postgres port', { DATABASE_URL: 'postgresql://postgres:synthetic@127.0.0.1:5432/postgres' }],
  ['old Supabase port', { DIRECT_URL: 'postgresql://postgres:synthetic@127.0.0.1:54322/postgres' }],
  ['different database', { DATABASE_URL: 'postgresql://postgres:synthetic@127.0.0.1:55422/existing' }],
  ['missing password', { DATABASE_URL: 'postgresql://postgres@127.0.0.1:55422/postgres' }],
  ['wrong role', { DATABASE_URL: 'postgresql://other:synthetic@127.0.0.1:55422/postgres' }],
  ['DB userinfo trick', { DATABASE_URL: 'postgresql://postgres:synthetic@127.0.0.1:55422@remote.example/postgres' }],
  ['DB remote socket parameter', { DATABASE_URL: 'postgresql://postgres:synthetic@127.0.0.1:55422/postgres?host=remote.example' }],
  ['DB duplicate parameter', { DATABASE_URL: 'postgresql://postgres:synthetic@127.0.0.1:55422/postgres?schema=public&schema=other' }],
  ['DB fragment', { DATABASE_URL: 'postgresql://postgres:synthetic@127.0.0.1:55422/postgres#remote' }],
  ['ambiguous localhost resolution', { SUPABASE_URL: 'http://localhost:55421' }],
  ['Auth userinfo trick', { SUPABASE_URL: 'http://127.0.0.1:55421@remote.example' }],
  ['Auth query', { SUPABASE_URL: 'http://127.0.0.1:55421?url=remote' }],
  ['wrong backend port', { NEST_API_BASE_URL: 'http://127.0.0.1:3000/api/v1' }],
  ['external Web', { WEB_BASE_URL: 'https://remote.example' }],
  ['libpq service', { PGSERVICE: 'production' }],
  ['libpq host', { PGHOST: 'remote.example' }],
  ['linked cloud project', { SUPABASE_PROJECT_ID: 'cloud-project' }],
  ['cloud control token', { SUPABASE_ACCESS_TOKEN: 'synthetic-private-token' }],
]) {
  test(`fails closed for ${name} without exposing supplied values`, () => {
    assert.throws(() => assertIsolatedTestTarget({ ...config(), ...change }),
      { message: 'Isolated test target validation failed' });
  });
}
