import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module.js';
import {
  InventoryCommandService,
  VERIFIED_PRINCIPAL_PROVIDER,
  type VerifiedPrincipalProvider,
} from '../inventory-contract/inventory-command.service.js';
import { PrismaInventoryTransactionAdapter } from '../inventory-contract/prisma-inventory-transaction.adapter.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { InventoryController } from './inventory.controller.js';
import { InventoryService } from './inventory.service.js';

export const INVENTORY_TRANSACTION_RUNNER = 'INVENTORY_TRANSACTION_RUNNER';

@Module({
  imports: [AuthModule],
  controllers: [InventoryController],
  providers: [
    {
      provide: INVENTORY_TRANSACTION_RUNNER,
      useFactory: (prisma: PrismaService) =>
        new PrismaInventoryTransactionAdapter(prisma),
      inject: [PrismaService],
    },
    {
      provide: InventoryCommandService,
      useFactory: (
        runner: PrismaInventoryTransactionAdapter,
        principals: VerifiedPrincipalProvider,
      ) => new InventoryCommandService(runner, principals),
      inject: [INVENTORY_TRANSACTION_RUNNER, VERIFIED_PRINCIPAL_PROVIDER],
    },
    {
      provide: InventoryService,
      useFactory: (prisma: PrismaService, movements: InventoryCommandService) =>
        new InventoryService(prisma, movements),
      inject: [PrismaService, InventoryCommandService],
    },
  ],
  exports: [InventoryService],
})
export class InventoryModule {}
