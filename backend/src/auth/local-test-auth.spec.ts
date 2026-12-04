import { ConfigService } from '@nestjs/config';
import { allowsLocalTestAuth } from './local-test-auth.js';

const valid = { NODE_ENV: 'test', WMS_TEST_PROJECT_ID: 'smartwms-business-e2e-01',
  ALLOW_LOCAL_AUTH_FOR_TESTS: 'true', SUPABASE_URL: 'http://127.0.0.1:55421' };
describe('isolated Auth transport opt-in', () => {
  it('allows only the explicit isolated local test configuration', () => {
    expect(allowsLocalTestAuth(new ConfigService(valid))).toBe(true);
  });
  it.each([
    { NODE_ENV: 'production' }, { NODE_ENV: 'development' },
    { WMS_TEST_PROJECT_ID: 'other' }, { ALLOW_LOCAL_AUTH_FOR_TESTS: 'false' },
    { SUPABASE_URL: 'http://127.0.0.1:54321' }, { SUPABASE_URL: 'http://remote.example:55421' },
    { SUPABASE_URL: 'http://127.0.0.1:55421@remote.example' },
    { SUPABASE_URL: 'https://example.supabase.co' },
  ])('does not relax non-test or mixed configurations: %o', overrides => {
    expect(allowsLocalTestAuth(new ConfigService({ ...valid, ...overrides }))).toBe(false);
  });
});
