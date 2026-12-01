import { describe, expect, it, vi } from 'vitest';
import { DatabaseBackedPrincipalProvider } from './database-backed-principal.provider.js';
import type { SupabasePrincipalProvider } from './supabase-principal.provider.js';

const subject = '123e4567-e89b-42d3-a456-426614174000';
const base = {
  subjectId: subject,
  scopeId: subject,
  issuer: 'https://unit.test/auth/v1',
  audience: 'authenticated' as const,
  authorizationSource: 'verified-jwt' as const,
  trustedRole: 'ADMIN' as const,
};

describe('DatabaseBackedPrincipalProvider', () => {
  it('overrides stale/forged JWT roles with live authority and defaults new users to STAFF', async () => {
    const findUnique = vi
      .fn()
      .mockResolvedValueOnce({ role: 'STAFF' })
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce({ role: 'MANAGER' });
    const provider = new DatabaseBackedPrincipalProvider(
      {
        verifyAccessToken: vi.fn().mockResolvedValue(base),
      } as unknown as SupabasePrincipalProvider,
      { trustedUserRole: { findUnique } } as never,
    );
    await expect(provider.verifyAccessToken('jwt')).resolves.toMatchObject({
      trustedRole: 'STAFF',
    });
    await expect(provider.verifyAccessToken('jwt')).resolves.toMatchObject({
      trustedRole: 'STAFF',
    });
    await expect(provider.verifyAccessToken('jwt')).resolves.toMatchObject({
      trustedRole: 'MANAGER',
    });
    expect(findUnique).toHaveBeenCalledTimes(3);
  });

  it('fails closed when role authority cannot be read', async () => {
    const provider = new DatabaseBackedPrincipalProvider(
      {
        verifyAccessToken: vi.fn().mockResolvedValue(base),
      } as unknown as SupabasePrincipalProvider,
      {
        trustedUserRole: {
          findUnique: vi
            .fn()
            .mockRejectedValue(new Error('schema unavailable')),
        },
      } as never,
    );
    await expect(provider.verifyAccessToken('jwt')).rejects.toThrow(
      'Role authority is temporarily unavailable.',
    );
  });
});
