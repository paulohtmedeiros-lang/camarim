// Mesmo desenho de Sources/Filme/TextoCamera.swift, para a prévia no PC.
window.osd=(k,v)=>{const c=k.getContext('2d'),L=LETRAS,W=k.width,H=k.height,u=Math.max(2,Math.round(Math.min(W,H)/300)),mx=Math.round(W*.055),my=Math.round(H*.055);
const larg=(s,e)=>s.length*6*e-e,esc=(s,x,y,cor,e=u)=>{for(const passo of[0,1]){let X=x;for(const ch of s){(L[ch]||[]).forEach((l,j)=>[...l].forEach((b,i)=>{if(b=='#'){c.fillStyle=passo?cor:'rgba(0,0,0,.65)';const d=passo?0:Math.max(1,e/2|0);c.fillRect(X+i*e+d,y+j*e+d,e,e)}}));X+=6*e}}};
const B='#eef0ea',R='#ff3b30',alt=7*u,pilha=(x,y,n)=>{c.fillStyle=B;c.fillRect(x,y+u,u*11,u);c.fillRect(x,y+u*6,u*11,u);c.fillRect(x,y+u,u,u*6);c.fillRect(x+u*10,y+u,u,u*6);c.fillRect(x+u*11,y+u*3,u,u*2);for(let i=0;i<n;i++)c.fillRect(x+u*(2+i*3),y+u*2+u/2,u*2,u*3+u/2|0)};
const data='30.12.2026',hora='03:44',conta='0:00:12',dir=(s,y,cor,e)=>esc(s,W-mx-larg(s,e||u),y,cor,e);
if(v.texto=='hi8'||v.texto=='noturna'){pilha(mx,my,2);esc('42min',mx+u*15,my,B);dir('Hi8 SP',my,B);dir('@REC',my+alt+u*4,R);esc(hora,mx,H-my-alt*2-u*4,B);esc(data,mx,H-my-alt,B);dir(conta,H-my-alt,B);if(v.texto=='noturna')esc('NIGHT',mx,my+alt+u*4,B)}
if(v.texto=='dv'){esc('@REC',mx,my,R);dir(conta,my,B);dir('SP 60min',my+alt+u*4,B);esc('30/12/2026 '+hora,mx,H-my-alt,B);dir('DV',H-my-alt,B)}
if(v.texto=='vhs'){const e=Math.round(u*1.6);esc('REC>',mx,my,B,e);dir('SP',my,B,e);esc(hora,mx,H-my-7*e*2-e*3,B,e);esc('DEZ 30 2026',mx,H-my-7*e,B,e)}};
