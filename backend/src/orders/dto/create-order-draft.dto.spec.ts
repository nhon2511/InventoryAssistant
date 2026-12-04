import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { expect, it } from 'vitest';
import { CreateOrderItemDraftDto } from './create-order-draft.dto.js';

it.each([
  ['2028-02-29', true],
  ['2028-02-31', false],
])('validates a real calendar expiry date (%s)', async (expiryDate, valid) => {
  const line = plainToInstance(CreateOrderItemDraftDto, {
    productId: '550e8400-e29b-41d4-a716-446655440001',
    expectedQuantity: 4,
    expiryDate,
  });

  const errors = await validate(line);
  expect(errors.map((error) => error.property)).toEqual(valid ? [] : ['expiryDate']);
});
