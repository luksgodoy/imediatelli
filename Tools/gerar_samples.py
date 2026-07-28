#!/usr/bin/env python3
"""
Gerador da biblioteca de samples do Batutelli Mobile.

Sintetiza por DSP as 10 tracks x 5 sons = 50 amostras usadas pelo app.
As tracks sao as mesmas do Batutelli (VST3/AU): BD1, BD2, SD, CP, CH, OH,
TT, RS, PC e LP.
Nenhum audio de terceiros e usado: tudo aqui e gerado a partir de
osciladores, ruido e filtros, entao a biblioteca inteira e propria e
livre de licenca.

Uso:
    python3 Tools/gerar_samples.py

Saidas:
    Batutelli/Samples/*.wav          amostras (16-bit, 44.1 kHz, mono)
    Batutelli/Model/CatalogoGerado.swift   catalogo Swift correspondente

O catalogo Swift e gerado a partir da MESMA tabela que gera os arquivos,
de forma que nome de arquivo e entrada de catalogo nunca saem de sincronia.
"""

from __future__ import annotations

import math
import os
import struct
import wave

import numpy as np

SR = 44100
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR_SAMPLES = os.path.join(RAIZ, "Batutelli", "Samples")
DIR_CATALOGO = os.path.join(RAIZ, "Batutelli", "Model")

rng = np.random.default_rng(20260728)  # semente fixa: build reproduzivel


# ---------------------------------------------------------------------------
# Blocos basicos
# ---------------------------------------------------------------------------

def n_amostras(dur: float) -> int:
    return int(round(dur * SR))


def tempo(dur: float) -> np.ndarray:
    return np.arange(n_amostras(dur), dtype=np.float64) / SR


def env_exp(dur: float, decaimento: float, ataque: float = 0.001) -> np.ndarray:
    """Envelope percussivo: ataque linear curto + decaimento exponencial."""
    t = tempo(dur)
    env = np.exp(-t / max(decaimento, 1e-5))
    n_atk = max(1, n_amostras(ataque))
    if n_atk < len(env):
        env[:n_atk] *= np.linspace(0.0, 1.0, n_atk)
    return env


def ruido(dur: float) -> np.ndarray:
    return rng.uniform(-1.0, 1.0, n_amostras(dur))


def seno(freqs: np.ndarray) -> np.ndarray:
    """Oscilador senoidal com frequencia variavel amostra a amostra."""
    fase = np.cumsum(2.0 * np.pi * freqs / SR)
    return np.sin(fase)


def quadrada(freq: float, dur: float) -> np.ndarray:
    t = tempo(dur)
    return np.sign(np.sin(2.0 * np.pi * freq * t))


def varredura(dur: float, f0: float, f1: float, decaimento: float) -> np.ndarray:
    """Curva exponencial de frequencia de f0 ate f1."""
    t = tempo(dur)
    return f1 + (f0 - f1) * np.exp(-t / max(decaimento, 1e-5))


def biquad(x: np.ndarray, b: tuple, a: tuple) -> np.ndarray:
    """Direct Form I. Loop em Python: aceitavel para 40 amostras curtas."""
    b0, b1, b2 = b
    a1, a2 = a
    y = np.empty_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for i, xn in enumerate(x):
        yn = b0 * xn + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        y[i] = yn
        x2, x1 = x1, xn
        y2, y1 = y1, yn
    return y


def _coef_comum(freq: float, q: float):
    w0 = 2.0 * math.pi * min(freq, SR * 0.45) / SR
    alpha = math.sin(w0) / (2.0 * max(q, 0.05))
    cos_w0 = math.cos(w0)
    a0 = 1.0 + alpha
    return w0, alpha, cos_w0, a0


def passa_alta(x: np.ndarray, freq: float, q: float = 0.707) -> np.ndarray:
    _, alpha, cos_w0, a0 = _coef_comum(freq, q)
    b = ((1 + cos_w0) / 2 / a0, -(1 + cos_w0) / a0, (1 + cos_w0) / 2 / a0)
    a = (-2 * cos_w0 / a0, (1 - alpha) / a0)
    return biquad(x, b, a)


def passa_baixa(x: np.ndarray, freq: float, q: float = 0.707) -> np.ndarray:
    _, alpha, cos_w0, a0 = _coef_comum(freq, q)
    b = ((1 - cos_w0) / 2 / a0, (1 - cos_w0) / a0, (1 - cos_w0) / 2 / a0)
    a = (-2 * cos_w0 / a0, (1 - alpha) / a0)
    return biquad(x, b, a)


def passa_banda(x: np.ndarray, freq: float, q: float = 1.0) -> np.ndarray:
    _, alpha, cos_w0, a0 = _coef_comum(freq, q)
    b = (alpha / a0, 0.0, -alpha / a0)
    a = (-2 * cos_w0 / a0, (1 - alpha) / a0)
    return biquad(x, b, a)


def saturar(x: np.ndarray, drive: float) -> np.ndarray:
    return np.tanh(x * drive) / math.tanh(drive) if drive > 0 else x


def bitcrush(x: np.ndarray, bits: int, fator: int) -> np.ndarray:
    """Reduz resolucao e taxa de amostragem (efeito lo-fi)."""
    passos = 2 ** (bits - 1)
    y = np.round(x * passos) / passos
    if fator > 1:
        idx = (np.arange(len(y)) // fator) * fator
        y = y[idx]
    return y


def cluster_metalico(dur: float, transpor: float = 1.0) -> np.ndarray:
    """
    Seis osciladores quadrados nao harmonicos somados: e a tecnica usada nas
    caixas de ritmo analogicas classicas para chimbal e prato. As razoes de
    frequencia sao inarmonicas de proposito, e o que produz o timbre metalico.
    """
    freqs = [205.3, 304.4, 369.6, 522.7, 540.0, 800.0]
    n = n_amostras(dur)
    soma = np.zeros(n)
    for f in freqs:
        soma += quadrada(f * transpor, dur)
    return soma / len(freqs)


def normalizar(x: np.ndarray, pico: float = 0.89) -> np.ndarray:
    """Normaliza pelo pico e aplica micro fade nas pontas (evita estalo)."""
    m = float(np.max(np.abs(x)))
    if m > 1e-9:
        x = x * (pico / m)
    n_fade_in = min(32, len(x))
    x[:n_fade_in] *= np.linspace(0.0, 1.0, n_fade_in)
    n_fade_out = min(256, len(x))
    x[-n_fade_out:] *= np.linspace(1.0, 0.0, n_fade_out)
    return x


def salvar_wav(caminho: str, x: np.ndarray) -> int:
    x = np.clip(normalizar(x), -1.0, 1.0)
    pcm = (x * 32767.0).astype(np.int16)
    with wave.open(caminho, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    return len(pcm)


# ---------------------------------------------------------------------------
# Sintetizadores por familia
# ---------------------------------------------------------------------------

def bumbo(dur, f0, f1, dec_pitch, dec_amp, clique, drive=0.0):
    corpo = seno(varredura(dur, f0, f1, dec_pitch)) * env_exp(dur, dec_amp)
    ataque = passa_baixa(ruido(dur), 5200) * env_exp(dur, 0.004) * clique
    x = corpo + ataque
    return saturar(x, drive) if drive else x


def caixa(dur, f_tom_a, f_tom_b, dec_tom, dec_ruido, f_banda, q, mistura, crush=None):
    t_a = seno(np.full(n_amostras(dur), f_tom_a))
    t_b = seno(np.full(n_amostras(dur), f_tom_b))
    tom = (t_a * 0.6 + t_b * 0.4) * env_exp(dur, dec_tom)
    ruid = passa_banda(ruido(dur), f_banda, q) * env_exp(dur, dec_ruido)
    x = tom * (1.0 - mistura) + ruid * mistura
    if crush:
        x = bitcrush(x, crush[0], crush[1])
    return x


def chimbal(dur, dec, f_corte, transpor=1.0, sujeira=0.0):
    metal = cluster_metalico(dur, transpor)
    if sujeira:
        metal = metal + ruido(dur) * sujeira
    return passa_alta(metal, f_corte) * env_exp(dur, dec)


def palma(dur, n_batidas, espaco, dec_batida, dec_cauda, f_banda, q):
    n = n_amostras(dur)
    x = np.zeros(n)
    base = passa_banda(ruido(dur), f_banda, q)
    for i in range(n_batidas):
        desloc = n_amostras(espaco * i)
        if desloc >= n:
            break
        env = env_exp(dur - espaco * i, dec_batida)
        x[desloc:desloc + len(env)] += base[:len(env)] * env * (1.0 - 0.12 * i)
    x += base * env_exp(dur, dec_cauda) * 0.45
    return x


def tom_tom(dur, f0, f1, dec_pitch, dec_amp, ruido_mix=0.06):
    corpo = seno(varredura(dur, f0, f1, dec_pitch)) * env_exp(dur, dec_amp)
    pele = passa_banda(ruido(dur), f0 * 3.0, 1.2) * env_exp(dur, 0.02) * ruido_mix
    return corpo + pele


def prato(dur, dec, f_corte, transpor=1.0, ruido_mix=0.35, reverso=False):
    metal = cluster_metalico(dur, transpor)
    x = passa_alta(metal + ruido(dur) * ruido_mix, f_corte)
    x = x * env_exp(dur, dec, ataque=0.002)
    return x[::-1].copy() if reverso else x


def aro(dur, f_tom, dec, f_banda, q, mistura_tom=0.45):
    """Aro / rimshot / cross-stick: estalo curto de madeira com um tom junto."""
    tom = seno(np.full(n_amostras(dur), f_tom))
    corpo = passa_banda(ruido(dur), f_banda, q)
    return (tom * mistura_tom + corpo * (1 - mistura_tom)) * env_exp(dur, dec)


def sino(dur, f_a, f_b, dec, f_banda, q=1.4):
    """Cowbell e agogô: duas ondas quadradas desafinadas passadas por banda."""
    par = (quadrada(f_a, dur) + quadrada(f_b, dur)) * 0.5
    return passa_banda(par, f_banda, q) * env_exp(dur, dec)


def membrana(dur, f0, f1, dec_pitch, dec_amp, pele=0.22, f_pele=2600):
    """Conga, tamborim: membrana afinada, com mais pele que um tom de bateria."""
    corpo = seno(varredura(dur, f0, f1, dec_pitch)) * env_exp(dur, dec_amp)
    estalo = passa_banda(ruido(dur), f_pele, 1.5) * env_exp(dur, 0.012) * pele
    return corpo + estalo


def chocalho(dur, dec, f_corte, ataque=0.010):
    """Chocalho: ruído agudo com ataque suave, não instantâneo."""
    return passa_alta(ruido(dur), f_corte) * env_exp(dur, dec, ataque=ataque)


def vinil(dur):
    """Chiado de vinil com estalos esparsos."""
    base = passa_banda(ruido(dur), 2200, 0.6) * 0.35
    estalos = np.zeros(n_amostras(dur))
    for pos in rng.integers(0, n_amostras(dur) - 200, 14):
        env = env_exp(0.004, 0.0008)
        estalos[pos:pos + len(env)] += rng.uniform(-1, 1, len(env)) * env
    return (base + estalos) * env_exp(dur, dur * 0.45, ataque=0.004)


def subida(dur):
    """Riser: ruído filtrado subindo, com envelope crescente."""
    t = tempo(dur)
    x = ruido(dur)
    # varredura de corte feita por partes: um biquad por bloco de 20 ms
    passo = n_amostras(0.02)
    saida = np.zeros_like(x)
    for i in range(0, len(x), passo):
        fim = min(i + passo, len(x))
        f = 300 * (1 - i / len(x)) + 9000 * (i / len(x))
        saida[i:fim] = passa_alta(x[i:fim], f)
    return saida * (t / max(t[-1], 1e-9)) ** 1.6


def impacto(dur):
    """Baque grave com cauda de ruído: acento de virada."""
    grave = seno(varredura(dur, 150, 38, 0.09)) * env_exp(dur, 0.42)
    corpo = passa_baixa(ruido(dur), 900) * env_exp(dur, 0.28) * 0.5
    return saturar(grave + corpo, 1.8)


# ---------------------------------------------------------------------------
# Catalogo: 8 faixas x 5 sons
# ---------------------------------------------------------------------------
# Cada entrada e (id_do_som, rotulo_na_UI, funcao_de_sintese)

FAIXAS = [
    {
        "id": "bd1", "codigo": "BD1", "nome": "BUMBO 1", "cor": "0xEB4F98",
        "sons": [
            ("redondo",  "Redondo",  lambda: bumbo(0.70, 120, 48, 0.035, 0.45, 0.15)),
            ("seco",     "Seco",     lambda: bumbo(0.30, 145, 55, 0.020, 0.16, 0.28)),
            ("sub",      "Sub",      lambda: bumbo(1.20,  92, 37, 0.060, 0.90, 0.05)),
            ("estalado", "Estalado", lambda: bumbo(0.50, 185, 52, 0.014, 0.28, 0.55)),
            ("vintage",  "Vintage",  lambda: bumbo(0.80, 112, 46, 0.050, 0.55, 0.18, drive=2.6)),
        ],
    },
    {
        # O segundo bumbo existe para conversar com o primeiro: mais curto e
        # mais leve, para caber nos vãos sem embolar o grave.
        "id": "bd2", "codigo": "BD2", "nome": "BUMBO 2", "cor": "0xED74B3",
        "sons": [
            ("curto",      "Curto",      lambda: bumbo(0.22, 132, 58, 0.018, 0.11, 0.20)),
            ("fantasma",   "Fantasma",   lambda: bumbo(0.18, 105, 50, 0.022, 0.08, 0.06)),
            ("distorcido", "Distorcido", lambda: bumbo(0.40, 160, 60, 0.020, 0.24, 0.30, drive=5.5)),
            ("alto",       "Alto",       lambda: bumbo(0.34, 210, 78, 0.016, 0.20, 0.34)),
            ("clique",     "Clique",     lambda: bumbo(0.14, 240, 90, 0.010, 0.06, 0.75)),
        ],
    },
    {
        "id": "sd", "codigo": "SD", "nome": "CAIXA", "cor": "0xEE8139",
        "sons": [
            ("classica", "Clássica", lambda: caixa(0.35, 185, 330, 0.055, 0.13, 2400, 0.85, 0.55)),
            ("aguda",    "Aguda",    lambda: caixa(0.26, 255, 430, 0.035, 0.09, 3600, 1.10, 0.62)),
            ("gorda",    "Gorda",    lambda: caixa(0.52, 148, 268, 0.090, 0.24, 1750, 0.70, 0.48)),
            ("rimshot",  "Rimshot",  lambda: caixa(0.14, 410, 720, 0.018, 0.045, 4200, 1.60, 0.45)),
            ("lofi",     "Lo-Fi",    lambda: caixa(0.32, 190, 320, 0.050, 0.15, 2200, 0.80, 0.58, crush=(6, 3))),
        ],
    },
    {
        "id": "cp", "codigo": "CP", "nome": "PALMA", "cor": "0xF8D45D",
        "sons": [
            ("simples",  "Simples",  lambda: palma(0.38, 3, 0.011, 0.006, 0.075, 1800, 1.1)),
            ("dupla",    "Dupla",    lambda: palma(0.42, 5, 0.013, 0.005, 0.085, 2000, 1.3)),
            ("larga",    "Larga",    lambda: palma(0.60, 4, 0.020, 0.010, 0.160, 1500, 0.8)),
            ("seca",     "Seca",     lambda: palma(0.18, 2, 0.008, 0.004, 0.035, 2600, 1.6)),
            ("ambiente", "Ambiente", lambda: palma(0.95, 4, 0.014, 0.008, 0.300, 1700, 0.9)),
        ],
    },
    {
        "id": "ch", "codigo": "CH", "nome": "CHIMBAL FECH", "cor": "0x915FF6",
        "sons": [
            ("curto",    "Curto",    lambda: chimbal(0.10, 0.020, 8200)),
            ("apertado", "Apertado", lambda: chimbal(0.07, 0.013, 9500)),
            ("metalico", "Metálico", lambda: chimbal(0.13, 0.028, 6800, transpor=1.18)),
            ("suave",    "Suave",    lambda: chimbal(0.12, 0.026, 7000, transpor=0.92)),
            ("sujo",     "Sujo",     lambda: chimbal(0.11, 0.024, 7600, sujeira=0.55)),
        ],
    },
    {
        "id": "oh", "codigo": "OH", "nome": "CHIMBAL ABER", "cor": "0xB28EF8",
        "sons": [
            ("longo",     "Longo",     lambda: chimbal(0.85, 0.30, 7600)),
            ("medio",     "Médio",     lambda: chimbal(0.50, 0.16, 8000)),
            ("brilhante", "Brilhante", lambda: chimbal(0.62, 0.21, 9800, transpor=1.25)),
            ("escuro",    "Escuro",    lambda: chimbal(0.70, 0.24, 5600, transpor=0.85)),
            ("meio",      "Meio",      lambda: chimbal(0.28, 0.085, 8400)),
        ],
    },
    {
        "id": "tt", "codigo": "TT", "nome": "TOM", "cor": "0xE24C3C",
        "sons": [
            ("grave",     "Grave",     lambda: tom_tom(0.75, 165,  92, 0.070, 0.32)),
            ("medio",     "Médio",     lambda: tom_tom(0.60, 235, 132, 0.060, 0.26)),
            ("agudo",     "Agudo",     lambda: tom_tom(0.48, 330, 190, 0.050, 0.20)),
            ("surdo",     "Surdo",     lambda: tom_tom(1.05, 120,  62, 0.090, 0.45)),
            ("sintetico", "Sintético", lambda: tom_tom(0.55, 420, 105, 0.110, 0.24, ruido_mix=0.0)),
        ],
    },
    {
        "id": "rs", "codigo": "RS", "nome": "ARO", "cor": "0x5C8AF7",
        "sons": [
            ("rimshot", "Rimshot", lambda: aro(0.10, 1720, 0.017, 3200, 2.2)),
            ("clave",   "Clave",   lambda: aro(0.14, 2450, 0.026, 2600, 3.0, mistura_tom=0.85)),
            ("bloco",   "Bloco",   lambda: aro(0.13, 1180, 0.022, 2600, 1.8, mistura_tom=0.70)),
            ("cruzado", "Cruzado", lambda: aro(0.08,  900, 0.013, 4200, 2.6, mistura_tom=0.30)),
            ("metal",   "Metal",   lambda: aro(0.16, 3100, 0.030, 5200, 3.4, mistura_tom=0.55)),
        ],
    },
    {
        "id": "pc", "codigo": "PC", "nome": "PERCUSSAO", "cor": "0x71E5EE",
        "sons": [
            ("cowbell",  "Cowbell",  lambda: sino(0.40, 540, 800, 0.13, 2400)),
            ("agogo",    "Agogô",    lambda: sino(0.30, 780, 1170, 0.10, 3200, q=1.8)),
            ("chocalho", "Chocalho", lambda: chocalho(0.22, 0.045, 6200)),
            ("conga",    "Conga",    lambda: membrana(0.40, 300, 205, 0.055, 0.16)),
            ("tamborim", "Tamborim", lambda: membrana(0.16, 620, 430, 0.030, 0.055, pele=0.40, f_pele=4200)),
        ],
    },
    {
        # No VST esta linha recebe um loop. Aqui o kit é todo de disparo único,
        # então ela virou a track de textura e acento: o que ela toca são
        # camadas de ambiente, não um loop sincronizado ao andamento.
        "id": "lp", "codigo": "LP", "nome": "TEXTURA", "cor": "0x84E059",
        "sons": [
            ("vinil",   "Vinil",   lambda: vinil(0.70)),
            ("reverso", "Reverso", lambda: prato(1.20, 0.40, 5200, reverso=True)),
            ("subida",  "Subida",  lambda: subida(0.90)),
            ("ruido",   "Ruído",   lambda: passa_banda(ruido(0.30), 1400, 0.7) * env_exp(0.30, 0.075)),
            ("impacto", "Impacto", lambda: impacto(0.95)),
        ],
    },
]
# ---------------------------------------------------------------------------
# Geracao
# ---------------------------------------------------------------------------

CABECALHO_SWIFT = """\
//  CatalogoGerado.swift
//  Batutelli Mobile
//
//  ARQUIVO GERADO AUTOMATICAMENTE — não edite à mão.
//  Origem: Tools/gerar_samples.py  (rode `python3 Tools/gerar_samples.py`)
//
//  Este catálogo e os arquivos .wav em Samples/ saem da mesma tabela,
//  então nome de arquivo e entrada de catálogo não podem divergir.

import Foundation

extension CatalogoDeSamples {

    /// As 10 tracks do Batutelli Mobile, cada uma com 5 sons pré-carregados.
    /// Códigos, nomes e cores vêm da versão VST3/AU.
    static let faixasPadrao: [FaixaCatalogo] = [
"""


def main() -> None:
    os.makedirs(DIR_SAMPLES, exist_ok=True)
    os.makedirs(DIR_CATALOGO, exist_ok=True)

    linhas = [CABECALHO_SWIFT]
    total_amostras = 0
    total_bytes = 0

    for indice_faixa, faixa in enumerate(FAIXAS):
        print(f"\n[{faixa['codigo']} — {faixa['nome']}]")
        linhas.append("        FaixaCatalogo(")
        linhas.append(f'            id: "{faixa["id"]}",')
        linhas.append(f'            codigo: "{faixa["codigo"]}",')
        linhas.append(f'            nome: "{faixa["nome"]}",')
        linhas.append(f"            indice: {indice_faixa},")
        linhas.append(f'            cor: {faixa["cor"]},')
        linhas.append("            sons: [")

        for id_som, rotulo, fabrica in faixa["sons"]:
            nome_arquivo = f'{faixa["id"]}_{id_som}'
            caminho = os.path.join(DIR_SAMPLES, nome_arquivo + ".wav")
            n = salvar_wav(caminho, fabrica())
            tam = os.path.getsize(caminho)
            total_amostras += n
            total_bytes += tam
            print(f"  {rotulo:<14} {n / SR:5.2f}s  {tam / 1024:6.1f} KB  {nome_arquivo}.wav")
            linhas.append(
                f'                SomCatalogo(id: "{id_som}", '
                f'rotulo: "{rotulo}", arquivo: "{nome_arquivo}"),'
            )

        linhas.append("            ]")
        linhas.append("        ),")

    linhas.append("    ]")
    linhas.append("}")

    caminho_swift = os.path.join(DIR_CATALOGO, "CatalogoGerado.swift")
    with open(caminho_swift, "w", encoding="utf-8") as f:
        f.write("\n".join(linhas) + "\n")

    n_faixas = len(FAIXAS)
    n_sons = sum(len(f["sons"]) for f in FAIXAS)
    print(
        f"\n{n_faixas} tracks x {n_sons // n_faixas} sons = {n_sons} amostras"
        f"  |  {total_amostras / SR:.1f}s de audio  |  {total_bytes / 1024 / 1024:.2f} MB"
    )
    print(f"Catalogo Swift: {os.path.relpath(caminho_swift, RAIZ)}")


if __name__ == "__main__":
    main()
