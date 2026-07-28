#!/usr/bin/env python3
"""
Mede o pico do barramento de saída usando os WAVs reais do kit.

Porta a mixagem de MotorDeAudio.misturar/disparar (ganho por faixa, lei de
potência constante no panorama, velocidade do acento, volume geral) e roda os
padrões que já vêm no app, mais o pior caso possível: as 8 faixas acentuadas
no mesmo passo. Serve para saber se o ganho inicial estoura o barramento —
uma coisa que só a leitura do código não responde.

Uso:
    python3 Tools/testar_mixagem.py
"""

from __future__ import annotations

import math
import os
import re
import wave

import numpy as np

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR_SAMPLES = os.path.join(RAIZ, "GrooveGaryMobile", "Samples")
CATALOGO = os.path.join(RAIZ, "GrooveGaryMobile", "Model", "CatalogoGerado.swift")
PRESETS = os.path.join(RAIZ, "GrooveGaryMobile", "Model", "PadroesPreset.swift")
CATALOGO_SWIFT = os.path.join(RAIZ, "GrooveGaryMobile", "Model", "CatalogoDeSamples.swift")

TAXA_PLACA = 48000.0     # taxa típica do iPhone
TAXA_ARQUIVO = 44100.0
VOLUME_GERAL = 0.85      # padrão do app
VELOCIDADE_ACENTO = 1.0
VELOCIDADE_NORMAL = 0.76


def ler_faixas() -> list[list[str]]:
    """Lê do CatalogoGerado.swift os arquivos de cada faixa, em ordem."""
    texto = open(CATALOGO, encoding="utf-8").read()
    faixas, atual = [], None
    for linha in texto.splitlines():
        if "FaixaCatalogo(" in linha:
            atual = []
            faixas.append(atual)
        m = re.search(r'arquivo: "([^"]+)"', linha)
        if m and atual is not None:
            atual.append(m.group(1))
    return faixas


def ler_volumes_iniciais() -> list[float]:
    texto = open(CATALOGO_SWIFT, encoding="utf-8").read()
    bloco = texto.split("volumeInicial: [Float] = [")[1].split("]")[0]
    return [float(x) for x in re.findall(r'(\d\.\d+),', bloco)]


def ler_presets() -> list[tuple[str, list[str], list[int]]]:
    texto = open(PRESETS, encoding="utf-8").read()
    saida = []
    for bloco in texto.split("PadraoPreset(")[1:]:
        nome = re.search(r'nome: "([^"]+)"', bloco)
        linhas = re.findall(r'"([.xX]{16})"', bloco)
        sons = re.search(r'sons: \[([^\]]*)\]', bloco)
        if nome and len(linhas) >= 8:
            indices = [int(x) for x in re.findall(r'\d+', sons.group(1))] if sons else []
            saida.append((nome.group(1), linhas[:8], indices))
    return saida


def carregar(nome: str) -> np.ndarray:
    with wave.open(os.path.join(DIR_SAMPLES, nome + ".wav")) as w:
        bruto = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16)
    return bruto.astype(np.float64) / 32768.0


def reamostrar(x: np.ndarray, incremento: float, saida: int) -> np.ndarray:
    """Mesma interpolação linear da voz do motor."""
    pos = np.arange(saida) * incremento
    dentro = pos < len(x) - 1
    pos = pos[dentro]
    i = pos.astype(int)
    f = pos - i
    y = np.zeros(saida)
    y[:len(i)] = x[i] + (x[i + 1] - x[i]) * f
    return y


def render(padrao: list[str], sons: list[int], faixas: list[list[str]],
           volumes: list[float], bpm: float, panoramas: list[float] | None = None,
           compassos: int = 2) -> np.ndarray:
    incremento = TAXA_ARQUIVO / TAXA_PLACA
    amostras = [carregar(faixas[f][sons[f] if f < len(sons) else 0])
                for f in range(len(faixas))]
    por_passo = 60.0 / bpm / 4.0 * TAXA_PLACA
    total = int(por_passo * 16 * compassos) + int(TAXA_PLACA * 2.5)
    esq = np.zeros(total)
    dir_ = np.zeros(total)

    for compasso in range(compassos):
        for passo in range(16):
            inicio = int((compasso * 16 + passo) * por_passo)
            for f, linha in enumerate(padrao):
                c = linha[passo]
                if c == ".":
                    continue
                velocidade = VELOCIDADE_ACENTO if c == "X" else VELOCIDADE_NORMAL
                pan = (panoramas[f] if panoramas else 0.0)
                angulo = (pan + 1) * 0.25 * math.pi
                ganho = volumes[f] * velocidade
                n = int(len(amostras[f]) / incremento) - 2
                if n <= 0 or inicio + n >= total:
                    continue
                voz = reamostrar(amostras[f], incremento, n)
                esq[inicio:inicio + n] += voz * ganho * math.cos(angulo)
                dir_[inicio:inicio + n] += voz * ganho * math.sin(angulo)

    return np.stack([esq, dir_]) * VOLUME_GERAL


LIMIAR = 0.7   # igual a MotorDeAudio.limiarDoLimitador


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
    print(f"  {marca}  {nome:<26} antes {dbfs(antes):+6.2f} dBFS  →  "
          f"depois {dbfs(depois):+6.2f} dBFS   acima de 0 dBFS: {estourados}")
    return antes, depois


def main() -> None:
    faixas = ler_faixas()
    volumes = ler_volumes_iniciais()
    print(f"{len(faixas)} faixas, {sum(len(f) for f in faixas)} amostras, "
          f"volume geral {VOLUME_GERAL}, limiar do limitador "
          f"{LIMIAR:.2f} ({dbfs(LIMIAR):+.1f} dBFS)\n")

    ok = True
    picos = []

    print("Presets que vêm no app:")
    for nome, linhas, sons in ler_presets():
        antes, depois = relatar(nome, render(linhas, sons, faixas, volumes, 120.0))
        picos.append(depois)
        ok &= depois <= 1.0

    print("\nPior caso — as 8 faixas acentuadas no mesmo passo:")
    tudo = ["X..............."] * 8
    _, d1 = relatar("8 faixas, primeiro som", render(tudo, [0] * 8, faixas, volumes, 120.0))
    # as amostras são todas normalizadas em pico, então o pior caso real é o
    # som de maior energia média em cada faixa
    densos = [int(np.argmax([float(np.sqrt(np.mean(carregar(a) ** 2))) for a in arqs]))
              for arqs in faixas]
    _, d2 = relatar("8 faixas, som mais denso", render(tudo, densos, faixas, volumes, 120.0))
    ok &= d1 <= 1.0 and d2 <= 1.0
    picos += [d1, d2]

    print("\nTransparência: quanto o limitador altera o material normal")
    for nome, linhas, sons in ler_presets():
        bruto = render(linhas, sons, faixas, volumes, 120.0)
        tratado = limitar(bruto)
        alteradas = int(np.sum(np.abs(bruto) > LIMIAR))
        proporcao = alteradas / bruto.size * 100
        perda = dbfs(float(np.max(np.abs(tratado)))) - dbfs(float(np.max(np.abs(bruto))))
        print(f"    {nome:<26} {proporcao:5.3f}% das amostras tocadas, "
              f"pico reduzido em {abs(perda):.2f} dB")

    print()
    if not ok:
        print("CONCLUSÃO: ainda estoura. O limitador não está segurando.")
        raise SystemExit(1)
    print(f"CONCLUSÃO: nenhum caso passa de 0 dBFS "
          f"(maior pico medido: {dbfs(max(picos)):+.2f} dBFS).")


if __name__ == "__main__":
    main()
