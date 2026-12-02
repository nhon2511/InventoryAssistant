import { allocateFefo, expandFefoLines, warehouseDate, type FefoStock } from './fefo-allocation.js';
const item=(id:string,expiry:string|null,onHand=10,reserved=0,lot=id):FefoStock=>({id,productId:'p',locationId:'l',lotNumber:lot,
  expiryDate:expiry?new Date(expiry):null,quantityOnHand:onHand,quantityReserved:reserved});
describe('FEFO business policy',()=>{
  it('fails closed on ambiguous legacy null-LOT identities',()=>{
    expect(()=>expandFefoLines([{productId:'p',locationId:'l',expectedQuantity:1,allocationMode:'FEFO'}],
      [{...item('one',null),lotNumber:null},{...item('two',null),lotNumber:null}],'2026-12-02')).toThrow('Ambiguous');
  });
  it('uses warehouse day across UTC midnight and treats expiry today as valid',()=>{
    expect(warehouseDate(new Date('2026-12-01T18:00:00Z'))).toBe('2026-12-02');
    expect(allocateFefo([item('today','2026-12-02'),item('old','2026-12-01')],1,'2026-12-02')[0].stock.id).toBe('today');
  });
  it('splits across lots in expiry order and subtracts existing reservations',()=>{
    const plan=allocateFefo([item('late','2027-02-01'),item('early','2027-01-01',10,7)],8,'2026-12-02');
    expect(plan.map(p=>[p.stock.id,p.quantity])).toEqual([['early',3],['late',5]]);
  });
  it('excludes expired lots even when they hold enough stock',()=>{
    expect(()=>allocateFefo([item('old','2026-12-01',999)],1,'2026-12-02')).toThrow('Insufficient');
  });
  it('places undated lots last',()=>{
    expect(allocateFefo([item('undated',null),item('dated','2027-01-01')],12,'2026-12-02')
      .map(p=>[p.stock.id,p.quantity])).toEqual([['dated',10],['undated',2]]);
  });
  it('uses stable LOT then ID ordering when expiry ties',()=>{
    const stocks=[item('2','2027-01-01',2,0,'B'),item('3','2027-01-01',2,0,'A'),item('1','2027-01-01',2,0,'A')];
    expect(allocateFefo(stocks,5,'2026-12-02').map(p=>p.stock.id)).toEqual(['1','3','2']);
  });
  it.each([0,-1,1.5,2147483648])('rejects invalid quantity %s',quantity=>{
    expect(()=>allocateFefo([item('a',null)],quantity,'2026-12-02')).toThrow('Invalid');
  });
  it('does not consume the same virtual availability twice across request lines',()=>{
    const stock=[item('a','2027-01-01'),item('b','2027-02-01')];
    const request={productId:'p',locationId:'l',expectedQuantity:8,allocationMode:'FEFO' as const};
    expect(expandFefoLines([request,request],stock,'2026-12-02').map(l=>[l.lotNumber,l.expectedQuantity])).toEqual([['a',10],['b',6]]);
    expect(stock[0].quantityReserved).toBe(0);
  });
  it('preserves a valid manual choice and deducts it before auto allocation',()=>{
    const lines=expandFefoLines([{productId:'p',locationId:'l',lotNumber:'a',expiryDate:'2027-01-01',expectedQuantity:7},
      {productId:'p',locationId:'l',expectedQuantity:8,allocationMode:'FEFO'}],[item('a','2027-01-01'),item('b','2027-02-01')],'2026-12-02');
    expect(lines.map(l=>[l.lotNumber,l.expectedQuantity])).toEqual([['a',10],['b',5]]);
  });
  it('rejects conflicting auto/manual selectors',()=>{
    expect(()=>expandFefoLines([{productId:'p',locationId:'l',expectedQuantity:1,lotNumber:'a',allocationMode:'FEFO'}],[item('a',null)],'2026-12-02')).toThrow('no manually');
  });
});
