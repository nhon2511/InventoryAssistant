import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module.js';
import { PrismaModule } from '../prisma/prisma.module.js';
import { WarehouseOperationsController } from './warehouse-operations.controller.js';
import { WarehouseOperationsService } from './warehouse-operations.service.js';

@Module({
  imports: [AuthModule, PrismaModule],
  controllers: [WarehouseOperationsController],
  providers: [WarehouseOperationsService],
})
export class WarehouseOperationsModule {}
