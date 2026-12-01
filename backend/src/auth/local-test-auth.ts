import type { ConfigService } from '@nestjs/config';

/** Transport opt-in for the isolated test project. JWT checks stay enabled. */
export function allowsLocalTestAuth(config: Pick<ConfigService, 'get'>): boolean {
  return config.get<string>('NODE_ENV') === 'test'
    && config.get<string>('WMS_TEST_PROJECT_ID') === 'smartwms-business-e2e-01'
    && config.get<string>('ALLOW_LOCAL_AUTH_FOR_TESTS') === 'true'
    && config.get<string>('SUPABASE_URL') === 'http://127.0.0.1:55421';
}
