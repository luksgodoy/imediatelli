#!/usr/bin/env python3
"""
Desenha uma prévia da tela do app a partir do próprio código.

IMPORTANTE: isto NÃO é um screenshot do app compilado. É um desenho em HTML
que reproduz o layout do SwiftUI, alimentado pelos valores reais do projeto:

  · a paleta sai de UI/Tema.swift
  · as tracks, os códigos, as cores e os nomes dos sons saem de
    Model/CatalogoGerado.swift
  · as medidas (largura do rótulo, altura da linha, espaçamentos, alturas dos
    painéis) saem de UI/Tema.swift e das views
  · o padrão mostrado na grade sai do gerador de verdade, pelo porte em
    Tools/testar_gerador.py

Serve para conferir composição, contraste e se tudo cabe na tela. Não prova
nada sobre compilar: se uma view estiver com erro de tipo, esta prévia continua
saindo bonita.

Uso:
    python3 Tools/render_previa.py [semente] [track|sorteio]
"""

from __future__ import annotations

import os
import re
import struct
import subprocess
import sys
import zlib

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(RAIZ, "Tools"))

from testar_gerador import (  # noqa: E402
    FAIXAS, PASSOS, Rnd, caracter_padrao, gerar,
)

TEMA = os.path.join(RAIZ, "Batutelli", "UI", "Tema.swift")
CATALOGO = os.path.join(RAIZ, "Batutelli", "Model", "CatalogoGerado.swift")
CHROME = "/opt/pw-browsers/chromium-1194/chrome-linux/chrome"

# iPhone 15 Pro, em pontos
LARGURA = 393
ALTURA = 852
SEGURO_TOPO = 59
SEGURO_BASE = 34
ESCALA = 3
RODAPE = 34          # tarja de aviso, fora da área do app
FOLGA = 260          # sobra de janela; a imagem é recortada depois


# ---------------------------------------------------------------------------
# Leitura dos valores reais do projeto
# ---------------------------------------------------------------------------

def ler_paleta() -> dict[str, str]:
    texto = open(TEMA, encoding="utf-8").read()
    cores = {}
    for m in re.finditer(r'static let (\w+)\s*=\s*Color\(hex:\s*0x([0-9A-Fa-f]{6})\)', texto):
        cores[m.group(1)] = "#" + m.group(2).upper()
    return cores


def ler_metricas() -> dict[str, float]:
    texto = open(TEMA, encoding="utf-8").read()
    return {m.group(1): float(m.group(2))
            for m in re.finditer(r'static let (\w+):\s*CGFloat\s*=\s*([\d.]+)', texto)}


def ler_tracks() -> list[dict]:
    texto = open(CATALOGO, encoding="utf-8").read()
    tracks = []
    for bloco in texto.split("FaixaCatalogo(")[1:]:
        tracks.append({
            "codigo": re.search(r'codigo: "([^"]+)"', bloco).group(1),
            "nome": re.search(r'nome: "([^"]+)"', bloco).group(1),
            "cor": "#%06X" % int(re.search(r'cor: 0x([0-9A-Fa-f]{6})', bloco).group(1), 16),
            "sons": re.findall(r'rotulo: "([^"]+)"', bloco),
        })
    return tracks


# ---------------------------------------------------------------------------
# Desenho
# ---------------------------------------------------------------------------

def montar_html(semente: int, aba: str = "track") -> str:
    C = ler_paleta()
    M = ler_metricas()
    tracks = ler_tracks()

    # padrão real, do mesmo gerador do app
    rnd = Rnd(semente)
    caracter = caracter_padrao(
        densidade=rnd.real(0.25, 0.85), caos=rnd.real(0.04, 0.55),
        randvel=rnd.real(0.10, 0.65), subbatidas=rnd.real(0.05, 0.50),
        acento=rnd.real(0.30, 0.90), drift=rnd.real(0.10, 0.65),
        modelo=rnd.um_de(["RETO", "SUAVE", "FIRME", "MINIMAL"]))
    sons = [rnd.inteiro(5) for _ in range(FAIXAS)]
    padrao = gerar(caracter, semente * 0x2545F4914F6CDD1D % (1 << 64) + 1)

    selecionada = 4          # CH, para o painel de baixo
    cursor = 5               # passo tocando
    util = ALTURA - SEGURO_TOPO - SEGURO_BASE - 4

    # As alturas fixas são as mesmas somadas pelo VStack de TelaPrincipal.
    h_transporte = 10 * 2 + 30 + 8 + 48
    h_aleatorio = 8 * 2 + 34 + 6 + 28
    h_inferior = 8 * 2 + 24 + 8 + (124 if aba == "track" else 168)
    h_grade = util - h_transporte - h_aleatorio - h_inferior - 8 * 3

    linha = min(max((h_grade - 11 - FAIXAS * M["espacoDaCelula"]) / FAIXAS,
                    M["alturaMinimaDaLinha"]), M["alturaMaximaDaLinha"])
    largura_celula = ((LARGURA - 20 - M["larguraDoRotulo"] - M["espacoDaCelula"])
                      - (PASSOS - 1) * M["espacoDaCelula"]) / PASSOS

    def celulas_da_track(f: int) -> str:
        saida = []
        for s in range(PASSOS):
            v = padrao["vel"][f][s]
            div = padrao["sub"][f][s]
            fundo = C["painel"] if s % 4 == 0 else C["celulaApagada"]
            realce = (f'<i style="position:absolute;inset:0;background:{C["ciano"]};'
                      f'opacity:.15;border-radius:2px"></i>' if s == cursor else "")
            barras = ""
            if v > 0:
                altura = max((linha - 2) * v, 3)
                opacidade = 0.55 + 0.45 * v
                tiras = "".join(
                    f'<i style="flex:1;background:{tracks[f]["cor"]};'
                    f'opacity:{opacidade:.2f};border-radius:1px"></i>'
                    for _ in range(div))
                barras = (f'<div style="position:absolute;left:1px;right:1px;bottom:1px;'
                          f'height:{altura:.1f}px;display:flex;gap:1px">{tiras}</div>')
            saida.append(
                f'<div style="position:relative;width:{largura_celula:.2f}px;'
                f'height:{linha:.1f}px;background:{fundo};border-radius:2px">'
                f'{barras}{realce}</div>')
        return "".join(saida)

    def rotulo(f: int) -> str:
        t = tracks[f]
        sel = f == selecionada
        return (
            f'<div style="width:{M["larguraDoRotulo"]}px;height:{linha:.1f}px;'
            f'background:{C["painelAlto"] if sel else C["painel"]};border-radius:4px;'
            f'display:flex;align-items:center;gap:5px;padding:0 5px;box-sizing:border-box">'
            f'<i style="width:8px;height:8px;background:{t["cor"]};border-radius:1px;'
            f'flex:none"></i>'
            f'<span style="font-size:11px;font-weight:{700 if sel else 400};'
            f'color:{t["cor"] if sel else C["texto"]}">{t["codigo"]}</span></div>')

    regua = "".join(
        f'<div style="width:{largura_celula:.2f}px;text-align:center;font-size:8px;'
        f'font-weight:600;color:{C["ciano"] if s == cursor else C["textoApagado"]}">'
        f'{s + 1 if s % 4 == 0 else ""}</div>' for s in range(PASSOS))

    linhas_grade = "".join(
        f'<div style="display:flex;gap:{M["espacoDaCelula"]}px;'
        f'margin-bottom:{M["espacoDaCelula"]}px">{rotulo(f)}'
        f'<div style="display:flex;gap:{M["espacoDaCelula"]}px">'
        f'{celulas_da_track(f)}</div></div>' for f in range(FAIXAS))

    medidor = "".join(
        f'<i style="width:4px;height:14px;border-radius:1px;background:'
        f'{(C["verde"] if i < 11 else C["amarelo"]) if i < 12 else C["painelAlto"]}">'
        f'</i>' for i in range(14))

    t_sel = tracks[selecionada]
    pilulas = "".join(
        f'<div style="flex:1;height:32px;border-radius:4px;display:flex;'
        f'align-items:center;justify-content:center;font-size:10px;'
        f'font-weight:{700 if i == sons[selecionada] else 400};'
        f'background:{t_sel["cor"] if i == sons[selecionada] else C["painelAlto"]};'
        f'color:{C["fundo"] if i == sons[selecionada] else C["textoFraco"]}">{s}</div>'
        for i, s in enumerate(t_sel["sons"]))

    def deslizante(titulo, texto_valor, fracao, cor, bipolar=False):
        if bipolar:
            preenche = (f'<i style="position:absolute;left:50%;width:{abs(fracao - .5) * 100:.0f}%;'
                        f'top:0;bottom:0;background:{cor};opacity:.75;border-radius:99px"></i>')
        else:
            preenche = (f'<i style="position:absolute;left:0;width:{fracao * 100:.0f}%;'
                        f'top:0;bottom:0;background:{cor};opacity:.75;border-radius:99px"></i>')
        return (
            f'<div style="flex:1">'
            f'<div style="display:flex;justify-content:space-between;margin-bottom:3px">'
            f'<span style="font-size:9px;font-weight:600;letter-spacing:.8px;'
            f'color:{C["textoFraco"]}">{titulo.upper()}</span>'
            f'<span style="font-size:10px;font-weight:700;color:{cor}">{texto_valor}</span>'
            f'</div>'
            f'<div style="position:relative;height:26px;display:flex;align-items:center">'
            f'<i style="position:absolute;left:0;right:0;height:26px;'
            f'background:{C["painelAlto"]};border-radius:99px"></i>{preenche}'
            f'<i style="position:absolute;left:calc({fracao * 100:.0f}% - 7px);width:14px;'
            f'height:14px;border-radius:99px;background:{cor}"></i></div></div>')

    def botao(rotulo_, fundo, cor_texto, altura, fonte=12, largura=None):
        w = f"width:{largura}px;flex:none;" if largura else "flex:1;"
        return (f'<div style="{w}height:{altura}px;background:{fundo};border-radius:4px;'
                f'display:flex;align-items:center;justify-content:center;'
                f'font-size:{fonte}px;font-weight:700;letter-spacing:.6px;'
                f'color:{cor_texto}">{rotulo_}</div>')

    variacoes = "".join(
        botao(v, C["rosa"] if v == "A" else C["painelAlto"],
              C["fundo"] if v == "A" else C["texto"], 28, 13, 30)
        for v in ["A", "B", "C", "D"])

    # --- conteúdo da aba SORTEIO ---
    def par(a, b):
        return f'<div style="display:flex;gap:10px;margin-top:8px">{a}{b}</div>'

    modelos = "".join(
        f'<div style="flex:1;height:28px;border-radius:4px;display:flex;'
        f'align-items:center;justify-content:center;font-size:10px;'
        f'font-weight:{700 if m == caracter["modelo"] else 400};'
        f'background:{C["ciano"] if m == caracter["modelo"] else C["painelAlto"]};'
        f'color:{C["fundo"] if m == caracter["modelo"] else C["textoFraco"]}">{m}</div>'
        for m in ["RETO", "SUAVE", "FIRME", "MINIMAL"])

    conteudo_sorteio = (
        f'<div style="margin-top:8px">'
        f'<div style="font-size:9px;font-weight:600;letter-spacing:.8px;'
        f'color:{C["textoFraco"]};margin-bottom:4px">GROOVE</div>'
        f'<div style="display:flex;gap:5px">{modelos}</div>'
        + par(deslizante("Densidade", f'{caracter["densidade"]*100:.0f}%',
                         caracter["densidade"], C["amarelo"]),
              deslizante("Caos", f'{caracter["caos"]*100:.0f}%',
                         caracter["caos"], C["rosa"]))
        + par(deslizante("Rnd Vel", f'{caracter["randvel"]*100:.0f}%',
                         caracter["randvel"], C["verde"]),
              deslizante("Sub-batida", f'{caracter["subbatidas"]*100:.0f}%',
                         caracter["subbatidas"], C["verde"]))
        + par(deslizante("Acento", f'{caracter["acento"]*100:.0f}%',
                         caracter["acento"], C["amarelo"]),
              deslizante("Evolução", "30%", 0.30, C["rosa"]))
        + '</div>')

    conteudo_track = (
        f'<div style="margin-top:8px">'
        f'<div style="display:flex;align-items:center;gap:6px">'
        f'<i style="width:8px;height:8px;background:{t_sel["cor"]};border-radius:1px"></i>'
        f'<span style="font-size:13px;font-weight:800;color:{t_sel["cor"]}">'
        f'{t_sel["codigo"]}</span>'
        f'<span style="font-size:10px;color:{C["textoFraco"]}">{t_sel["nome"]}</span>'
        f'<div style="flex:1"></div>'
        + "".join(botao(x, C["painelAlto"], C["textoFraco"], 22, 10, 26)
                  for x in ["M", "S", "×", "▶"])
        + f'</div><div style="display:flex;gap:4px;margin-top:8px">{pilulas}</div>'
        + f'<div style="display:flex;gap:10px;margin-top:8px">'
        + deslizante("Nível", "62%", .62, t_sel["cor"])
        + deslizante("Pan", "C", .5, t_sel["cor"], bipolar=True)
        + deslizante("Tune", "+0 st", .5, t_sel["cor"])
        + '</div></div>')

    ativa_track = aba == "track"
    conteudo_aba = conteudo_track if ativa_track else conteudo_sorteio

    return f"""<html><head><meta charset="utf-8"><style>
* {{ margin:0; padding:0; box-sizing:border-box;
     font-family:"DejaVu Sans Mono",ui-monospace,monospace;
     -webkit-font-smoothing:antialiased; }}
html, body {{ background:#000; }}
body {{ min-width:{LARGURA}px; display:flex; justify-content:center;
        align-items:flex-start; }}
.moldura {{ width:{LARGURA}px; height:{ALTURA + RODAPE}px; flex:none; }}
.tela {{ width:{LARGURA}px; height:{ALTURA}px; background:{C["fundo"]};
         position:relative; overflow:hidden; }}
.painel {{ background:{C["painel"]}; border:1px solid {C["borda"]};
           border-radius:6px; }}
</style></head><body>
<div class="moldura">
<div class="tela">
  <div style="height:{SEGURO_TOPO}px;display:flex;align-items:flex-end;
              justify-content:space-between;padding:0 28px 6px;
              font-size:12px;font-weight:600;color:{C["texto"]}">
    <span>9:41</span><span style="letter-spacing:2px">▮▮▮ ⏻</span></div>

  <div style="padding:0 10px;display:flex;flex-direction:column;gap:8px;
              height:{ALTURA - SEGURO_TOPO - SEGURO_BASE}px">

    <!-- transporte -->
    <div class="painel" style="padding:10px;height:{h_transporte}px;overflow:hidden">
      <div style="display:flex;justify-content:space-between;align-items:flex-start">
        <div>
          <div style="font-size:17px;font-weight:800;letter-spacing:1.5px;
                      color:{C["amarelo"]}">BATUTELLI</div>
          <div style="font-size:7px;font-weight:600;letter-spacing:.6px;
                      color:{C["ciano"]}">294 RECORDS · CAIXA DE RITMO</div>
        </div>
        <div style="text-align:right">
          <div style="font-size:9px;font-weight:600;color:{C["textoFraco"]};
                      margin-bottom:2px">PASSO 0{cursor + 1}/16</div>
          <div style="display:flex;gap:2px">{medidor}</div>
        </div>
      </div>
      <div style="display:flex;align-items:center;gap:10px;margin-top:8px">
        <div style="width:48px;height:48px;background:{C["rosa"]};border-radius:6px;
                    display:flex;align-items:center;justify-content:center;
                    font-size:17px;color:{C["fundo"]}">■</div>
        <div>
          <div style="font-size:9px;font-weight:600;letter-spacing:.8px;
                      color:{C["textoFraco"]}">BPM</div>
          <div style="font-size:30px;font-weight:700;color:{C["verde"]};
                      line-height:1.05">121</div>
        </div>
        <div style="display:flex;flex-direction:column;gap:2px">
          <i style="width:22px;height:15px;background:{C["painelAlto"]};border-radius:3px;
                    display:flex;align-items:center;justify-content:center;
                    font-size:8px;font-style:normal;color:{C["textoFraco"]}">+</i>
          <i style="width:22px;height:15px;background:{C["painelAlto"]};border-radius:3px;
                    display:flex;align-items:center;justify-content:center;
                    font-size:8px;font-style:normal;color:{C["textoFraco"]}">−</i>
        </div>
        <div style="flex:1"></div>
        {botao("TAP", C["painelAlto"], C["ciano"], 40, 11, 42)}
        <div style="text-align:right">
          <div><span style="font-size:9px;font-weight:600;color:{C["textoFraco"]}">VAR
               </span><span style="font-size:15px;font-weight:800;
               color:{C["rosa"]}">A</span></div>
          <div style="font-size:8px;color:{C["textoApagado"]}">VOLTA 068</div>
        </div>
      </div>
    </div>

    <!-- grade -->
    <div style="height:{h_grade:.0f}px">
      <div style="display:flex;gap:{M["espacoDaCelula"]}px;margin-bottom:{M["espacoDaCelula"]}px">
        <div style="width:{M["larguraDoRotulo"]}px"></div>
        <div style="display:flex;gap:{M["espacoDaCelula"]}px;height:11px;
                    align-items:center">{regua}</div>
      </div>
      {linhas_grade}
    </div>

    <!-- painel aleatório -->
    <div class="painel" style="padding:8px;height:{h_aleatorio}px;overflow:hidden">
      <div style="display:flex;gap:6px">
        {botao("ALEATORIO", C["rosa"], C["fundo"], 34)}
        {botao("GERAR", C["amarelo"], C["fundo"], 34)}
        {botao("EVOLUIR", C["verde"], C["fundo"], 34)}
      </div>
      <div style="display:flex;gap:6px;margin-top:6px">
        {variacoes}
        {botao("ENCADEAR", C["painelAlto"], C["textoFraco"], 28, 10)}
        {botao("LIMPAR", C["painelAlto"], C["texto"], 28, 10)}
      </div>
    </div>

    <!-- painel inferior -->
    <div class="painel" style="padding:8px;height:{h_inferior}px;overflow:hidden">
      <div style="display:flex;gap:6px">
        {botao("TRACK", C["texto"] if ativa_track else C["painelAlto"],
               C["fundo"] if ativa_track else C["textoFraco"], 24, 10)}
        {botao("SORTEIO", C["painelAlto"] if ativa_track else C["texto"],
               C["textoFraco"] if ativa_track else C["fundo"], 24, 10)}
        {botao("KIT", C["ciano"], C["fundo"], 24, 10, 52)}
      </div>
      {conteudo_aba}
    </div>
  </div>

  <div style="height:{SEGURO_BASE}px;display:flex;align-items:center;
              justify-content:center">
    <i style="width:134px;height:5px;border-radius:99px;background:#3E3E52"></i></div>
</div>

<div style="height:{RODAPE}px;background:#000;display:flex;align-items:center;
            justify-content:center;font-size:8px;letter-spacing:.5px;
            color:#8A8AA0;text-align:center;border-top:1px solid #24243A">
  SIMULAÇÃO DESENHADA A PARTIR DO CÓDIGO — NÃO É O APP COMPILADO
</div>
</div>
</body></html>"""


def ler_png(caminho: str):
    d = open(caminho, "rb").read()
    pos, idat = 8, b""
    while pos < len(d):
        n = struct.unpack(">I", d[pos:pos + 4])[0]
        tipo = d[pos + 4:pos + 8]
        if tipo == b"IHDR":
            largura, altura, _, cor = struct.unpack(">IIBB", d[pos + 8:pos + 18])
        elif tipo == b"IDAT":
            idat += d[pos + 8:pos + 8 + n]
        elif tipo == b"IEND":
            break
        pos += 12 + n
    canais = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[cor]
    bruto = zlib.decompress(idat)
    lb = largura * canais
    img = bytearray(altura * lb)
    ant = bytearray(lb)
    p = 0
    for y in range(altura):
        f = bruto[p]; p += 1
        lin = bytearray(bruto[p:p + lb]); p += lb
        for i in range(lb):
            a = lin[i - canais] if i >= canais else 0
            b = ant[i]
            c = ant[i - canais] if i >= canais else 0
            if f == 1: lin[i] = (lin[i] + a) & 255
            elif f == 2: lin[i] = (lin[i] + b) & 255
            elif f == 3: lin[i] = (lin[i] + (a + b) // 2) & 255
            elif f == 4:
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                lin[i] = (lin[i] + (a if pa <= pb and pa <= pc
                                    else (b if pb <= pc else c))) & 255
        img[y * lb:(y + 1) * lb] = lin
        ant = lin
    return img, largura, altura, canais


def escrever_png(caminho: str, img: bytearray, largura: int, altura: int, canais: int):
    lb = largura * canais
    linhas = b"".join(b"\x00" + bytes(img[y * lb:(y + 1) * lb]) for y in range(altura))

    def chunk(tipo: bytes, dados: bytes) -> bytes:
        return (struct.pack(">I", len(dados)) + tipo + dados
                + struct.pack(">I", zlib.crc32(tipo + dados) & 0xFFFFFFFF))

    tipo_cor = {1: 0, 3: 2, 4: 6}[canais]
    cabecalho = struct.pack(">IIBBBBB", largura, altura, 8, tipo_cor, 0, 0, 0)
    with open(caminho, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", cabecalho)
                + chunk(b"IDAT", zlib.compress(linhas, 9)) + chunk(b"IEND", b""))


def main() -> None:
    semente = int(sys.argv[1]) if len(sys.argv) > 1 else 7
    aba = sys.argv[2] if len(sys.argv) > 2 else "track"
    bruto_png = "/tmp/previa_bruta.png"
    base = "previa" if aba == "track" else f"previa-{aba}"
    destino_png = os.path.join(RAIZ, "docs", base + ".png")
    destino_html = os.path.join(RAIZ, "docs", base + ".html")
    os.makedirs(os.path.dirname(destino_png), exist_ok=True)

    with open(destino_html, "w", encoding="utf-8") as f:
        f.write(montar_html(semente, aba))

    # A janela vai folgada de propósito: com a altura exata, este Chromium
    # corta a renderização perto de 800 pt e come a barra inicial e a tarja.
    # Renderizar com sobra e recortar depois é determinístico.
    subprocess.run([
        CHROME, "--headless", "--disable-gpu", "--no-sandbox", "--hide-scrollbars",
        f"--force-device-scale-factor={ESCALA}",
        f"--window-size={LARGURA},{ALTURA + RODAPE + FOLGA}",
        f"--screenshot={bruto_png}", f"file://{destino_html}",
    ], check=True, capture_output=True, timeout=180)

    img, largura, altura, canais = ler_png(bruto_png)
    alvo = (ALTURA + RODAPE) * ESCALA
    if altura < alvo:
        raise SystemExit(f"render saiu com {altura} linhas, esperava ao menos {alvo}")
    lb = largura * canais
    escrever_png(destino_png, img[:alvo * lb], largura, alvo, canais)

    # confere que o rodapé realmente entrou
    ultima = max(y for y in range(alvo)
                 if max(img[y * lb:(y + 1) * lb]) > 24)
    print(f"{os.path.relpath(destino_png, RAIZ)}  {largura}x{alvo}  "
          f"{os.path.getsize(destino_png) / 1024:.0f} KB  ·  "
          f"{os.path.relpath(destino_html, RAIZ)}  "
          f"{os.path.getsize(destino_html) / 1024:.0f} KB")
    print(f"conteúdo até {ultima / ESCALA:.0f} pt de {ALTURA + RODAPE} — "
          f"tarja de aviso: {'presente' if ultima > ALTURA * ESCALA else 'AUSENTE'}")


if __name__ == "__main__":
    main()
