import {
  Body,
  Controller,
  Get,
  HttpCode,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBearerAuth, ApiTags } from '@nestjs/swagger';
import {
  JwtAuthenticationGuard,
  type AuthenticatedRequest,
} from '../auth/authentication.guard.js';
import {
  RequireTrustedRoles,
  TrustedRolesGuard,
} from '../auth/trusted-roles.guard.js';
import {
  CountInventoryDto,
  LedgerQueryDto,
} from './warehouse-operations.dto.js';
import { WarehouseOperationsService } from './warehouse-operations.service.js';

@ApiTags('Warehouse operations')
@ApiBearerAuth('JWT-auth')
@Controller('warehouse')
@UseGuards(JwtAuthenticationGuard, TrustedRolesGuard)
export class WarehouseOperationsController {
  constructor(private readonly service: WarehouseOperationsService) {}
  @Post('counts')
  @HttpCode(200)
  @RequireTrustedRoles('ADMIN', 'MANAGER')
  count(@Body() dto: CountInventoryDto, @Req() req: AuthenticatedRequest) {
    return this.service.count(dto, req.verifiedPrincipal!.subjectId);
  }
  @Get('ledger')
  @RequireTrustedRoles('ADMIN', 'MANAGER', 'STAFF')
  ledger(@Query() query: LedgerQueryDto) {
    return this.service.ledger(query);
  }
  @Get('reports')
  @RequireTrustedRoles('ADMIN', 'MANAGER', 'STAFF')
  report() {
    return this.service.report();
  }
  @Get('dashboard')
  @RequireTrustedRoles('ADMIN', 'MANAGER', 'STAFF')
  dashboard() {
    return this.service.dashboard();
  }
}
