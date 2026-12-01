import { Type } from 'class-transformer';
import {
  IsInt,
  IsNotEmpty,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  MaxLength,
  Min,
} from 'class-validator';

export class CountInventoryDto {
  @IsUUID() inventoryItemId!: string;
  @IsInt() @Min(0) @Max(2147483647) expectedOnHand!: number;
  @IsInt() @Min(0) @Max(2147483647) countedQuantity!: number;
  @IsString() @IsNotEmpty() @MaxLength(1000) reason!: string;
  @IsString() @IsNotEmpty() @MaxLength(200) idempotencyKey!: string;
}

export class LedgerQueryDto {
  @IsOptional() @IsUUID() inventoryItemId?: string;
  @IsOptional() @IsUUID() productId?: string;
  @IsOptional() @IsUUID() orderId?: string;
  @IsOptional() @Type(() => Number) @IsInt() @Min(1) @Max(100) limit = 50;
}
