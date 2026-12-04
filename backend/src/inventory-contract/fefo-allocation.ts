export interface FefoStock {
  id: string;
  productId: string;
  locationId: string;
  lotNumber: string | null;
  expiryDate: Date | null;
  quantityOnHand: number;
  quantityReserved: number;
}
export interface AllocationLine {
  productId: string;
  locationId?: string | null;
  lotNumber?: string | null;
  expiryDate?: string | null;
  expectedQuantity: number;
  allocationMode?: 'MANUAL' | 'FEFO';
}

export function warehouseDate(now: Date): string {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Ho_Chi_Minh',
    year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(now);
  const get = (type: string) => parts.find(p => p.type === type)!.value;
  return `${get('year')}-${get('month')}-${get('day')}`;
}
export function expiredLot(expiry: Date | null, today: string): boolean {
  return expiry !== null && expiry.toISOString().slice(0, 10) < today;
}
const compare = (a: string, b: string) => a < b ? -1 : a > b ? 1 : 0;
const dateKey = (date: Date | null) => date?.toISOString().slice(0, 10) ?? null;

/** Pure allocation plan. Actual reservation remains an atomic review operation. */
export function allocateFefo(stock: FefoStock[], quantity: number, today: string) {
  if (!Number.isInteger(quantity) || quantity < 1 || quantity > 2147483647)
    throw Error('Invalid FEFO quantity');
  const eligible = stock.filter(s => !expiredLot(s.expiryDate, today) &&
    Number.isInteger(s.quantityOnHand) && Number.isInteger(s.quantityReserved) &&
    s.quantityReserved >= 0 && s.quantityOnHand > s.quantityReserved)
    .sort((a,b) => compare(dateKey(a.expiryDate) ?? '9999-99-99', dateKey(b.expiryDate) ?? '9999-99-99') ||
      compare(a.lotNumber ?? '\uffff',b.lotNumber ?? '\uffff') || compare(a.id,b.id));
  let remaining = quantity;
  const plan: Array<{ stock: FefoStock; quantity: number }> = [];
  for (const item of eligible) {
    const used = Math.min(remaining,item.quantityOnHand-item.quantityReserved);
    plan.push({stock:item,quantity:used});remaining-=used;
    if (!remaining) break;
  }
  if (remaining) throw Error('Insufficient unexpired available stock for FEFO');
  return plan;
}

/** Accounts for all lines of this order before coalescing one line per LOT. */
export function expandFefoLines(lines: AllocationLine[], stock: FefoStock[], today: string): AllocationLine[] {
  const pools = new Set(lines.filter(l=>l.allocationMode==='FEFO').map(l=>`${l.productId}:${l.locationId}`));
  const working = stock.map(s=>({...s}));
  const identities=working.map(s=>JSON.stringify([s.productId,s.locationId,s.lotNumber]));
  if(new Set(identities).size!==identities.length)throw Error('Ambiguous LOT identity requires warehouse correction');
  const result: AllocationLine[] = [];
  for (const line of lines.filter(l=>l.allocationMode!=='FEFO')) {
    result.push({...line,allocationMode:undefined});
    if (!pools.has(`${line.productId}:${line.locationId}`)) continue;
    const matches=working.filter(s=>s.productId===line.productId&&s.locationId===line.locationId&&s.lotNumber===(line.lotNumber??null));
    if (matches.length!==1 || expiredLot(matches[0].expiryDate,today) ||
      dateKey(matches[0].expiryDate)!==(line.expiryDate?new Date(line.expiryDate).toISOString().slice(0,10):null) ||
      matches[0].quantityOnHand-matches[0].quantityReserved<line.expectedQuantity)
      throw Error('Invalid or unavailable manual LOT in FEFO order');
    matches[0].quantityReserved+=line.expectedQuantity;
  }
  for (const line of lines.filter(l=>l.allocationMode==='FEFO')) {
    if (!line.locationId || line.lotNumber != null || line.expiryDate != null)
      throw Error('FEFO requires a location and no manually specified LOT/HSD');
    for (const allocation of allocateFefo(working.filter(s=>s.productId===line.productId&&s.locationId===line.locationId),line.expectedQuantity,today)) {
      result.push({productId:line.productId,locationId:line.locationId,lotNumber:allocation.stock.lotNumber,
        expiryDate:dateKey(allocation.stock.expiryDate),expectedQuantity:allocation.quantity});
      allocation.stock.quantityReserved+=allocation.quantity;
    }
  }
  const combined=new Map<string,AllocationLine>();
  for (const line of result) {
    const key=JSON.stringify([line.productId,line.locationId,line.lotNumber??null,line.expiryDate??null]);
    const previous=combined.get(key);
    const quantity=(previous?.expectedQuantity??0)+line.expectedQuantity;
    if (!Number.isInteger(quantity)||quantity<1||quantity>2147483647) throw Error('Invalid combined FEFO quantity');
    combined.set(key,{...line,expectedQuantity:quantity});
  }
  return [...combined.values()];
}
