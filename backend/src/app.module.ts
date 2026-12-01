import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { AppController } from './app.controller.js';
import { AppService } from './app.service.js';
import { validateEnvironment } from './config/env.validation.js';
import { AiAssistantModule } from './ai-assistant/ai-assistant.module.js';
import { HealthModule } from './health/health.module.js';
import { InventoryModule } from './inventory/inventory.module.js';
import { LocationsModule } from './locations/locations.module.js';
import { OrdersModule } from './orders/orders.module.js';
import { ProductsModule } from './products/products.module.js';
import { PrismaModule } from './prisma/prisma.module.js';
import { WarehouseOperationsModule } from './warehouse-operations/warehouse-operations.module.js';

@Module({
  imports: [
    ConfigModule.forRoot({
      isGlobal: true,
      // Test launchers supply an explicit env. Never fall back to cloud .env files.
      ignoreEnvFile: process.env.NODE_ENV === 'test',
      validate: validateEnvironment,
      envFilePath: [
        '.env',
        'backend/.env',
        '.env.local',
        'backend/.env.local',
      ],
      cache: true,
    }),
    PrismaModule,
    HealthModule,
    AiAssistantModule,
    InventoryModule,
    LocationsModule,
    OrdersModule,
    ProductsModule,
    WarehouseOperationsModule,
  ],
  controllers: [AppController],
  providers: [AppService],
})
export class AppModule {}
