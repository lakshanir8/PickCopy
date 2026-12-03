import fs from 'fs'; import path from 'path';
const root=process.argv[2]; let bad=0;
const app=fs.readFileSync(root+'/app.js','utf8');
const imp=[...app.matchAll(/import\('([^']+)'\)/g)].map(m=>m[1]);
const bfile=imp.find(p=>p.includes('bindings'));
const bpath=path.join(root,bfile); if(!fs.existsSync(bpath)){console.log('FAIL missing',bfile);bad++}
const bsrc=fs.readFileSync(bpath,'utf8');
for(const m of bsrc.matchAll(/from "(\.[^"]+)"/g)){const p=path.join(path.dirname(bpath),m[1]); if(!fs.existsSync(p)){console.log('FAIL unresolved',m[1]);bad++}}
const exp=new Set([...bsrc.matchAll(/export function (\w+)/g)].map(m=>m[1]));
const used=new Set([...app.matchAll(/\bapi\.(\w+)/g)].map(m=>m[1]));
for(const u of used) if(!exp.has(u)){console.log('FAIL not exported',u);bad++}
const html=fs.readFileSync(root+'/index.html','utf8');
const bare=[...bsrc.matchAll(/from "(@[^"]+|[^."/][^"]*)"/g)].map(m=>m[1]);
for(const b of new Set(bare)) if(!html.includes('"'+b+'"')){console.log('FAIL no importmap for',b);bad++}
console.log('bindings:',bfile,'used methods:',[...used].join(','),'bare imports:',[...new Set(bare)].join(','));
console.log(bad?'MODCHECK FAIL':'MODCHECK PASS'); process.exit(bad?1:0)
