import { createServer } from 'node:http';
import { readFile, realpath } from 'node:fs/promises';
import { resolve, extname, sep } from 'node:path';
import { config, assertStack } from './environment.mjs';
config();assertStack();
const base=await realpath(process.argv[2] || 'build/web');
createServer(async(req,res)=>{
  try {
    if(!['GET','HEAD'].includes(req.method)){res.writeHead(405).end();return;}
    let target=resolve(base,'.'+decodeURIComponent(new URL(req.url,'http://127.0.0.1').pathname));
    if(target===base)target=resolve(base,'index.html');
    target=await realpath(target);
    if(!target.startsWith(base+sep)){res.writeHead(403).end();return;}
    res.setHeader('Content-Type',({'.html':'text/html','.js':'text/javascript','.json':'application/json','.css':'text/css','.wasm':'application/wasm','.svg':'image/svg+xml','.png':'image/png'})[extname(target)]||'application/octet-stream');
    res.end(req.method==='HEAD'?undefined:await readFile(target));
  }catch{res.writeHead(404).end();}
}).listen(8181,'127.0.0.1',()=>console.log('Local test Web listening on 127.0.0.1:8181'));
