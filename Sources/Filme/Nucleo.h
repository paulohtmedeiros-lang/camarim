// CAMARIM: núcleo dos visuais. Este MESMO texto roda no iPhone (Metal, via Filme.metal)
// e no teste do PC (WebGL, via ferramentas/previa.mjs). Por isso usa só o que as duas
// linguagens têm em comum. Regras: números sempre com ponto; max/min/pow com tipos iguais.
//
// Caminho da imagem:
//   câmera -> passoSinal (baixa resolução, lente) -> passoTempo (rastro, blocos)
//          -> passoFita (cor, grão, fita, texto) -> arquivo e tela

#define T_ 0
#define QUADRO 1
#define LARG_S 2
#define ALT_S 3
#define LARG_B 4
#define ALT_B 5
#define ESC_X 6
#define ESC_Y 7
#define MOLD_X 8
#define MOLD_Y 9
#define FALHA 10
#define OLHO 11
#define ESPELHO 12
#define INICIO 13
#define GANHO 16
#define COMPRIME 17
#define CONTRASTE 18
#define SATURACAO 19
#define MODO 20
#define TOM_R 21
#define TOM_G 22
#define TOM_B 23
#define PRETO 24
#define MACIO 25
#define NITIDEZ 26
#define CROMA 27
#define CROMA_DESL 28
#define GRAO 29
#define GRAO_COR 30
#define GRAO_TAM 31
#define ENTRELACA 32
#define LINHA 33
#define BRILHO 34
#define BRILHO_LIM 35
#define RISCO 36
#define FANTASMA 37
#define RASTRO 38
#define TREMOR 39
#define CABECA 40
#define FAIXA 41
#define DROPOUT 42
#define BLOCO 43
#define FOCO_IR 44
#define PELE_IR 45
#define VINHETA 46
#define PADRAO 47
#define ALTAS_R 48
#define ALTAS_G 49
#define ALTAS_B 50
#define ALVO 51
#define NPAR 64

FN float acaso(vec2 p) {
    vec3 q = fract(vec3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
FN float sino(vec2 p) { // ruído com forma de sino, entre -1 e 1
    return acaso(p) + acaso(p + vec2(37.7, 11.3)) + acaso(p + vec2(71.1, 53.9)) - 1.5;
}
FN float onda1(float x, float s) { // ruído suave de uma dimensão
    float i = floor(x);
    float f = x - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(acaso(vec2(i, s)), acaso(vec2(i + 1.0, s)), f);
}
FN float resto(float a, float b) { return a - b * floor(a / b); }
FN float claro(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

// 1. Sinal: recorta, aplica a lente e reduz para a resolução da câmera antiga.
FN vec4 passoSinal(TEX cam, vec2 uv, PAR(p)) {
    vec2 q = uv * 2.0 - 1.0;
    float asp = p[LARG_B] / p[ALT_B];
    vec2 forma = vec2(asp, 1.0) / max(asp, 1.0);
    float borda = 1.0;
    if (p[OLHO] > 0.0) {
        vec2 d = q * forma;
        float r2 = dot(d, d);
        float k = p[OLHO] * 1.1;
        q *= (1.0 + k * r2) / (1.0 + k * dot(forma, forma));
        borda = 1.0 - p[OLHO] * smoothstep(0.95, 1.3, sqrt(r2));
    }
    q.x *= p[ESPELHO];
    vec2 c = vec2(0.5, 0.5) + q * 0.5 * vec2(p[ESC_X], p[ESC_Y]);
    vec2 e = vec2(p[ESC_X] / p[LARG_B], p[ESC_Y] / p[ALT_B]) * 0.25;
    vec3 s = LOD(cam, c + vec2(e.x, e.y), 0.0).rgb + LOD(cam, c + vec2(-e.x, e.y), 0.0).rgb
           + LOD(cam, c + vec2(e.x, -e.y), 0.0).rgb + LOD(cam, c - e, 0.0).rgb;
    return vec4(s * 0.25 * borda, 1.0);
}

FN vec3 degrau(vec3 v, float passo) { return floor(v / passo + vec3(0.5, 0.5, 0.5)) * passo; }

// 2. Tempo: mistura com os quadros anteriores (fantasma, rastro de luz) e comprime em blocos.
FN vec4 passoTempo(TEX baixo, TEX antes, vec2 uv, PAR(p)) {
    vec3 c = LOD(baixo, uv, 0.0).rgb;
    if (p[INICIO] > 0.5) { return vec4(c, 1.0); }
    vec3 h = LOD(antes, uv, 0.0).rgb;
    if (p[BLOCO] > 0.0) {
        vec2 px = floor(uv * vec2(p[LARG_B], p[ALT_B]));
        vec2 b = floor(px / 8.0);
        vec3 m3 = PTO(baixo, uv, 3.0).rgb;
        vec3 m2 = PTO(baixo, uv, 2.0).rgb;
        float s = p[BLOCO];
        vec3 z = degrau(m3, 0.022 * s) + degrau(m2 - m3, 0.055 * s) + degrau(c - m2, 0.10 * s);
        float cz = claro(z);
        vec3 cor = degrau(m3 - vec3(claro(m3)), 0.045 * s);
        z = vec3(cz) + cor;
        // o bloco que mudou pouco fica parado, como num arquivo muito comprimido
        float mudou = length(m3 - PTO(antes, uv, 3.0).rgb);
        float renova = step(0.94, acaso(b + vec2(p[QUADRO] * 1.7, p[QUADRO] * 0.3)));
        c = mix(h, z, max(step(0.035 * s, mudou), renova));
        return vec4(c, 1.0);
    }
    vec3 r = mix(c, h, p[FANTASMA]);
    float forte = smoothstep(0.55, 0.95, max(h.r, max(h.g, h.b)));
    r = max(r, h * p[RASTRO] * mix(0.72, 1.0, forte));
    return vec4(r, 1.0);
}

// 3. Fita: tudo que a câmera antiga, a fita e a tela fazem com a imagem.
FN vec4 passoFita(TEX agora, TEX antes, TEX texto, vec2 uv, PAR(p)) {
    vec2 v = (uv - vec2(0.5, 0.5)) * vec2(p[MOLD_X], p[MOLD_Y]) + vec2(0.5, 0.5);
    float t = p[T_];
    float quadro = p[QUADRO];
    float falha = p[FALHA];
    vec2 res = vec2(p[LARG_B], p[ALT_B]);
    float asp = res.x / res.y;
    bool fora = v.x < 0.0 || v.x > 1.0 || v.y < 0.0 || v.y > 1.0;
    vec2 real = v;
    if (fora) { // moldura: a mesma imagem, ampliada e desfocada
        v = (uv - vec2(0.5, 0.5)) * vec2(p[MOLD_X], p[MOLD_Y]) / max(p[MOLD_X], p[MOLD_Y]) + vec2(0.5, 0.5);
    }
    float lin = floor(v.y * res.y);

    // tremor da fita, linha por linha
    float dx = (onda1(lin * 0.13, quadro) - 0.5) * p[TREMOR] * 0.0022 + (acaso(vec2(lin, quadro)) - 0.5) * p[TREMOR] * 0.0012;
    // cabeça de leitura: a borda de baixo entorta
    float pe = smoothstep(0.972, 1.0, v.y) * p[CABECA];
    dx += pe * (0.05 + 0.04 * onda1(t * 9.0, 3.0));
    // faixa de rastreio que sobe
    float y0 = fract(-t * 0.11 + 0.3) * 1.5 - 0.2;
    float faixa = max(p[FAIXA], falha) * smoothstep(0.05, 0.0, abs(v.y - y0));
    dx += faixa * (onda1(lin * 0.4, quadro + 5.0) - 0.4) * 0.07;
    // fita ruim: pedaços inteiros escorregam
    if (falha > 0.0) {
        float g = floor(v.y * 14.0 + onda1(t * 6.0, 9.0) * 5.0);
        dx += falha * step(0.55, acaso(vec2(g, floor(quadro / 3.0)))) * (acaso(vec2(g, floor(quadro / 2.0) + 9.0)) - 0.5) * 0.35;
        v.y = fract(v.y + falha * step(0.8, onda1(t * 5.0, 21.0)) * 0.12);
    }
    v.x += dx;

    // entrelaçado: linhas pares e ímpares são de momentos diferentes
    float par = resto(lin + quadro, 2.0);
    float troca = p[ENTRELACA] * par;
    vec2 um = vec2(1.0) / res;

    float lod = fora ? 4.5 : 0.0;
    vec3 c0 = mix(LOD(agora, v, lod).rgb, LOD(antes, v, lod).rgb, troca);
    // brilho macio na horizontal + contorno duro da câmera de mão
    float m = p[MACIO] * um.x;
    float y1 = claro(LOD(agora, v + vec2(m, 0.0), lod).rgb) + claro(LOD(agora, v - vec2(m, 0.0), lod).rgb);
    float y2 = claro(LOD(agora, v + vec2(m * 2.0, 0.0), lod).rgb) + claro(LOD(agora, v - vec2(m * 2.0, 0.0), lod).rgb);
    float yv = claro(LOD(agora, v + vec2(0.0, um.y * 1.3), lod).rgb) + claro(LOD(agora, v - vec2(0.0, um.y * 1.3), lod).rgb);
    float yc = claro(c0);
    float ym = p[MACIO] > 0.0 ? yc * 0.4 + y1 * 0.2 + y2 * 0.1 : yc;
    float media = (y1 + y2 + yv) / 6.0;
    float Y = max(ym + clamp((yc - media) * p[NITIDEZ], -0.16, 0.16), 0.0);
    // a cor é borrada e deslocada
    vec3 cr = c0 - vec3(yc);
    if (p[CROMA] > 0.0) {
        float w = p[CROMA] * um.x;
        float o = p[CROMA_DESL] * um.x;
        vec3 a = LOD(agora, v + vec2(-o - w, 0.0), 1.0 + lod).rgb;
        vec3 b = LOD(agora, v + vec2(-o, um.y), 1.0 + lod).rgb;
        vec3 d = LOD(agora, v + vec2(-o + w, 0.0), 1.0 + lod).rgb;
        vec3 e = LOD(agora, v + vec2(-o - w * 2.0, 0.0), 1.0 + lod).rgb;
        vec3 q = (a + b + d + e) * 0.25;
        cr = q - vec3(claro(q));
    }
    vec3 c = max(vec3(Y) + cr, vec3(0.0));

    // luz: ganho em escala linear, brilho espalhado, risco vertical do sensor
    vec3 l = pow(c, vec3(2.2));
    if (p[PELE_IR] > 0.0) { // no infravermelho a pele clareia e o azul some
        float ir = max(l.r * 0.95 + l.g * 0.35 - l.b * 0.30, 0.0);
        l = mix(l, vec3(ir), p[PELE_IR]);
    }
    if (p[BRILHO] > 0.0) {
        vec3 b = LOD(agora, v, 3.0).rgb * 0.4 + LOD(agora, v, 4.0).rgb * 0.35 + LOD(agora, v, 5.0).rgb * 0.25;
        l += max(pow(max(b, vec3(0.0)), vec3(2.2)) - vec3(p[BRILHO_LIM]), vec3(0.0)) * p[BRILHO];
    }
    if (p[RISCO] > 0.0 && !fora) {
        float s = 0.0;
        for (int i = 0; i < 12; i++) {
            float k = claro(LOD(agora, vec2(v.x, (float(i) + 0.5) / 12.0), 2.0).rgb);
            s += smoothstep(0.86, 1.0, k);
        }
        l += vec3(0.9, 0.95, 1.0) * p[RISCO] * min(s / 5.0, 1.0);
    }
    vec2 meio = (real - vec2(0.5, 0.52)) * vec2(asp, 1.0) / max(min(asp, 1.0), 0.55);
    float raio = length(meio);
    l *= mix(1.0, 0.10 + 1.15 * smoothstep(0.95, 0.05, raio), p[FOCO_IR]);
    // ganho automático: no escuro sobe até o máximo, com luz acesa não estoura
    float ganho = p[GANHO];
    if (p[ALVO] > 0.0) {
        float cena = 0.0;
        for (int i = 0; i < 9; i++) {
            vec2 onde = vec2(0.2 + 0.3 * resto(float(i), 3.0), 0.2 + 0.3 * floor(float(i) / 3.0));
            cena += pow(max(claro(LOD(agora, onde, 5.0).rgb), 0.0), 2.2);
        }
        ganho = clamp(p[ALVO] / max(cena / 9.0, 0.004), 0.45, p[GANHO]);
    }
    l *= ganho;
    l = mix(min(l, vec3(1.0)), vec3(1.0) - exp(-l), p[COMPRIME]);
    c = pow(l, vec3(0.4545));

    // cor
    float g = claro(c);
    c = mix(vec3(g), c, p[SATURACAO]);
    c = (c - vec3(0.5)) * p[CONTRASTE] + vec3(0.5);
    c *= mix(vec3(p[TOM_R], p[TOM_G], p[TOM_B]), vec3(p[ALTAS_R], p[ALTAS_G], p[ALTAS_B]), smoothstep(0.25, 0.95, g));
    g = max(claro(c), 0.0);

    // grão
    float gt = max(p[GRAO_TAM], 0.5);
    vec2 cel = floor(real * res / vec2(gt * 1.6, gt));
    float n = sino(cel + vec2(resto(quadro * 17.0, 251.0), resto(quadro * 29.0, 241.0)));
    float forca = p[GRAO] * (1.15 - 0.75 * min(g, 1.0));
    float coluna = (acaso(vec2(floor(real.x * res.x), 7.0)) - 0.5) * p[PADRAO];
    c += vec3(n * forca + coluna);
    if (p[GRAO_COR] > 0.0) {
        vec2 cc = floor(real * res / 3.0) + vec2(resto(quadro * 13.0, 199.0), resto(quadro * 7.0, 211.0));
        c += vec3(sino(cc), sino(cc + vec2(5.5, 91.0)) * 0.5, sino(cc + vec2(131.0, 3.0))) * p[GRAO_COR] * (1.1 - 0.7 * min(g, 1.0));
    }
    if (p[MODO] > 0.5) { // fósforo verde da visão noturna
        float yv2 = max(claro(c), 0.0);
        c = mix(vec3(0.10, 0.92, 0.36) * yv2, vec3(0.80, 1.0, 0.84) * yv2, smoothstep(0.62, 1.0, yv2));
    }

    // sujeira da fita
    float corre = acaso(vec2(lin * 1.3, quadro * 2.1));
    float ini = acaso(vec2(lin * 3.1, quadro * 5.3));
    float risca = step(1.0 - 0.0045 * max(p[DROPOUT], falha * 4.0), corre) * step(ini, v.x) * step(v.x, ini + 0.03 + 0.12 * acaso(vec2(quadro, lin)));
    c = mix(c, vec3(0.92), risca * 0.85);
    float chuva = step(0.80, acaso(vec2(floor(v.x * res.x / 5.0), lin + quadro * 3.0)));
    c = mix(c, vec3(0.85), chuva * faixa * 0.65);
    c = mix(c, vec3(claro(c) * 0.7 + 0.25 * acaso(vec2(floor(v.x * res.x / 3.0), lin + quadro))), pe * 0.8);

    c *= 1.0 - p[LINHA] * (0.5 + 0.5 * cos(6.28318 * v.y * res.y));
    c *= 1.0 - p[VINHETA] * smoothstep(0.35, 1.05, raio);
    c = max(c, vec3(0.0)) * (1.0 - p[PRETO]) + vec3(p[PRETO]);
    if (fora) { return vec4(c * 0.34, 1.0); }

    // texto da câmera, gravado junto com a imagem
    vec4 o = LOD(texto, vec2(real.x + dx, real.y), 0.0);
    c = c * (1.0 - o.a) + o.rgb;
    return vec4(clamp(c, 0.0, 1.0), 1.0);
}
