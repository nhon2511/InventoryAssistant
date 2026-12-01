import { afterEach, describe, it, expect, vi } from 'vitest';
import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import { AuthModule } from './auth.module.js';
import { VERIFIED_PRINCIPAL_PROVIDER, type VerifiedPrincipalProvider } from '../inventory-contract/inventory-command.service.js';
import { DatabaseBackedPrincipalProvider } from './database-backed-principal.provider.js';

describe('AuthModule', () => {
  afterEach(() => vi.unstubAllEnvs());

  it('provides database-backed role resolution as VERIFIED_PRINCIPAL_PROVIDER', async () => {
    vi.stubEnv('SUPABASE_URL', 'https://test-project.supabase.co/');
    const moduleRef = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, ignoreEnvFile: true, load: [() => ({})] }),
        AuthModule,
      ],
    }).compile();

    const provider = moduleRef.get<VerifiedPrincipalProvider>(VERIFIED_PRINCIPAL_PROVIDER);
    expect(provider).toBeInstanceOf(DatabaseBackedPrincipalProvider);
    await moduleRef.close();
  });

  it('throws when SUPABASE_URL is missing', async () => {
    vi.stubEnv('SUPABASE_URL', '');
    await expect(Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, ignoreEnvFile: true, load: [() => ({})] }),
        AuthModule,
      ],
    }).compile()).rejects.toThrow('SUPABASE_URL is required');
  });

  it('compiles with local Auth only under the explicit isolated test opt-in', async () => {
    vi.stubEnv('SUPABASE_URL', 'http://127.0.0.1:55421');
    vi.stubEnv('NODE_ENV', 'test');
    vi.stubEnv('WMS_TEST_PROJECT_ID', 'smartwms-business-e2e-01');
    vi.stubEnv('ALLOW_LOCAL_AUTH_FOR_TESTS', 'true');
    const moduleRef = await Test.createTestingModule({
      imports: [ConfigModule.forRoot({ isGlobal: true, ignoreEnvFile: true }), AuthModule],
    }).compile();
    expect(moduleRef.get(VERIFIED_PRINCIPAL_PROVIDER)).toBeInstanceOf(DatabaseBackedPrincipalProvider);
    await moduleRef.close();
  });
});
