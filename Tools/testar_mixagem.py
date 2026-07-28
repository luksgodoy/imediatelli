#!/usr/bin/env python3
"""
Mede o pico do barramento de saída usando os WAVs reais do kit.

Porta a mixagem de MotorDeAudio (ganho por track, velocidade do passo, lei de
potência constante no panorama, sub-batidas, volume geral e limitador) e a
alimenta com padrões vindos do mesmo gerador que o app usa — não com padrões
inventados aqui. Depois força o pior caso possível: as 10 tracks no mesmo
passo, na velocidade máxima, com o som de maior energia de cada uma.

É o teste que responde se o ganho inicial estoura o barramento, coisa que a
leitura do código não responde.

Uso:
    python3 Tools/testar_mixagem.py
"""

from __future__ import annotations

import math
import os
import re
import sys
import wave

import numpy as np

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(RAIZ, "Tools"))

from testar_gerador import (  # noqa: E402  (precisa do sys.path acima)
    CODIGOS, FAIXAS, PASSOS, Rnd, caracter_padrao, gerar,
)

DIR_SAMPLES = os.path.join(RAIZ, "Batutelli", "Samples")
CATALOGO = os.path.join(RAIZ, "Batutelli", "Model", "CatalogoGerado.swift")
CATALOGO_SWIFT = os.path.join(RAIZ, "Batutelli", "Model", "CatalogoDeSamples.swift")

TAXA_PLACA = 48000.0     # taxa típica do iPhone
TAXA_ARQUIVO = 44100.0
VOLUME_GERAL = 0.85      # padrão do app
GANHO_DA_SUB = 0.68      # repetições de uma sub-batida saem mais fracas
LIMIAR = 0.7             # igual a MotorDeAudio.limiarDoLimitador


def ler_arquivos_das_tracks() -> list[list[str]]:
    """Lê do CatalogoGerado.swift os arquivos de cada track, em ordem."""
    texto = open(CATALOGO, encoding="utf-8").read()
    tracks, atual = [], None
    for linha in texto.splitlines():
        if "FaixaCatalogo(" in linha:
            atual = []
            tracks.append(atual)
        m = re.search(r'arquivo: "([^"]+)"', linha)
        if m and atual is not None:
            atual.append(m.group(1))
    return tracks


def ler_volumes_iniciais() -> list[float]:
    texto = open(CATALOGO_SWIFT, encoding="utf-8").read()
    bloco = texto.split("volumeInicial: [Float] = [")[1].split("]")[0]
    return [float(x) for x in re.findall(r"(\d\.\d+),", bloco)]


def carregar(nome: str) -> np.ndarray:
    with wave.open(os.path.join(DIR_SAMPLES, nome + ".wav")) as w:
        bruto = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
    return bruto.astype(np.float64) / 32768.0


def reamostrar(x: np.ndarray, incremento: float) -> np.ndarray:
    """Mesma interpolação linear da voz do motor."""
    n = int(len(x) / incremento) - 2
    if n <= 0:
        return np.zeros(0)
    pos = np.arange(n) * incremento
    i = pos.astype(int)
    f = pos - i
    return x[i] + (x[i + 1] - x[i]) * f


def render(padrao, sons, tracks, volumes, bpm=120.0, compassos=2) -> np.ndarray:
    incremento = TAXA_ARQUIVO / TAXA_PLACA
    vozes = [reamostrar(carregar(tracks[f][sons[f]]), incremento) for f in range(FAIXAS)]
    por_passo = 60.0 / bpm / 4.0 * TAXA_PLACA
    total = int(por_passo * PASSOS * compassos) + int(TAXA_PLACA * 2.5)
    esq = np.zeros(total)
    dir_ = np.zeros(total)
    angulo = 0.25 * math.pi          # panorama central

    for compasso in range(compassos):
        for passo in range(PASSOS):
            base = (compasso * PASSOS + passo) * por_passo
            for f in range(FAIXAS):
                v = padrao["vel"][f][passo]
                if v <= 0:
                    continue
                divisoes = padrao["sub"][f][passo]
                atraso_base = (0.15 + padrao["des"][f][passo]) * por_passo
                for k in range(divisoes):
                    inicio = int(base + atraso_base + k * por_passo / divisoes)
                    voz = vozes[f]
                    n = len(voz)
                    if n == 0 or inicio + n >= total:
                        continue
                    ganho = volumes[f] * v * (1.0 if k == 0 else GANHO_DA_SUB)
                    esq[inicio:inicio + n] += voz * ganho * math.cos(angulo)
                    dir_[inicio:inicio + n] += voz * ganho * math.sin(angulo)

    return np.stack([esq, dir_]) * VOLUME_GERAL


def limitar(x: np.ndarray) -> np.ndarray:
    """Mesma curva de MotorDeAudio.limitar."""
    magnitude = np.abs(x)
    excesso = (magnitude - LIMIAR) / (1 - LIMIAR)
    comprimido = LIMIAR + (1 - LIMIAR) * np.tanh(excesso)
    return np.where(magnitude <= LIMIAR, x, np.sign(x) * comprimido)


def dbfs(v: float) -> float:
    return 20 * math.log10(v) if v > 0 else -999.0


def relatar(nome: str, bruto: np.ndarray) -> tuple[float, float]:
    saida = limitar(bruto)
    antes = float(np.max(np.abs(bruto)))
    depois = float(np.max(np.abs(saida)))
    estourados = int(np.sum(np.abs(saida) > 1.0))
    marca = "OK     " if depois <= 1.0 and estourados == 0 else "ESTOURA"
    print(f"  {marca}  {nome:<28} antes {dbfs(antes):+6.2f} dBFS  →  "
          f"depois {dbfs(depois):+6.2f} dBFS   acima de 0 dBFS: {estourados}")
    return antes, depois


def padrao_cheio(velocidade=1.0, divisoes=1):
    return {"vel": [[velocidade if s == 0 else 0.0 for s in range(PASSOS)]
                    for _ in range(FAIXAS)],
            "sub": [[divisoes] * PASSOS for _ in range(FAIXAS)],
            "des": [[0.0] * PASSOS for _ in range(FAIXAS)]}


def main() -> None:
    tracks = ler_arquivos_das_tracks()
    volumes = ler_volumes_iniciais()
    assert len(tracks) == FAIXAS, f"{len(tracks)} tracks no catálogo, esperava {FAIXAS}"
    assert len(volumes) == FAIXAS, f"{len(volumes)} volumes, esperava {FAIXAS}"
    print(f"{len(tracks)} tracks, {sum(len(t) for t in tracks)} amostras, "
          f"volume geral {VOLUME_GERAL}, limiar do limitador "
          f"{LIMIAR:.2f} ({dbfs(LIMIAR):+.1f} dBFS)\n")

    ok = True
    picos = []

    print("Padrões vindos do próprio gerador (ALEATORIO):")
    for semente in range(6):
        rnd = Rnd(semente + 900)
        c = caracter_padrao(
            densidade=rnd.real(0.25, 0.85), caos=rnd.real(0.04, 0.55),
            randvel=rnd.real(0.10, 0.65), subbatidas=rnd.real(0.0, 0.50),
            acento=rnd.real(0.30, 0.90), drift=rnd.real(0.10, 0.65),
            modelo=rnd.um_de(["RETO", "SUAVE", "FIRME", "MINIMAL"]))
        sons = [rnd.inteiro(5) for _ in range(FAIXAS)]
        p = gerar(c, semente + 5150)
        batidas = sum(1 for f in range(FAIXAS) for s in range(PASSOS) if p["vel"][f][s] > 0)
        _, depois = relatar(f"sorteio {semente + 1} ({batidas} batidas)",
                            render(p, sons, tracks, volumes))
        picos.append(depois)
        ok &= depois <= 1.0

    print("\nPior caso — as 10 tracks no mesmo passo, velocidade máxima:")
    densos = [int(np.argmax([float(np.sqrt(np.mean(carregar(a) ** 2))) for a in arqs]))
              for arqs in tracks]
    for rotulo, sons, divisoes in [("primeiro som de cada", [0] * FAIXAS, 1),
                                   ("som mais denso de cada", densos, 1),
                                   ("som mais denso, 4 sub-batidas", densos, 4)]:
        _, depois = relatar(rotulo, render(padrao_cheio(1.0, divisoes), sons, tracks, volumes))
        picos.append(depois)
        ok &= depois <= 1.0

    print("\nTransparência: quanto o limitador altera o material normal")
    for semente in range(3):
        c = caracter_padrao(densidade=0.5)
        p = gerar(c, semente + 3300)
        bruto = render(p, [0] * FAIXAS, tracks, volumes)
        tratado = limitar(bruto)
        proporcao = int(np.sum(np.abs(bruto) > LIMIAR)) / bruto.size * 100
        perda = dbfs(float(np.max(np.abs(tratado)))) - dbfs(float(np.max(np.abs(bruto))))
        print(f"    sorteio {semente + 1}: {proporcao:6.3f}% das amostras tocadas, "
              f"pico reduzido em {abs(perda):.2f} dB")

    print()
    if not ok:
        print("CONCLUSÃO: ainda estoura. O limitador não está segurando.")
        raise SystemExit(1)
    print(f"CONCLUSÃO: nenhum caso passa de 0 dBFS "
          f"(maior pico medido: {dbfs(max(picos)):+.2f} dBFS).")


if __name__ == "__main__":
    main()
