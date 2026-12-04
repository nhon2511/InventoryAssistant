import { readFileSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { root, runtime, config, assertStack, auth, save } from './environment.mjs';
import { runFefoCases } from './fefo-cases.mjs';

const c=config(); assertStack();
const {PrismaClient}=createRequire(resolve(root,'backend/package.json'))('@prisma/client');
const db=new PrismaClient({datasources:{db:{url:c.DATABASE_URL}},log:[]});
const accounts=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json')));
const tokens={}, results=[];
const prefix=`BIZ-${Date.now()}`;
function check(label,pass,details={}) { results.push({label,pass,...details});console.log(JSON.stringify(results.at(-1))); }
async function api(label,role,method,path,body,expected=[200]) {
  const r=await fetch(c.NEST_API_BASE_URL+path,{method,headers:{'Content-Type':'application/json',
    ...(tokens[role]?{Authorization:`Bearer ${tokens[role]}`}:{})},body:body?JSON.stringify(body):undefined,signal:AbortSignal.timeout(15000)});
  const b=r.status===204?{}:await r.json();
  check(label,expected.includes(r.status),{status:r.status});
  if(!expected.includes(r.status)) throw Error(`Unexpected HTTP ${r.status}: ${label}`);
  return b.data;
}
async function draft(type,items,role='STAFF') {
  return api(`${type} draft`,role,'POST','/orders/draft',{type,requestId:randomUUID(),note:prefix,items},[201]);
}
async function approve(order) {
  return api('manager approve','MANAGER','POST',`/orders/${order.id}/review`,{approve:true,idempotencyKey:randomUUID()},[200,201]);
}
async function complete(order,role='STAFF',extra={}) {
  const payload={type:order.type,idempotencyKey:randomUUID(),lines:order.items.map(x=>({lineId:x.id,actualQuantity:x.expectedQuantity})),...extra};
  await api('complete order',role,'POST',`/orders/${order.id}/confirm`,payload);
  return payload;
}
try {
  for(const role of ['ADMIN','MANAGER','STAFF']) {
    const session=await auth('token?grant_type=password',{email:accounts[role].email,password:accounts[role].password});
    tokens[role]=session.access_token;
    const r=await api(`resolved ${role}`,role,'GET','/auth/me/role');check(`DB-backed ${role}`,r.role===role);
  }
  await api('missing JWT','NONE','GET','/products',undefined,[401]);
  tokens.BAD='aaa.bbb.ccc';await api('invalid JWT','BAD','GET','/products',undefined,[401]);
  await api('STAFF create forbidden','STAFF','POST','/products',{name:prefix,sku:prefix,barcode:prefix},[403]);
  const p=await api('product create','MANAGER','POST','/products',{name:prefix,sku:prefix,barcode:prefix,unit:'Pcs'},[201]);
  await api('product update','MANAGER','PUT',`/products/${p.id}`,{name:prefix+' updated'});
  check('product update versus DB',(await db.product.findUnique({where:{id:p.id}})).name===prefix+' updated');
  await api('duplicate product conflict','MANAGER','POST','/products',{name:prefix,sku:prefix,barcode:prefix},[409]);
  const disposable=await api('disposable product','ADMIN','POST','/products',{name:prefix+'-delete',sku:prefix+'-delete',barcode:prefix+'-delete'},[201]);
  await api('MANAGER delete forbidden','MANAGER','DELETE',`/products/${disposable.id}`,undefined,[403]);
  await api('ADMIN deletes unreferenced product','ADMIN','DELETE',`/products/${disposable.id}`,undefined,[204]);
  check('product delete versus DB',await db.product.count({where:{id:disposable.id}})===0);
  const locationData={zoneCode:prefix,aisleCode:'A',rackCode:'R',binCode:'B',locationBarcode:prefix};
  const l=await api('location create','MANAGER','POST','/locations',locationData,[201]);
  await api('location update','MANAGER','PUT',`/locations/${l.id}`,{binCode:'B2'});
  await api('location unique barcode','MANAGER','POST','/locations',locationData,[409]);
  const ld=await api('disposable location','ADMIN','POST','/locations',{...locationData,locationBarcode:prefix+'-delete'},[201]);
  await api('location delete','ADMIN','DELETE',`/locations/${ld.id}`,undefined,[204]);
  check('location update versus DB',(await db.location.findUnique({where:{id:l.id}})).binCode==='B2');
  const early={productId:p.id,locationId:l.id,lotNumber:prefix+'-EARLY',expiryDate:'2027-01-01',expectedQuantity:30};
  const late={...early,lotNumber:prefix+'-LATE',expiryDate:'2027-06-01',expectedQuantity:20};
  for(const line of [early,late]) {
    const order=await draft('INBOUND',[line]);
    check('draft does not change stock',await db.stockLedger.count({where:{orderId:order.id}})===0);
    await api('STAFF cannot approve','STAFF','POST',`/orders/${order.id}/review`,{approve:true,idempotencyKey:randomUUID()},[403]);
    const approved=await approve(order); const payload=await complete(approved);
    const count=await db.stockLedger.count({where:{orderId:order.id}});
    await api('confirm replay','STAFF','POST',`/orders/${order.id}/confirm`,payload);
    check('confirm replay ledger once',count===1 && await db.stockLedger.count({where:{orderId:order.id}})===1);
    await api('confirm key payload conflict','STAFF','POST',`/orders/${order.id}/confirm`,{...payload,lines:payload.lines.map(x=>({...x,actualQuantity:x.actualQuantity-1}))},[409]);
  }
  check('two LOT/HSD identities preserved',(await db.inventoryItem.findMany({where:{productId:p.id}})).length===2);
  const outbound=await approve(await draft('OUTBOUND',[{...early,expectedQuantity:5}]));
  let item=await db.inventoryItem.findFirst({where:{productId:p.id,lotNumber:early.lotNumber}});
  check('reservation versus DB',item.quantityOnHand===30 && item.quantityReserved===5);
  await complete(outbound);
  item=await db.inventoryItem.findUnique({where:{id:item.id}});
  check('outbound stock/reservation/ledger',item.quantityOnHand===25 && item.quantityReserved===0 &&
    await db.orderInventoryReservation.count({where:{orderItemId:outbound.items[0].id,status:'CONSUMED'}})===1);
  const cancel=await approve(await draft('OUTBOUND',[{...early,expectedQuantity:3}]));
  await api('cancel confirmed','MANAGER','POST',`/orders/${cancel.id}/cancel`,{idempotencyKey:randomUUID()});
  check('cancel releases reservation',(await db.inventoryItem.findUnique({where:{id:item.id}})).quantityReserved===0);
  const badLot=await draft('OUTBOUND',[{...early,expiryDate:'2028-01-01',expectedQuantity:1}]);
  await api('HSD mismatch rejected','MANAGER','POST',`/orders/${badLot.id}/review`,{approve:true,idempotencyKey:randomUUID()},[409]);
  const rollback=await draft('OUTBOUND',[{...early,expectedQuantity:2},{...late,expectedQuantity:100}]);
  await api('multi-line reservation rollback','MANAGER','POST',`/orders/${rollback.id}/review`,{approve:true,idempotencyKey:randomUUID()},[409]);
  check('no partial reservation on failed transaction',await db.orderInventoryReservation.count({where:{orderItemId:{in:rollback.items.map(x=>x.id)}}})===0 &&
    (await db.warehouseOrder.findUnique({where:{id:rollback.id}})).status==='PENDING');
  await api('stock below available rejected','MANAGER','POST','/inventory/ship',{productId:p.id,locationId:l.id,lotNumber:early.lotNumber,quantity:100,idempotencyKey:randomUUID()},[422]);
  await api('STAFF count forbidden','STAFF','POST','/warehouse/counts',{inventoryItemId:item.id,expectedOnHand:25,countedQuantity:26,reason:prefix,idempotencyKey:randomUUID()},[403]);
  const countPayload={inventoryItemId:item.id,expectedOnHand:25,countedQuantity:26,reason:prefix,idempotencyKey:randomUUID()};
  await api('stocktake adjustment','MANAGER','POST','/warehouse/counts',countPayload);
  await api('stocktake replay','MANAGER','POST','/warehouse/counts',countPayload);
  check('stocktake once and audit reason',(await db.inventoryItem.findUnique({where:{id:item.id}})).quantityOnHand===26 &&
    await db.stockLedger.count({where:{inventoryItemId:item.id,transactionType:'ADJUSTMENT',note:`STOCKTAKE: ${prefix}`}})===1);
  await api('stale count rejected','MANAGER','POST','/warehouse/counts',{...countPayload,idempotencyKey:randomUUID()},[409]);
  const override=await approve(await draft('INBOUND',[{...early,expectedQuantity:1}]));
  await complete(override,'ADMIN',{adminOverrideReason:prefix});
  check('ADMIN override audit versus DB',await db.orderAdminOverrideAudit.count({where:{orderId:override.id,actorId:accounts.ADMIN.id,reason:prefix}})===1);
  const managerOrder=await draft('INBOUND',[{...early,expectedQuantity:1}],'MANAGER');
  await api('STAFF cross-owner order hidden','STAFF','GET',`/orders/${managerOrder.id}`,undefined,[404]);
  const cp=await api('concurrency fixture product','MANAGER','POST','/products',{name:prefix+'-CP',sku:prefix+'-CP',barcode:prefix+'-CP'},[201]);
  const movement={productId:cp.id,locationId:l.id,lotNumber:prefix+'-CP',quantity:10,idempotencyKey:randomUUID()};
  await api('concurrency stock receive','MANAGER','POST','/inventory/receive',movement,[200,201]);
  const race=await Promise.all([1,2].map(async()=>{
    const r=await fetch(c.NEST_API_BASE_URL+'/inventory/ship',{method:'POST',headers:{Authorization:`Bearer ${tokens.MANAGER}`,'Content-Type':'application/json'},body:JSON.stringify({...movement,quantity:7,idempotencyKey:randomUUID()})});return r.status;
  }));
  check('concurrent ship prevents oversell',race.filter(x=>x>=200&&x<300).length===1 && race.every(x=>[200,201,409,422].includes(x)),{statuses:race});
  check('concurrent stock versus DB',(await db.inventoryItem.findFirst({where:{productId:cp.id}})).quantityOnHand===3);
  const duplicate={...movement,quantity:2,idempotencyKey:randomUUID()};
  const concurrentReplay=await Promise.all([1,2].map(()=>fetch(c.NEST_API_BASE_URL+'/inventory/receive',{method:'POST',headers:{Authorization:`Bearer ${tokens.MANAGER}`,'Content-Type':'application/json'},body:JSON.stringify(duplicate)})));
  check('concurrent same-key one effect',concurrentReplay.every(r=>r.ok)&&
    (await db.inventoryItem.findFirst({where:{productId:cp.id}})).quantityOnHand===5,
    {statuses:concurrentReplay.map(r=>r.status)});
  const ledger=await api('ledger read','STAFF','GET',`/warehouse/ledger?productId=${p.id}`);
  check('ledger API versus DB',ledger.length===await db.stockLedger.count({where:{productId:p.id}}));
  let appendOnly=false;
  try { await db.stockLedger.updateMany({where:{productId:p.id},data:{note:'forbidden'}}); } catch { appendOnly=true; }
  check('ledger rejects direct mutation trigger',appendOnly);
  const report=await api('report read','MANAGER','GET','/warehouse/reports');
  const dashboard=await api('dashboard read','MANAGER','GET','/warehouse/dashboard');
  const sum=await db.inventoryItem.aggregate({_sum:{quantityOnHand:true,quantityReserved:true}});
  check('dashboard versus actual DB',dashboard.totalStockQuantity===sum._sum.quantityOnHand && dashboard.totalReserved===sum._sum.quantityReserved);
  check('report totals versus actual DB',report.reduce((n,x)=>n+x.totalOnHand,0)===sum._sum.quantityOnHand);
  await api('referenced product delete blocked','ADMIN','DELETE',`/products/${p.id}`,undefined,[409]);
  // Synthetic, reviewed preview mapped to the same order contract as Flutter.
  const reviewedDraft = {
    type: 'INBOUND',
    requestId: randomUUID(),
    items: [{ productId: p.id, locationId: l.id, expectedQuantity: 2 }],
  };
  const draftCount = await db.warehouseOrder.count();
  const stockBefore = await db.inventoryItem.aggregate({ _sum: { quantityOnHand: true } });
  const saved = await api('save reviewed AI preview', 'STAFF', 'POST', '/orders/draft', reviewedDraft, [201]);
  const replay = await api('replay reviewed AI preview', 'STAFF', 'POST', '/orders/draft', reviewedDraft, [201]);
  check('reviewed AI draft persists once without inventory mutation',
    saved.id === reviewedDraft.requestId && replay.id === saved.id &&
    await db.warehouseOrder.count() === draftCount + 1 &&
    (await db.inventoryItem.aggregate({ _sum: { quantityOnHand: true } }))._sum.quantityOnHand === stockBefore._sum.quantityOnHand);
  const reviewable = await api('reviewed AI draft detail', 'STAFF', 'GET', `/orders/${saved.id}`);
  check('reviewed AI draft uses reviewable workflow state', reviewable.status === 'PENDING');
  await complete(await approve(reviewable));
  check('reviewed AI draft completes through normal order workflow',
    (await db.warehouseOrder.findUnique({ where: { id: saved.id } })).status === 'COMPLETED');
  const rls=await fetch(c.SUPABASE_URL+'/rest/v1/products',{method:'POST',headers:{apikey:c.SUPABASE_ANON_KEY,Authorization:`Bearer ${tokens.STAFF}`,'Content-Type':'application/json'},
    body:JSON.stringify({name:prefix+'-RLS',sku:prefix+'-RLS',barcode:prefix+'-RLS'})});
  check('RLS denies STAFF direct product writes',[401,403].includes(rls.status),{status:rls.status});
  check('non-negative DB constraints',await db.inventoryItem.count({where:{OR:[{quantityOnHand:{lt:0}},{quantityReserved:{lt:0}}]}})===0);
  await runFefoCases({api,db,c,tokens,location:l,prefix,check});
  save('.env.business-fixtures.json',{prefix,product:p,location:l,early,late});
} catch(error) { check('business run interrupted',false,{reason:error.message.startsWith('Unexpected HTTP')?error.message:'sanitized local test failure'}); }
finally { await db.$disconnect(); save('.env.business-results.json',{observedAt:new Date().toISOString(),prefix,results}); }
if(results.some(x=>!x.pass)) process.exitCode=1;
