# CAMARIM

Câmera de vídeo para iPhone com cara de filmadora de backstage. SwiftUI, AVFoundation e Metal.

- Visuais: noturna, infra, Hi8, MiniDV, VHS, celular 2007, palco e rastro. Números em `Resources/visuais.json`, conta em `Sources/Filme/Nucleo.h`.
- O que aparece na tela é exatamente o que é gravado (1080p, H.264, 28 Mbps).
- Formatos: 16:9 deitado (mesmo com o celular em pé), 4:3, 4:3 com laterais desfocadas, 9:16 e 4:3 dentro do vertical.
- `node ferramentas/previa.mjs <pasta com quadros> <saída>` mostra os visuais no PC com o mesmo núcleo do iPhone.
- Compila no GitHub (`.github/workflows/compilar.yml`) e instala pelo Sideloadly. Baseado em D:\cinema-camera-ios.
- Visão noturna e infravermelho são simulados: o sensor do iPhone não enxerga infravermelho.
