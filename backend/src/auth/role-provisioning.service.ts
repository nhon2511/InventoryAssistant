import {
  ConflictException,
  ForbiddenException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../prisma/prisma.service.js';
import { allowsLocalTestAuth } from './local-test-auth.js';

const UUID =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@Injectable()
export class RoleProvisioningService {
  constructor(
    private readonly config: ConfigService,
    private readonly prisma: PrismaService,
  ) {}

  async setRole(
    actorId: string,
    targetUserId: string,
    role: 'STAFF' | 'MANAGER' | 'ADMIN',
  ) {
    if (!UUID.test(actorId) || !UUID.test(targetUserId)) {
      throw new ConflictException('Valid actor and target IDs are required.');
    }
    const designatedAdmins = (
      this.config.get<string>('ROLE_PROVISIONER_ADMIN_IDS') ?? ''
    )
      .split(',')
      .map((value) => value.trim().toLowerCase())
      .filter(Boolean);
    if (!designatedAdmins.includes(actorId.toLowerCase())) {
      throw new ForbiddenException(
        'Only a configured role administrator can change roles.',
      );
    }
    if (actorId.toLowerCase() === targetUserId.toLowerCase()) {
      throw new ForbiddenException(
        'A role administrator cannot change their own role.',
      );
    }
    const projectUrl = this.config.get<string>('SUPABASE_URL');
    const serviceKey = this.config.get<string>('SUPABASE_SERVICE_ROLE_KEY');
    if (!projectUrl || !serviceKey) {
      throw new ServiceUnavailableException(
        'Role provisioning is not configured.',
      );
    }

    const current = await this.prisma.trustedUserRole.findUnique({
      where: { userId: targetUserId },
      select: { role: true },
    });
    const oldRole = current?.role ?? 'STAFF';
    const now = new Date();
    let auditId: string;
    try {
      const audit = await this.prisma.trustedRoleChangeAudit.create({
        data: {
          targetUserId,
          actorId,
          oldRole,
          newRole: role,
          status: 'PENDING',
          requestedAt: now,
        },
        select: { id: true },
      });
      auditId = audit.id;
    } catch {
      // A pending event per target serializes concurrent Auth/DB mirror updates.
      throw new ConflictException(
        'A role change for this account is already pending.',
      );
    }

    try {
      const origin = new URL(projectUrl);
      if (
        (origin.protocol !== 'https:' && !allowsLocalTestAuth(this.config)) ||
        origin.pathname !== '/' ||
        origin.search ||
        origin.hash
      ) {
        throw new Error('invalid configuration');
      }
      const response = await fetch(
        `${origin.origin}/auth/v1/admin/users/${encodeURIComponent(targetUserId)}`,
        {
          method: 'PUT',
          headers: {
            apikey: serviceKey,
            Authorization: `Bearer ${serviceKey}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({
            app_metadata: {
              wms_role: role,
              wms_role_changed_at: now.toISOString(),
            },
          }),
          signal: AbortSignal.timeout(5000),
          cache: 'no-store',
        },
      );
      if (!response.ok)
        throw new Error('Auth Admin rejected role mirror update');
    } catch {
      await this.prisma.trustedRoleChangeAudit
        .updateMany({
          where: { id: auditId, status: 'PENDING' },
          data: { status: 'FAILED' },
        })
        .catch(() => undefined);
      throw new ServiceUnavailableException(
        'Could not synchronize the server-managed role claim.',
      );
    }

    try {
      await this.prisma.$transaction(
        async (tx) => {
          await tx.$queryRaw`SELECT pg_advisory_xact_lock(hashtextextended(${targetUserId}, 721))::text`;
          const pending = await tx.trustedRoleChangeAudit.findUnique({
            where: { id: auditId },
          });
          if (!pending || pending.status !== 'PENDING')
            throw new Error('Role audit state changed');
          await tx.trustedUserRole.upsert({
            where: { userId: targetUserId },
            create: {
              userId: targetUserId,
              role,
              grantedBy: actorId,
              assignmentSource: 'ADMIN',
            },
            update: {
              role,
              grantedBy: actorId,
              assignmentSource: 'ADMIN',
              updatedAt: new Date(),
            },
          });
          await tx.trustedRoleChangeAudit.update({
            where: { id: auditId },
            data: { status: 'APPLIED', appliedAt: new Date() },
          });
        },
        { isolationLevel: 'Serializable' },
      );
    } catch {
      // Do not authorize from app_metadata: the live role table stays authoritative.
      await this.prisma.trustedRoleChangeAudit
        .updateMany({
          where: { id: auditId, status: 'PENDING' },
          data: { status: 'FAILED' },
        })
        .catch(() => undefined);
      throw new ServiceUnavailableException(
        'Role claim was mirrored; database authority needs reconciliation.',
      );
    }
    return { targetUserId, role, actorId, changedAt: now.toISOString() };
  }
}
