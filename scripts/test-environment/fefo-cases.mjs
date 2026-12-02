import { randomUUID } from 'node:crypto';
// All IO is supplied by the already guarded business runner.
export async function runFefoCases({api,db,c,tokens,location,prefix,check}) {
  const product=await api('FEFO fixture product','MANAGER','POST','/products',{name:prefix+'-FEFO',sku:prefix+'-FEFO',barcode:prefix+'-FEFO'},[201]);
  const local=new Date(Date.now()+7*3600000);const anchor=Date.UTC(local.getUTCFullYear(),local.getUTCMonth(),local.getUTCDate());
  const day=n=>new Date(anchor+n*86400000).toISOString().slice(0,10);
  const lots=[['EXPIRED',day(-1),100],['TODAY',day(0),3],['A-EARLY',day(10),6],['B-EARLY',day(10),4],['LATE',day(30),5],['UNDATED',null,7]];
  for(const[lot,expiry,quantity]of lots)await api(`FEFO receive ${lot}`,'MANAGER','POST','/inventory/receive',{
    productId:product.id,locationId:location.id,lotNumber:prefix+'-'+lot,quantity,idempotencyKey:randomUUID(),...(expiry?{expiryDate:expiry}:{})},[200,201]);
  const auto=quantity=>({type:'OUTBOUND',requestId:randomUUID(),note:prefix+' FEFO',items:[{productId:product.id,locationId:location.id,expectedQuantity:quantity,allocationMode:'FEFO'}]});
  const manual=(lot,quantity)=>({type:'OUTBOUND',requestId:randomUUID(),items:[{productId:product.id,locationId:location.id,expectedQuantity:quantity,
    lotNumber:prefix+'-'+lot,expiryDate:lots.find(l=>l[0]===lot)[1]}]});
  const create=body=>api('FEFO draft','STAFF','POST','/orders/draft',body,[201]);
  const approve=order=>api('FEFO approve','MANAGER','POST',`/orders/${order.id}/review`,{approve:true,idempotencyKey:randomUUID()},[200,201]);
  const cancel=order=>api('FEFO cancel','MANAGER','POST',`/orders/${order.id}/cancel`,{idempotencyKey:randomUUID()});
  const held=await approve(await create(manual('A-EARLY',2)));
  const request=auto(9),planned=await create(request);
  const quantities=Object.fromEntries(planned.items.map(l=>[l.lotNumber.replace(prefix+'-',''),l.expectedQuantity]));
  check('FEFO earliest valid expiry then stable LOT tie',Object.keys(quantities).length===3&&quantities.TODAY===3&&quantities['A-EARLY']===4&&quantities['B-EARLY']===2);
  check('FEFO draft does not reserve stock',await db.orderInventoryReservation.count({where:{orderItemId:{in:planned.items.map(l=>l.id)}}})===0);
  await api('FEFO draft replay','STAFF','POST','/orders/draft',request,[201]);
  await api('FEFO changed replay rejected','STAFF','POST','/orders/draft',{...request,items:[{...request.items[0],expectedQuantity:10}]},[409]);
  check('FEFO replay creates one draft',await db.warehouseOrder.count({where:{id:planned.id}})===1);
  const approved=await approve(planned),key=randomUUID();
  const payload={type:'OUTBOUND',idempotencyKey:key,lines:approved.items.map(l=>({lineId:l.id,actualQuantity:l.expectedQuantity}))};
  await api('FEFO complete multi-LOT','STAFF','POST',`/orders/${planned.id}/confirm`,payload);
  await api('FEFO complete replay','STAFF','POST',`/orders/${planned.id}/confirm`,payload);
  check('FEFO one ledger/reservation per allocated LOT',await db.stockLedger.count({where:{orderId:planned.id}})===3&&
    await db.orderInventoryReservation.count({where:{orderItemId:{in:planned.items.map(l=>l.id)},status:'CONSUMED'}})===3);
  const expired=await db.inventoryItem.findFirst({where:{productId:product.id,lotNumber:prefix+'-EXPIRED'}});
  check('FEFO expired stock untouched',expired.quantityOnHand===100&&expired.quantityReserved===0);
  await cancel(held);
  const all=await create(auto(16));
  check('FEFO uses undated LOT only after dated stock',all.items.find(l=>l.lotNumber===prefix+'-UNDATED')?.expectedQuantity===7&&
    all.items.every(l=>l.lotNumber!==prefix+'-EXPIRED'));
  const ordersBefore=await db.warehouseOrder.count();
  await api('FEFO insufficient unexpired stock','STAFF','POST','/orders/draft',auto(17),[409]);
  check('FEFO insufficient allocation is atomic',await db.warehouseOrder.count()===ordersBefore);
  const expiredManual=await create(manual('EXPIRED',1));
  await api('manual expired LOT review denied','MANAGER','POST',`/orders/${expiredManual.id}/review`,{approve:true,idempotencyKey:randomUUID()},[409]);
  const validManual=await approve(await create(manual('LATE',1)));await cancel(validManual);
  check('manual valid LOT workflow remains available',true);
  const first=await create(auto(10)),second=await create(auto(10));
  const statuses=await Promise.all([first,second].map(async order=>{
    const r=await fetch(c.NEST_API_BASE_URL+`/orders/${order.id}/review`,{method:'POST',headers:{Authorization:`Bearer ${tokens.MANAGER}`,'Content-Type':'application/json'},
      body:JSON.stringify({approve:true,idempotencyKey:randomUUID()})});return r.status;
  }));
  check('concurrent FEFO approvals cannot over-reserve',statuses.filter(s=>s>=200&&s<300).length===1&&statuses.every(s=>[200,201,409].includes(s)),{statuses});
  const winner=statuses[0]<300?first:second;await cancel(winner);
  check('FEFO cancel restores all reservations',(await db.inventoryItem.findMany({where:{productId:product.id}})).every(s=>s.quantityReserved===0));
  const same=auto(4);
  const repeated=await Promise.all([1,2].map(()=>fetch(c.NEST_API_BASE_URL+'/orders/draft',{method:'POST',headers:{Authorization:`Bearer ${tokens.STAFF}`,'Content-Type':'application/json'},body:JSON.stringify(same)})));
  check('concurrent FEFO request ID has one order',repeated.every(r=>r.status===201)&&await db.warehouseOrder.count({where:{id:same.requestId}})===1);
  check('FEFO actual inventory invariant',(await db.inventoryItem.findMany({where:{productId:product.id}})).every(s=>s.quantityOnHand>=s.quantityReserved&&s.quantityReserved>=0));
  const pools=[];
  for(let n=0;n<4;n++) {
    const p=await api('concurrent FEFO pool product','MANAGER','POST','/products',{name:prefix+'-POOL-'+n,sku:prefix+'-POOL-'+n,barcode:prefix+'-POOL-'+n},[201]);
    await api('concurrent FEFO pool stock','MANAGER','POST','/inventory/receive',{productId:p.id,locationId:location.id,lotNumber:'POOL',quantity:5,idempotencyKey:randomUUID()},[200,201]);
    pools.push({...auto(1),items:[{productId:p.id,locationId:location.id,expectedQuantity:1,allocationMode:'FEFO'}]});
  }
  const drafts=await Promise.all(pools.map(body=>fetch(c.NEST_API_BASE_URL+'/orders/draft',{method:'POST',headers:{Authorization:`Bearer ${tokens.STAFF}`,'Content-Type':'application/json'},body:JSON.stringify(body)})));
  const codes=await db.warehouseOrder.findMany({where:{id:{in:pools.map(p=>p.requestId)}},select:{orderCode:true}});
  check('concurrent distinct FEFO pools receive unique order codes',drafts.every(r=>r.status===201)&&codes.length===4&&new Set(codes.map(o=>o.orderCode)).size===4,{statuses:drafts.map(r=>r.status)});
}
