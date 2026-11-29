import { ApiProperty } from '@nestjs/swagger';
import { IsIn } from 'class-validator';

export class RoleProvisioningDto {
  @ApiProperty({ enum: ['STAFF', 'MANAGER', 'ADMIN'], description: 'STAFF revokes elevated access' })
  @IsIn(['STAFF', 'MANAGER', 'ADMIN'])
  role!: 'STAFF' | 'MANAGER' | 'ADMIN';
}
