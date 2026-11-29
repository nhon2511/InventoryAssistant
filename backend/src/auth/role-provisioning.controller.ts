import { Body, Controller, Param, Put, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiForbiddenResponse, ApiOperation, ApiTags, ApiUnauthorizedResponse } from '@nestjs/swagger';
import { JwtAuthenticationGuard, type AuthenticatedRequest } from './authentication.guard.js';
import { RoleProvisioningDto } from './role-provisioning.dto.js';
import { RoleProvisioningService } from './role-provisioning.service.js';

@ApiTags('Role administration')
@ApiBearerAuth('JWT-auth')
@Controller('admin/users')
@UseGuards(JwtAuthenticationGuard)
export class RoleProvisioningController {
  constructor(private readonly roles: RoleProvisioningService) {}

  @Put(':userId/role')
  @ApiOperation({ summary: 'Set or revoke an elevated WMS role' })
  @ApiUnauthorizedResponse({ description: 'Invalid access token.' })
  @ApiForbiddenResponse({ description: 'Identity is not in the server-side role administrator allowlist.' })
  setRole(
    @Param('userId') targetUserId: string,
    @Body() dto: RoleProvisioningDto,
    @Req() req: AuthenticatedRequest,
  ) {
    const actorId = req.verifiedPrincipal?.subjectId;
    if (!actorId) throw new Error('Verified actor required');
    return this.roles.setRole(actorId, targetUserId, dto.role);
  }
}
