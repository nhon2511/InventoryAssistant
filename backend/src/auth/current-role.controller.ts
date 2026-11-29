import { Controller, Get, InternalServerErrorException, Req, UseGuards } from '@nestjs/common';
import { ApiBearerAuth, ApiOkResponse, ApiTags } from '@nestjs/swagger';
import { JwtAuthenticationGuard, type AuthenticatedRequest } from './authentication.guard.js';

@ApiTags('Authentication')
@ApiBearerAuth('JWT-auth')
@Controller('auth/me')
@UseGuards(JwtAuthenticationGuard)
export class CurrentRoleController {
  @Get('role')
  @ApiOkResponse({ description: 'Current server-resolved WMS role.' })
  getRole(@Req() req: AuthenticatedRequest) {
    const principal = req.verifiedPrincipal;
    if (!principal?.trustedRole) throw new InternalServerErrorException('Principal role not resolved');
    return { role: principal.trustedRole };
  }
}
