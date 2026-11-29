import { describe, expect, it, vi } from 'vitest';
import { ForbiddenException } from '@nestjs/common';
import { RoleProvisioningService } from './role-provisioning.service.js';

const actor = '123e4567-e89b-42d3-a456-426614174000';
const target = '123e4567-e89b-42d3-a456-426614174001';

function fixture(
  fetcher = vi
    .fn<typeof fetch>()
    .mockResolvedValue(new Response('{}', { status: 200 })),
) {
  const audit = {
    id: '123e4567-e89b-42d3-a456-426614174002',
    status: 'PENDING',
  };
  const prisma = {
    trustedUserRole: {
      findUnique: vi.fn().mockResolvedValue({ role: 'STAFF' }),
      upsert: vi.fn(),
      deleteMany: vi.fn(),
    },
    trustedRoleChangeAudit: {
      create: vi.fn().mockResolvedValue({ id: audit.id }),
      update: vi.fn(),
      updateMany: vi.fn().mockResolvedValue({ count: 1 }),
      findUnique: vi.fn().mockResolvedValue(audit),
    },
    $transaction: vi.fn(async (work: (tx: unknown) => unknown) =>
      work({
        $queryRaw: vi.fn(),
        trustedUserRole: prismaRole(),
        trustedRoleChangeAudit: prismaAudit(),
      }),
    ),
  };
  function prismaRole() {
    return prisma.trustedUserRole;
  }
  function prismaAudit() {
    return prisma.trustedRoleChangeAudit;
  }
  const config = {
    get: (key: string) =>
      ({
        ROLE_PROVISIONER_ADMIN_IDS: actor,
        SUPABASE_URL: 'https://project.example.test',
        SUPABASE_SERVICE_ROLE_KEY: 'test-server-secret',
      })[key],
  };
  return {
    fetcher,
    prisma,
    service: new RoleProvisioningService(config as never, prisma as never),
  };
}

describe('RoleProvisioningService', () => {
  it('requires configured designated admin identity and forbids self role change', async () => {
    const f = fixture();
    await expect(
      f.service.setRole(target, actor, 'ADMIN'),
    ).rejects.toBeInstanceOf(ForbiddenException);
    await expect(
      f.service.setRole(actor, actor, 'ADMIN'),
    ).rejects.toBeInstanceOf(ForbiddenException);
    expect(f.fetcher).not.toHaveBeenCalled();
  });

  it('mirrors via server-only Auth Admin API, then records live authority and actor audit', async () => {
    const f = fixture();
    vi.stubGlobal('fetch', f.fetcher);
    await expect(
      f.service.setRole(actor, target, 'MANAGER'),
    ).resolves.toMatchObject({
      targetUserId: target,
      role: 'MANAGER',
      actorId: actor,
    });
    expect(f.fetcher).toHaveBeenCalledWith(
      `https://project.example.test/auth/v1/admin/users/${target}`,
      expect.objectContaining({ method: 'PUT', cache: 'no-store' }),
    );
    expect(f.prisma.trustedRoleChangeAudit.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          targetUserId: target,
          actorId: actor,
          oldRole: 'STAFF',
          newRole: 'MANAGER',
          status: 'PENDING',
        }),
      }),
    );
    expect(f.prisma.trustedUserRole.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { userId: target },
        create: expect.objectContaining({
          role: 'MANAGER',
          grantedBy: actor,
          assignmentSource: 'ADMIN',
        }),
        update: expect.objectContaining({
          role: 'MANAGER',
          grantedBy: actor,
          assignmentSource: 'ADMIN',
        }),
      }),
    );
    vi.unstubAllGlobals();
  });

  it('keeps an explicit STAFF registry row when an administrator revokes an elevated role', async () => {
    const f = fixture();
    f.prisma.trustedUserRole.findUnique.mockResolvedValueOnce({
      role: 'MANAGER',
    });
    vi.stubGlobal('fetch', f.fetcher);
    await f.service.setRole(actor, target, 'STAFF');
    expect(f.prisma.trustedUserRole.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { userId: target },
        create: expect.objectContaining({
          role: 'STAFF',
          grantedBy: actor,
          assignmentSource: 'ADMIN',
        }),
        update: expect.objectContaining({
          role: 'STAFF',
          grantedBy: actor,
          assignmentSource: 'ADMIN',
        }),
      }),
    );
    expect(f.prisma.trustedUserRole.deleteMany).not.toHaveBeenCalled();
    vi.unstubAllGlobals();
  });

  it('marks metadata failures without applying database authority', async () => {
    const f = fixture(
      vi
        .fn<typeof fetch>()
        .mockResolvedValue(new Response('{}', { status: 403 })),
    );
    vi.stubGlobal('fetch', f.fetcher);
    await expect(f.service.setRole(actor, target, 'ADMIN')).rejects.toThrow(
      'Could not synchronize',
    );
    expect(f.prisma.trustedUserRole.upsert).not.toHaveBeenCalled();
    expect(f.prisma.trustedRoleChangeAudit.updateMany).toHaveBeenCalledWith(
      expect.objectContaining({
        data: { status: 'FAILED' },
      }),
    );
    vi.unstubAllGlobals();
  });
});
