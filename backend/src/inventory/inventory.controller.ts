import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiCreatedResponse,
  ApiForbiddenResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiTags,
  ApiUnauthorizedResponse,
  ApiUnprocessableEntityResponse,
} from '@nestjs/swagger';
import {
  bearerToken,
  JwtAuthenticationGuard,
  type AuthenticatedRequest,
} from '../auth/authentication.guard.js';
import { RequireTrustedRoles, TrustedRolesGuard } from '../auth/trusted-roles.guard.js';
import {
  InventoryItemResponseDto,
  InventoryStockQueryDto,
  ReceiveInventoryDto,
  ShipInventoryDto,
} from './dto/inventory-movement.dto.js';
import type { MovementResult } from '../inventory-contract/inventory-command.contract.js';
import { InventoryService } from './inventory.service.js';

@ApiTags('Inventory')
@ApiBearerAuth('JWT-auth')
@Controller('inventory')
@UseGuards(JwtAuthenticationGuard, TrustedRolesGuard)
export class InventoryController {
  constructor(private readonly inventoryService: InventoryService) {}

  @Post('receive')
  @RequireTrustedRoles('ADMIN', 'MANAGER', 'STAFF')
  @ApiOperation({ summary: 'Nhập hàng trực tiếp vào vị trí kho' })
  @ApiCreatedResponse({ description: 'Đã nhập hàng; phản hồi gồm trạng thái idempotency và tồn sau giao dịch.' })
  @ApiNotFoundResponse({ description: 'Sản phẩm hoặc vị trí không tồn tại.' })
  @ApiUnauthorizedResponse({ description: 'Token không hợp lệ.' })
  @ApiForbiddenResponse({ description: 'Cần quyền ADMIN, MANAGER hoặc STAFF.' })
  async receive(
    @Body() dto: ReceiveInventoryDto,
    @Req() request: AuthenticatedRequest,
  ): Promise<MovementResult> {
    return this.inventoryService.receive(dto, bearerToken(request.headers.authorization));
  }

  @Post('ship')
  @HttpCode(HttpStatus.OK)
  @RequireTrustedRoles('ADMIN', 'MANAGER', 'STAFF')
  @ApiOperation({ summary: 'Xuất hàng trực tiếp từ vị trí kho' })
  @ApiOkResponse({ description: 'Đã xuất hàng; phản hồi gồm trạng thái idempotency và tồn sau giao dịch.' })
  @ApiNotFoundResponse({ description: 'Không tìm thấy tồn kho cho sản phẩm tại vị trí.' })
  @ApiUnprocessableEntityResponse({ description: 'Tồn khả dụng không đủ để xuất.' })
  @ApiUnauthorizedResponse({ description: 'Token không hợp lệ.' })
  @ApiForbiddenResponse({ description: 'Cần quyền ADMIN, MANAGER hoặc STAFF.' })
  async ship(
    @Body() dto: ShipInventoryDto,
    @Req() request: AuthenticatedRequest,
  ): Promise<MovementResult> {
    return this.inventoryService.ship(dto, bearerToken(request.headers.authorization));
  }

  @Get('stock')
  @RequireTrustedRoles('ADMIN', 'MANAGER', 'STAFF')
  @ApiOperation({ summary: 'Tra cứu tồn kho tổng hợp theo productId hoặc locationId' })
  @ApiOkResponse({ description: 'Danh sách tồn kho.', type: [InventoryItemResponseDto] })
  @ApiUnauthorizedResponse({ description: 'Token không hợp lệ.' })
  @ApiForbiddenResponse({ description: 'Cần quyền ADMIN, MANAGER hoặc STAFF.' })
  async getStock(@Query() query: InventoryStockQueryDto): Promise<InventoryItemResponseDto[]> {
    return this.inventoryService.getStock(query);
  }
}
