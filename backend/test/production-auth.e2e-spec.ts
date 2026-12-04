import { type INestApplication, ServiceUnavailableException, ValidationPipe } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { CurrentRoleController } from '../src/auth/current-role.controller.js';
import { DatabaseBackedPrincipalProvider } from '../src/auth/database-backed-principal.provider.js';
import { SupabasePrincipalProvider } from '../src/auth/supabase-principal.provider.js';
import { VERIFIED_PRINCIPAL_PROVIDER } from '../src/inventory-contract/inventory-command.service.js';
import { PrismaService } from '../src/prisma/prisma.service.js';
import { ProductsController } from '../src/products/products.controller.js';
import { ProductsService } from '../src/products/products.service.js';
import { AiAssistantController } from '../src/ai-assistant/ai-assistant.controller.js';
import { AiAssistantService } from '../src/ai-assistant/ai-assistant.service.js';
import { OrdersController } from '../src/orders/orders.controller.js';
import { OrdersService } from '../src/orders/orders.service.js';
import { OrderConfirmationService } from '../src/inventory-contract/order-confirmation.service.js';
import { AllExceptionsFilter } from '../src/common/filters/http-exception.filter.js';

// HTTP boundary regression: real guards and database-role resolver, fake ports.
// No env files, remote JWT service, database connection or production mutations.
describe('production auth HTTP classifications', () => {
  let app: INestApplication;
  const identity = { subjectId: '123e4567-e89b-42d3-a456-426614174000',
    scopeId: '123e4567-e89b-42d3-a456-426614174000', issuer: 'https://example.supabase.co/auth/v1',
    audience: 'authenticated', authorizationSource: 'verified-jwt' as const };
  const jwt = { verifyAccessToken: vi.fn() };
  const roles = { findUnique: vi.fn() };
  const products = { create: vi.fn(), findAll: vi.fn() };
  const ai = { parseIntent: vi.fn() };
  const orders = { createDraft: vi.fn() };
  const draft = {
    type: 'INBOUND',
    requestId: '123e4567-e89b-42d3-a456-426614174001',
    items: [{
      productId: '123e4567-e89b-42d3-a456-426614174002',
      locationId: '123e4567-e89b-42d3-a456-426614174003',
      expectedQuantity: 2,
    }],
  };
  const bearer = 'Bearer synthetic.token.signature';
  beforeEach(async () => {
    vi.resetAllMocks();
    jwt.verifyAccessToken.mockResolvedValue(identity);
    roles.findUnique.mockResolvedValue({ role: 'STAFF' });
    products.create.mockResolvedValue({ id: 'synthetic' });
    const module = await Test.createTestingModule({
      controllers: [CurrentRoleController, ProductsController, AiAssistantController, OrdersController],
      providers: [
        { provide: VERIFIED_PRINCIPAL_PROVIDER, useValue: new DatabaseBackedPrincipalProvider(
          jwt as unknown as SupabasePrincipalProvider,
          { trustedUserRole: roles } as unknown as PrismaService) },
        { provide: ProductsService, useValue: products },
        { provide: AiAssistantService, useValue: ai },
        { provide: OrdersService, useValue: orders },
        { provide: OrderConfirmationService, useValue: {} },
      ],
    }).compile();
    app = module.createNestApplication();
    app.useLogger(false);
    app.setGlobalPrefix('api/v1');
    app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
    app.useGlobalFilters(new AllExceptionsFilter());
    await app.init();
  });
  afterEach(async () => { await app?.close(); });
  it('returns 401 before touching the role DB when JWT is missing or invalid', async () => {
    await request(app.getHttpServer()).get('/api/v1/auth/me/role').expect(401);
    expect(jwt.verifyAccessToken).not.toHaveBeenCalled();
    jwt.verifyAccessToken.mockRejectedValue(new Error('private verification detail'));
    const r = await request(app.getHttpServer()).get('/api/v1/auth/me/role').set('Authorization', bearer).expect(401);
    expect(roles.findUnique).not.toHaveBeenCalled();
    expect(JSON.stringify(r.body)).not.toContain('private');
  });
  it.each(['ADMIN', 'MANAGER', 'STAFF'])('reads current %s role from the DB', async role => {
    roles.findUnique.mockResolvedValue({ role });
    const r = await request(app.getHttpServer()).get('/api/v1/auth/me/role').set('Authorization', bearer).expect(200);
    expect(r.body.role).toBe(role);
    expect(roles.findUnique).toHaveBeenCalledWith({ where: { userId: identity.subjectId }, select: { role: true } });
  });
  it('returns 403 for STAFF without reaching a business write', async () => {
    await request(app.getHttpServer()).post('/api/v1/products').set('Authorization', bearer)
      .send({ name: 'Synthetic', sku: 'Synthetic', barcode: 'Synthetic' }).expect(403);
    expect(products.create).not.toHaveBeenCalled();
  });
  it.each(['ADMIN', 'MANAGER'])('allows %s through the same write policy on isolated ports', async role => {
    roles.findUnique.mockResolvedValue({ role });
    await request(app.getHttpServer()).post('/api/v1/products').set('Authorization', bearer)
      .send({ name: 'Synthetic', sku: 'Synthetic', barcode: 'Synthetic' }).expect(201);
    expect(products.create).toHaveBeenCalledOnce();
  });
  it('keeps role DB outage at 503 and does not reach business writes', async () => {
    roles.findUnique.mockRejectedValue(new Error('private database connection'));
    const r = await request(app.getHttpServer()).post('/api/v1/products').set('Authorization', bearer).send({}).expect(503);
    expect(products.create).not.toHaveBeenCalled();
    expect(JSON.stringify(r.body)).not.toContain('private');
  });
  it('reflects DB role changes on subsequent requests with the same token', async () => {
    roles.findUnique.mockResolvedValueOnce({ role: 'MANAGER' }).mockResolvedValueOnce({ role: 'STAFF' });
    for (const status of [201, 403]) await request(app.getHttpServer()).post('/api/v1/products')
      .set('Authorization', bearer).send({ name: 'Synthetic', sku: 'Synthetic', barcode: 'Synthetic' }).expect(status);
    expect(products.create).toHaveBeenCalledOnce();
  });
  it('returns provider unavailable as 503 rather than a successful AI response', async () => {
    ai.parseIntent.mockRejectedValue(new ServiceUnavailableException('AI temporarily unavailable.'));
    const r = await request(app.getHttpServer()).post('/api/v1/ai/parse-intent').set('Authorization', bearer)
      .send({ text: 'Trong kho còn bao nhiêu hộp mì?' }).expect(503);
    expect(r.body.success).toBe(false);
  });
  it('sanitizes unexpected database/SDK errors over HTTP', async () => {
    products.findAll.mockRejectedValue(new Error('private credential and query detail'));
    const r = await request(app.getHttpServer()).get('/api/v1/products').set('Authorization', bearer).expect(500);
    expect(r.body.message).toBe('Internal server error');
    expect(JSON.stringify(r.body)).not.toContain('private');
  });
  it('returns 404 for the retired AI draft route with a valid STAFF token', async () => {
    await request(app.getHttpServer()).post('/api/v1/ai/create-draft')
      .set('Authorization', bearer)
      .send({ type: 'INBOUND', product_name: 'Synthetic', quantity: '2' }).expect(404);
    expect(orders.createDraft).not.toHaveBeenCalled();
    expect(ai.parseIntent).not.toHaveBeenCalled();
  });
  it('does not create order drafts without a verified JWT', async () => {
    await request(app.getHttpServer()).post('/api/v1/orders/draft')
      .send(draft).expect(401);
    expect(orders.createDraft).not.toHaveBeenCalled();
  });
  it('does not accept a forged JWT for an order draft', async () => {
    jwt.verifyAccessToken.mockRejectedValue(new Error('private forged token detail'));
    const r=await request(app.getHttpServer()).post('/api/v1/orders/draft').set('Authorization',bearer)
      .send(draft).expect(401);
    expect(orders.createDraft).not.toHaveBeenCalled();
    expect(JSON.stringify(r.body)).not.toContain('private');
  });
  it('rejects client actor approval and completion fields before creating an order draft', async () => {
    await request(app.getHttpServer()).post('/api/v1/orders/draft').set('Authorization',bearer)
      .send({ ...draft, createdBy: 'forged', approvedBy: 'forged', status: 'COMPLETED' }).expect(400);
    expect(orders.createDraft).not.toHaveBeenCalled();
  });
  it('does not write an order draft when role authority is unavailable', async () => {
    roles.findUnique.mockRejectedValue(new Error('private database detail'));
    await request(app.getHttpServer()).post('/api/v1/orders/draft').set('Authorization',bearer)
      .send(draft).expect(503);
    expect(orders.createDraft).not.toHaveBeenCalled();
  });
  it.each(['ADMIN','MANAGER','STAFF'])('binds %s order draft to the verified actor', async role => {
    roles.findUnique.mockResolvedValue({role});
    orders.createDraft.mockResolvedValue({ id: draft.requestId, status: 'PENDING' });
    await request(app.getHttpServer()).post('/api/v1/orders/draft').set('Authorization',bearer)
      .send(draft).expect(201);
    expect(orders.createDraft).toHaveBeenCalledExactlyOnceWith(expect.objectContaining(draft),identity.subjectId);
  });
});
