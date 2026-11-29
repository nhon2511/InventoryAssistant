import { ApiProperty } from '@nestjs/swagger';
import { IsBoolean, IsNotEmpty, IsString, MaxLength, MinLength } from 'class-validator';

export class ReviewOrderDto {
  @ApiProperty({
    description: 'true: Duyệt phiếu (chuyển sang CONFIRMED), false: Hủy phiếu (chuyển sang CANCELLED)',
    example: true,
  })
  @IsBoolean({ message: 'approve must be a boolean' })
  @IsNotEmpty({ message: 'approve must not be empty' })
  approve!: boolean;

  @ApiProperty({ description: 'Idempotency key for the state transition', maxLength: 200 })
  @IsString()
  @MinLength(1)
  @MaxLength(200)
  idempotencyKey!: string;
}

export class CancelConfirmedOrderDto {
  @ApiProperty({ description: 'Idempotency key for releasing reservations', maxLength: 200 })
  @IsString()
  @MinLength(1)
  @MaxLength(200)
  idempotencyKey!: string;
}
