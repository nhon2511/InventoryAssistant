// Reproducible synthetic demo fixtures; never refill existing balances or reset data.
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {config,assertStack,runtime,auth,save} from './environment.mjs';
const c=config();assertStack();
const {email,password}=JSON.parse(readFileSync(resolve(runtime,'.env.accounts.json'))).MANAGER;
const session=await auth('token?grant_type=password',{email,password});
async function api(method,path,body){
  const r=await fetch(c.NEST_API_BASE_URL+path,{method,headers:{Authorization:`Bearer ${session.access_token}`,'Content-Type':'application/json'},
    body:body?JSON.stringify(body):undefined,signal:AbortSignal.timeout(15000)});
  if(!r.ok)throw Error(`Synthetic demo seed HTTP ${r.status}`);
  const data=await r.json();return data.data;
}
const sku='DEMO04-CAFE',barcode='DEMO04-CAFE',locationBarcode='DEMO04-A-01-01';
let product=(await api('GET','/products')).find(p=>p.sku===sku);
if(!product)product=await api('POST','/products',{name:'Cà phê demo giả lập',sku,barcode,unit:'hộp',minSafetyStock:5});
if(product.barcode!==barcode)throw Error('Demo fixture identity conflict; existing data preserved');
let location=(await api('GET','/locations')).find(l=>l.locationBarcode===locationBarcode);
if(!location)location=await api('POST','/locations',{zoneCode:'DEMO04',aisleCode:'A',rackCode:'01',binCode:'01',locationBarcode});
const lots=[['DEMO04-EARLY','2030-01-31',10],['DEMO04-LATE','2030-12-31',20],['DEMO04-EXPIRED','2020-01-01',3],['DEMO04-UNDATED',null,5]];
let createdLots=0;
for(const[lotNumber,expiryDate,quantity]of lots){
  const stock=(await api('GET','/inventory/stock')).filter(s=>s.productId===product.id&&s.locationId===location.id&&s.lotNumber===lotNumber);
  if(stock.length>1)throw Error('Ambiguous demo LOT; no automatic correction');
  if(stock.length){
    if((stock[0].expiryDate?.slice(0,10)??null)!==expiryDate)throw Error('Demo expiry conflict; existing data preserved');
    continue;
  }
  await api('POST','/inventory/receive',{productId:product.id,locationId:location.id,lotNumber,...(expiryDate?{expiryDate}:{}),quantity,
    idempotencyKey:'demo04-fixture-v1/'+lotNumber});
  createdLots++;
}
const stock=(await api('GET','/inventory/stock')).filter(s=>s.productId===product.id&&s.locationId===location.id);
const result={observedAt:new Date().toISOString(),synthetic:true,sku,locationBarcode,createdLots,
  lots:stock.length,onHand:stock.reduce((n,s)=>n+s.quantityOnHand,0),reserved:stock.reduce((n,s)=>n+s.quantityReserved,0)};
save('.env.demo04-fixtures.json',{productId:product.id,locationId:location.id,...result});
console.log(JSON.stringify(result));
