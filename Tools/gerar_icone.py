#!/usr/bin/env python3
"""
Gera o ícone do app (1024x1024) sem depender de biblioteca de imagem.

O desenho é a própria grade do sequenciador: quatro linhas (textura, chimbal,
caixa, bumbo) com um padrao aceso, nas cores do Batutelli.

Uso:
    python3 Tools/gerar_icone.py
"""

from __future__ import annotations

import os
import struct
import zlib

import numpy as np

LADO = 1024
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DESTINO = os.path.join(
    RAIZ, "Batutelli", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png"
)

FUNDO_TOPO = (0x19, 0x19, 0x25)
FUNDO_BASE = (0x0D, 0x0D, 0x15)
APAGADO = (0x24, 0x24, 0x3A)
# Cores das tracks, amostradas da tela do plugin.
VERDE  = (0x84, 0xE0, 0x59)   # LP  textura
ROXO   = (0x91, 0x5F, 0xF6)   # CH  chimbal fechado
LARANJA = (0xEE, 0x81, 0x39)  # SD  caixa
ROSA   = (0xEB, 0x4F, 0x98)   # BD1 bumbo

# Quatro linhas de quatro passos. 0 = apagado.
PADRAO = [
    [1, 0, 0, 0],   # textura, só na cabeça
    [2, 2, 2, 2],   # chimbal nas colcheias
    [0, 3, 0, 3],   # caixa no contratempo
    [4, 4, 4, 4],   # bumbo
]
CORES = {0: APAGADO, 1: VERDE, 2: ROXO, 3: LARANJA, 4: ROSA}


def escrever_png(caminho: str, rgb: np.ndarray) -> None:
    altura, largura, _ = rgb.shape
    linhas = b"".join(b"\x00" + rgb[y].tobytes() for y in range(altura))

    def chunk(tipo: bytes, dados: bytes) -> bytes:
        return (struct.pack(">I", len(dados)) + tipo + dados
                + struct.pack(">I", zlib.crc32(tipo + dados) & 0xFFFFFFFF))

    cabecalho = struct.pack(">IIBBBBB", largura, altura, 8, 2, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", cabecalho)
           + chunk(b"IDAT", zlib.compress(linhas, 9))
           + chunk(b"IEND", b""))
    os.makedirs(os.path.dirname(caminho), exist_ok=True)
    with open(caminho, "wb") as f:
        f.write(png)


def mascara_de_retangulo_arredondado(x0, y0, x1, y1, raio, xx, yy) -> np.ndarray:
    """Retângulo de cantos arredondados, com borda suavizada por 1 pixel."""
    # Distância até o retângulo encolhido pelo raio: dentro do miolo é zero,
    # nos cantos vira a distância radial — o que arredonda as quinas.
    dx = np.maximum(np.maximum(x0 + raio - xx, xx - (x1 - raio)), 0)
    dy = np.maximum(np.maximum(y0 + raio - yy, yy - (y1 - raio)), 0)
    distancia = np.sqrt(dx * dx + dy * dy)
    return np.clip(raio - distancia + 0.5, 0.0, 1.0)


def main() -> None:
    yy, xx = np.meshgrid(np.arange(LADO), np.arange(LADO), indexing="ij")

    # Fundo em degradê vertical.
    t = (yy / (LADO - 1)).astype(np.float64)
    imagem = np.zeros((LADO, LADO, 3), dtype=np.float64)
    for c in range(3):
        imagem[:, :, c] = FUNDO_TOPO[c] * (1 - t) + FUNDO_BASE[c] * t

    colunas = len(PADRAO[0])
    linhas = len(PADRAO)
    margem = 150
    vao = 34
    largura_celula = (LADO - 2 * margem - (colunas - 1) * vao) / colunas
    altura_celula = (LADO - 2 * margem - (linhas - 1) * vao) / linhas
    raio = largura_celula * 0.26

    for i, linha in enumerate(PADRAO):
        for j, valor in enumerate(linha):
            x0 = margem + j * (largura_celula + vao)
            y0 = margem + i * (altura_celula + vao)
            alfa = mascara_de_retangulo_arredondado(
                x0, y0, x0 + largura_celula, y0 + altura_celula, raio, xx, yy
            )
            cor = CORES[valor]
            for c in range(3):
                imagem[:, :, c] = imagem[:, :, c] * (1 - alfa) + cor[c] * alfa

    escrever_png(DESTINO, np.clip(imagem, 0, 255).astype(np.uint8))
    print(f"{os.path.relpath(DESTINO, RAIZ)}  "
          f"{LADO}x{LADO}  {os.path.getsize(DESTINO) / 1024:.1f} KB")


if __name__ == "__main__":
    main()
