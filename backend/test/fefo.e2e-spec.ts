import { type INestApplication, ValidationPipe } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { afterEach,beforeEach,describe,expect,it,vi } from 'vitest';
import { OrdersController } from '../src/orders/orders.controller.js';
import { OrdersService } from '../src/orders/orders.service.js';
import { OrderConfirmationService } from '../src/inventory-contract/order-confirmation.service.js';
import { VERIFIED_PRINCIPAL_PROVIDER } from '../src/inventory-contract/inventory-command.service.js';

const productId='550e8400-e29b-41d4-a716-446655440001';
const locationId='660e8400-e29b-41d4-a716-446655440001';
const actor='880e8400-e29b-41d4-a716-446655440001';
const id='770e8400-e29b-41d4-a716-446655440099';
describe('FEFO HTTP contract with real allocation service',()=>{
  let app:INestApplication;
  let record:any;
  let claim:any;
  let create:ReturnType<typeof vi.fn>;
  const input=()=>({type:'OUTBOUND',requestId:id,items:[{productId,locationId,expectedQuantity:8,allocationMode:'FEFO'}]});
  beforeEach(async()=>{
    record=null;claim=null;
    create=vi.fn(async({data}:any)=>{
      record={...data,items:data.items.create.map((item:any,index:number)=>({...item,id:`line-${index}`,orderId:id}))};
      return record;
    });
    const warehouseOrder={findUnique:vi.fn(async()=>record),findFirst:vi.fn(async()=>null),create};
    const idempotencyKey={create:vi.fn(async({data}:any)=>{claim=data;return data;}),findUnique:vi.fn(async()=>claim)};
    const tx={warehouseOrder,idempotencyKey,product:{findMany:vi.fn(async()=>[{id:productId}])},location:{findMany:vi.fn(async()=>[{id:locationId}])},
      $queryRaw:vi.fn(async(parts:TemplateStringsArray)=>parts.join('').includes('advisory')?[]:[
        {id:'early',productId,locationId,lotNumber:'EARLY',expiryDate:new Date('2099-01-01'),quantityOnHand:10,quantityReserved:7},
        {id:'late',productId,locationId,lotNumber:'LATE',expiryDate:new Date('2099-02-01'),quantityOnHand:10,quantityReserved:0},
      ])};
    const prisma={warehouseOrder,idempotencyKey,$transaction:vi.fn(async(fn:any)=>fn(tx))};
    const module=await Test.createTestingModule({controllers:[OrdersController],providers:[
      {provide:OrdersService,useValue:new OrdersService(prisma as never)},
      {provide:OrderConfirmationService,useValue:{}},
      {provide:VERIFIED_PRINCIPAL_PROVIDER,useValue:{verifyAccessToken:vi.fn(async()=>({subjectId:actor,scopeId:actor,trustedRole:'STAFF'}))}},
    ]}).compile();
    app=module.createNestApplication();app.useLogger(false);app.setGlobalPrefix('api/v1');
    app.useGlobalPipes(new ValidationPipe({whitelist:true,forbidNonWhitelisted:true,transform:true}));await app.init();
  });
  afterEach(async()=>{await app.close();});
  const post=(app:INestApplication,body:any)=>request(app.getHttpServer()).post('/api/v1/orders/draft').set('Authorization','Bearer a.b.c').send(body);
  it('splits FEFO across available LOTs and persists concrete line identities',async()=>{
    const r=await post(app,input()).expect(201);
    expect(r.body.items.map((l:any)=>[l.lotNumber,l.expectedQuantity])).toEqual([['EARLY',3],['LATE',5]]);
    expect(claim.requestPath).toBe('/orders/draft/fefo');
    expect(r.body.items.every((l:any)=>l.allocationMode===undefined)).toBe(true);
  });
  it('replays the original auto request but rejects changed quantities',async()=>{
    await post(app,input()).expect(201);await post(app,input()).expect(201);
    await post(app,{...input(),items:[{...input().items[0],expectedQuantity:9}]}).expect(409);
    expect(create).toHaveBeenCalledOnce();
  });
  it('rejects invalid selectors at the HTTP boundary',async()=>{
    await post(app,{...input(),items:[{...input().items[0],allocationMode:'anything'}]}).expect(400);
    await post(app,{...input(),type:'INBOUND'}).expect(409);
    await post(app,{...input(),items:[{...input().items[0],lotNumber:'EARLY'}]}).expect(409);
    expect(create).not.toHaveBeenCalled();
  });
  it('fails insufficient stock without creating a partial draft',async()=>{
    await post(app,{...input(),items:[{...input().items[0],expectedQuantity:14}]}).expect(409);
    expect(create).not.toHaveBeenCalled();expect(claim).toBeNull();
  });
  it('keeps the legacy manual request valid without a new required field',async()=>{
    const r=await post(app,{type:'OUTBOUND',requestId:id,items:[{productId,locationId,expectedQuantity:2,lotNumber:'LATE',expiryDate:'2099-02-01'}]}).expect(201);
    expect(r.body.items[0].lotNumber).toBe('LATE');expect(claim).toBeNull();
  });
});
