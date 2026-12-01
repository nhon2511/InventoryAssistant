import { Injectable, ServiceUnavailableException } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service.js';
import type {
  VerifiedPrincipal,
  VerifiedPrincipalProvider,
} from '../inventory-contract/inventory-command.service.js';
import { SupabasePrincipalProvider } from './supabase-principal.provider.js';

const ROLES = new Set(['STAFF', 'MANAGER', 'ADMIN']);

/** Resolves the role from live DB state on every request. JWT role claims are
 * deliberately ignored so stale or client-controlled metadata never grants
 * authority. Missing legacy rows continue to resolve as STAFF during rollout. */
@Injectable()
export class DatabaseBackedPrincipalProvider implements VerifiedPrincipalProvider {
  constructor(
    private readonly jwt: SupabasePrincipalProvider,
    private readonly prisma: PrismaService,
  ) {}

  async verifyAccessToken(token: string): Promise<VerifiedPrincipal> {
    const principal = await this.jwt.verifyAccessToken(token);
    let assignment: { role: string } | null;
    try {
      assignment = await this.prisma.trustedUserRole.findUnique({
        where: { userId: principal.subjectId },
        select: { role: true },
      });
    } catch {
      throw new ServiceUnavailableException(
        'Role authority is temporarily unavailable.',
      );
    }
    const role = assignment?.role ?? 'STAFF';
    if (!ROLES.has(role))
      throw new ServiceUnavailableException(
        'Role authority is temporarily unavailable.',
      );
    return {
      ...principal,
      trustedRole: role as VerifiedPrincipal['trustedRole'],
    };
  }
}
