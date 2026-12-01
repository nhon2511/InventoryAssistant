import { Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { allowsLocalTestAuth } from './local-test-auth.js';
import { VERIFIED_PRINCIPAL_PROVIDER } from '../inventory-contract/inventory-command.service.js';
import { PrismaModule } from '../prisma/prisma.module.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { DatabaseBackedPrincipalProvider } from './database-backed-principal.provider.js';
import { CurrentRoleController } from './current-role.controller.js';
import { RoleProvisioningController } from './role-provisioning.controller.js';
import { RoleProvisioningService } from './role-provisioning.service.js';
import {
  SUPABASE_AUTH_OPTIONS,
  SupabasePrincipalProvider,
  type SupabaseAuthOptions,
} from './supabase-principal.provider.js';

@Module({
  imports: [PrismaModule],
  controllers: [RoleProvisioningController, CurrentRoleController],
  providers: [
    {
      provide: SUPABASE_AUTH_OPTIONS,
      useFactory: (config: ConfigService): SupabaseAuthOptions => {
        const supabaseUrl = config.get<string>('SUPABASE_URL');
        if (!supabaseUrl) {
          throw new Error('SUPABASE_URL is required for authentication');
        }
        return {
          projectUrl: supabaseUrl,
          mode: 'jwks',
          // JWTs authenticate identity only. Business role comes from live DB state.
          trustAppMetadataRole: false,
          allowInsecureLocalAuthForTests: allowsLocalTestAuth(config),
        };
      },
      inject: [ConfigService],
    },
    {
      provide: SupabasePrincipalProvider,
      useClass: SupabasePrincipalProvider,
    },
    DatabaseBackedPrincipalProvider,
    {
      provide: VERIFIED_PRINCIPAL_PROVIDER,
      useFactory: (jwt: SupabasePrincipalProvider, prisma: PrismaService) =>
        new DatabaseBackedPrincipalProvider(jwt, prisma),
      inject: [SupabasePrincipalProvider, PrismaService],
    },
    RoleProvisioningService,
  ],
  exports: [VERIFIED_PRINCIPAL_PROVIDER, SupabasePrincipalProvider],
})
export class AuthModule {}
