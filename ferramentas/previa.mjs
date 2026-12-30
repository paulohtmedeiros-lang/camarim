// Mostra os visuais no PC, com o mesmo núcleo que roda no iPhone.
// node ferramentas/previa.mjs <pasta com q%03d.jpg> <pasta de saída> <visuais ou "todos"> <quadros> [passo a gravar] [moldura]
import fs from 'node:fs'; import path from 'node:path'; import { spawn } from 'node:child_process'; import http from 'node:http';
const [,, ENT, SAI, QUAIS = 'todos', N = '45', GRAVA = '0', MOLD = 'deitado', FALHA = '0', OLHO = '0'] = process.argv;
const raiz = path.resolve(import.meta.dirname, '..');
const J = JSON.parse(fs.readFileSync(raiz + '/Resources/visuais.json', 'utf8')), nuc = fs.readFileSync(raiz + '/Sources/Filme/Nucleo.h', 'utf8');
// confere que a ordem do JSON bate com os números do núcleo
const D = Object.fromEntries([...nuc.matchAll(/#define (\w+) (\d+)/g)].map(m => [m[1], +m[2]]));
const nomeDef = s => ({ tomR: 'TOM_R', tomG: 'TOM_G', tomB: 'TOM_B', altasR: 'ALTAS_R', altasG: 'ALTAS_G', altasB: 'ALTAS_B', focoIR: 'FOCO_IR', peleIR: 'PELE_IR' }[s] || s.replace(/([A-Z])/g, '_$1').toUpperCase());
J.ordem.forEach((k, i) => { if (D[nomeDef(k)] !== 16 + i) throw `ordem errada: ${k}` });
for (const v of J.visuais) for (const k in v.p) if (!J.ordem.includes(k)) throw `parâmetro desconhecido ${k} em ${v.id}`;
const lista = J.visuais.filter(v => QUAIS == 'todos' || QUAIS.split(',').includes(v.id)); fs.mkdirSync(SAI, { recursive: true });
const pag = `<!doctype html><canvas id=c></canvas><script>window.onerror=(m,u,l,k,e)=>{window.falhou=m+' '+l+':'+k+' '+(e&&e.stack)};</script><script>
const J=${JSON.stringify(J)},D=${JSON.stringify(D)},MOLD='${MOLD}',FAL=${+FALHA},OLH=${+OLHO};
const g=c.getContext('webgl2',{preserveDrawingBuffer:true});g.getExtension('EXT_color_buffer_float');
const cab='#version 300 es\\nprecision highp float;precision highp int;precision highp sampler2D;\\n#define FN\\n#define TEX sampler2D\\n#define PAR(p) float p[64]\\n#define LOD(t,u,l) textureLod(t,u,l)\\n#define PTO(t,u,l) texelFetch(t,ivec2(clamp(u,0.0,0.99999)*vec2(textureSize(t,int(l)))),int(l))\\nuniform float P[64];uniform sampler2D a,b,d;in vec2 uv;out vec4 o;\\n'+${JSON.stringify(nuc)};
const VS='#version 300 es\\nout vec2 uv;uniform float vira;void main(){vec2 q=vec2(gl_VertexID&1,gl_VertexID>>1);uv=vec2(q.x,vira>.5?1.-q.y:q.y);gl_Position=vec4(q*2.-1.,0,1);}';
const prog=f=>{const p=g.createProgram();for(const[t,s]of[[g.VERTEX_SHADER,VS],[g.FRAGMENT_SHADER,cab+f]]){const h=g.createShader(t);g.shaderSource(h,s);g.compileShader(h);if(!g.getShaderParameter(h,g.COMPILE_STATUS))throw Error(g.getShaderInfoLog(h));g.attachShader(p,h)}g.linkProgram(p);return p};
let PS,erro='';try{PS=[prog('void main(){o=passoSinal(a,uv,P);}'),prog('void main(){o=passoTempo(a,b,uv,P);}'),prog('void main(){o=passoFita(a,b,d,uv,P);}')]}catch(e){erro=String(e)}
const tex=(w,h,mip)=>{const t=g.createTexture();g.bindTexture(g.TEXTURE_2D,t);const n=mip?6:1;g.texStorage2D(g.TEXTURE_2D,n,mip?g.RGBA16F:g.RGBA8,w,h);g.texParameteri(g.TEXTURE_2D,g.TEXTURE_MIN_FILTER,mip?g.LINEAR_MIPMAP_LINEAR:g.LINEAR);g.texParameteri(g.TEXTURE_2D,g.TEXTURE_MAG_FILTER,g.LINEAR);g.texParameteri(g.TEXTURE_2D,g.TEXTURE_WRAP_S,g.CLAMP_TO_EDGE);g.texParameteri(g.TEXTURE_2D,g.TEXTURE_WRAP_T,g.CLAMP_TO_EDGE);return t};
const fb=g.createFramebuffer();let S;
window.prepara=(id,cw,ch)=>{const v=J.visuais.find(x=>x.id==id),em=ch>cw;const Q=J.quadros.find(x=>x.id==MOLD);if(!Q)throw Error('quadro '+MOLD);const W=Q.l,H=Q.a,ca=Q.conteudo;
 const menor=v.linhas,m16=x=>Math.max(16,Math.round(x/16)*16),bw=m16(ca<1?menor:menor*ca),bh=m16(ca<1?menor/ca:menor);
 const P=new Float32Array(64);P[D.LARG_S]=W;P[D.ALT_S]=H;P[D.LARG_B]=bw;P[D.ALT_B]=bh;const a=cw/ch;P[D.ESC_X]=Math.min(1,ca/a);P[D.ESC_Y]=Math.min(1,a/ca);const s=W/H;P[D.MOLD_X]=Math.max(1,s/ca);P[D.MOLD_Y]=Math.max(1,ca/s);P[D.ESPELHO]=1;P[D.FALHA]=FAL;P[D.OLHO]=OLH;
 J.ordem.forEach((k,i)=>P[16+i]=v.p[k]??J.padrao[k]??0);c.width=W;c.height=H;
 S={v,P,W,H,bw,bh,n:0,cam:tex(cw,ch,0),baixo:tex(bw,bh,1),ac:[tex(bw,bh,1),tex(bw,bh,1)],osd:tex(Math.round(W/P[D.MOLD_X]),Math.round(H/P[D.MOLD_Y]),0)};
 const k=document.createElement('canvas');k.width=Math.round(W/P[D.MOLD_X]);k.height=Math.round(H/P[D.MOLD_Y]);if(window.osd)osd(k,v);g.bindTexture(g.TEXTURE_2D,S.osd);g.pixelStorei(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL,true);g.texSubImage2D(g.TEXTURE_2D,0,0,0,g.RGBA,g.UNSIGNED_BYTE,k);g.pixelStorei(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL,false)};
const passa=(p,alvo,w,h,ts,vira)=>{g.bindFramebuffer(g.FRAMEBUFFER,alvo?fb:null);if(alvo)g.framebufferTexture2D(g.FRAMEBUFFER,g.COLOR_ATTACHMENT0,g.TEXTURE_2D,alvo,0);g.viewport(0,0,w,h);g.useProgram(p);['a','b','d'].forEach((n,i)=>{g.activeTexture(g.TEXTURE0+i);g.bindTexture(g.TEXTURE_2D,ts[i]||ts[0]);g.uniform1i(g.getUniformLocation(p,n),i)});g.uniform1fv(g.getUniformLocation(p,'P'),S.P);g.uniform1f(g.getUniformLocation(p,'vira'),vira?1:0);g.drawArrays(g.TRIANGLE_STRIP,0,4);g.activeTexture(g.TEXTURE0)};
window.quadro=async(url,sai)=>{const im=new Image();im.src=url;await im.decode();g.activeTexture(g.TEXTURE0);g.bindTexture(g.TEXTURE_2D,S.cam);g.texSubImage2D(g.TEXTURE_2D,0,0,0,g.RGBA,g.UNSIGNED_BYTE,im);
 S.P[D.QUADRO]=S.n;S.P[D.T_]=S.n/30;S.P[D.INICIO]=S.n?0:1;const at=S.ac[S.n%2],an=S.ac[1-S.n%2];
 passa(PS[0],S.baixo,S.bw,S.bh,[S.cam]);g.bindTexture(g.TEXTURE_2D,S.baixo);g.generateMipmap(g.TEXTURE_2D);
 passa(PS[1],at,S.bw,S.bh,[S.baixo,an]);g.bindTexture(g.TEXTURE_2D,at);g.generateMipmap(g.TEXTURE_2D);
 passa(PS[2],null,S.W,S.H,[at,S.n?an:at,S.osd],1);S.n++;const e=g.getError();if(e)throw Error('gl '+e);
 if(sai){const b=await new Promise(r=>c.toBlob(r,'image/jpeg',.95));await fetch('/salva/'+sai,{method:'POST',body:b})}};
</script>${fs.existsSync(raiz + '/ferramentas/osd.js') ? '<script>const LETRAS=' + fs.readFileSync(raiz + '/Resources/letras.json', 'utf8') + ';' + fs.readFileSync(raiz + '/ferramentas/osd.js', 'utf8') + '</script>' : ''}`;
const srv = http.createServer((q, r) => { const u = decodeURIComponent(q.url);
  if (u.startsWith('/salva/')) { const b = []; q.on('data', d => b.push(d)); q.on('end', () => { fs.writeFileSync(path.join(SAI, path.basename(u)), Buffer.concat(b)); r.end() }); return }
  if (u.startsWith('/q/')) { r.end(fs.readFileSync(path.join(ENT, path.basename(u)))); return } r.setHeader('content-type', 'text/html;charset=utf-8'); r.end(pag) }).listen(0, '127.0.0.1');
await new Promise(r => srv.on('listening', r)); const base = `http://127.0.0.1:${srv.address().port}`, porta = 9500 + Math.floor(Math.random() * 300);
const ch = spawn('C:/Program Files/Google/Chrome/Application/chrome.exe', ['--headless=new', '--no-first-run', `--remote-debugging-port=${porta}`, `--user-data-dir=D:/camarim/previa/.perfil-${porta}`, base], { stdio: 'ignore' });
const dorme = m => new Promise(r => setTimeout(r, m)); let cod = 0;
try { let t; for (let k = 0; k < 80 && !t; k++) { await dorme(200); try { t = (await (await fetch(`http://127.0.0.1:${porta}/json`)).json()).find(x => x.type == 'page' && x.url.startsWith(base)) } catch {} }
  const w = new WebSocket(t.webSocketDebuggerUrl); await new Promise(r => w.onopen = r); let n = 0; const pr = {}; w.onmessage = m => { const d = JSON.parse(m.data); pr[d.id]?.(d) };
  const ev = expression => new Promise((ok, ko) => { pr[++n] = d => d.result?.exceptionDetails ? ko(d.result.exceptionDetails.exception?.description || 'erro') : ok(d.result?.result?.value); w.send(JSON.stringify({ id: n, method: 'Runtime.evaluate', params: { expression, awaitPromise: true, returnByValue: true } })) });
  await new Promise(r => { pr[++n] = r; w.send(JSON.stringify({ id: n, method: 'Page.navigate', params: { url: base } })) }); for (let k = 0; k < 120 && !(await ev('document.scripts.length>1&&document.readyState=="complete"')); k++) await dorme(200); const er = await ev('window.falhou||(typeof PS=="undefined"?"script parou":erro)'); if (er) throw er + ' ' + await ev('location.href+" "+document.scripts.length+" "+document.documentElement.outerHTML.slice(0,900)');
  const fr = fs.readdirSync(ENT).filter(f => /\.jpg$/.test(f)).sort(), dim = await ev(`(async()=>{const i=new Image();i.src='/q/${fr[0]}';await i.decode();return [i.width,i.height]})()`);
  for (const v of lista) { await ev(`prepara('${v.id}',${dim})`); const ini = Date.now(); for (let i = 0; i < +N; i++) { const s = +GRAVA ? `${v.id}-${String(i).padStart(3, '0')}.jpg` : i == +N - 1 ? `${v.id}.jpg` : ''; await ev(`quadro('/q/${fr[i % fr.length]}','${s}')`) } console.log(v.id, ((Date.now() - ini) / 1000).toFixed(1) + 's') }
} catch (e) { console.log('ERRO', e); cod = 1 } ch.kill(); srv.close(); await dorme(300); try { fs.rmSync(`D:/camarim/previa/.perfil-${porta}`, { recursive: true, force: true }) } catch {} process.exit(cod);
