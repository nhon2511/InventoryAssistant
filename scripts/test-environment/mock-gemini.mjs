// Deterministic provider fixture, never a Gemini live result or authentication bypass.
import {registerHooks} from 'node:module';
import {config,assertStack} from './environment.mjs';
config();assertStack();
if(process.env.WMS_DEMO_GEMINI_MOCK!=='smartwms-business-e2e-01')throw Error('Explicit isolated mock target required');
const source=`export class GoogleGenAI {
  constructor(){this.models={generateContent:async request=>{
    const text=request.contents?.[0]?.parts?.[0]?.text??'';
    if(text.includes('MOCK_RATE_LIMIT'))throw {status:429,message:'Synthetic demo rate limit'};
    if(request.config?.systemInstruction){
      const name=text.match(/QA05-[A-Z0-9-]+/)?.[0]??'NO-MATCH';
      const create=/Tạo phiếu|tạo phiếu/.test(text);
      return {text:JSON.stringify({intent:create?'create_order':'query_stock',confidence:0.99,
        entities:{product_name:name,sku:name,location:name+'-A-R-B',quantity:'2',type:'INBOUND'}}),modelVersion:'mock-demo-qa05'};
    }
    return {text:'MOCK Gemini: truy vấn đã đọc dữ liệu PostgreSQL Local; đây là phản hồi giả lập xác định, không phải Gemini live.',modelVersion:'mock-demo-qa05'};
  }};}
}`;
registerHooks({resolve(specifier,context,next){return specifier==='@google/genai'?{url:'wms-demo:gemini',shortCircuit:true}:next(specifier,context);},
  load(url,context,next){return url==='wms-demo:gemini'?{format:'module',source,shortCircuit:true}:next(url,context);}});
