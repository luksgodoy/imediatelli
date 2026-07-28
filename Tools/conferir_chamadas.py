#!/usr/bin/env python3
"""
Confere chamadas contra declarações no código Swift do projeto.

Não substitui o compilador — nem tenta. É o que dá para verificar sem um
toolchain Swift: o app usa dezenas de tipos próprios, e a classe de erro mais
comum ao escrever Swift à mão é errar rótulo, ordem ou quantidade de argumento
numa chamada a um tipo do próprio projeto. Isso aqui pega essa classe.

O que confere:
  · inicializadores (memberwise sintetizado de struct + init explícito)
  · métodos declarados nos tipos do projeto
  · rótulos, ordem e obrigatoriedade dos argumentos
  · closure final ocupando o último parâmetro (quando ambígua com o corpo de
    um `if`/`guard`, aceita as duas leituras)

O que NÃO confere (precisa de compilador):
  · tipos dos argumentos
  · qualquer coisa de SwiftUI, AVFoundation ou Foundation
  · inferência, genéricos, result builders

Uso:
    python3 Tools/conferir_chamadas.py
"""

from __future__ import annotations

import glob
import os
import re
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def sem_comentarios(t: str) -> str:
    t = re.sub(r'/\*.*?\*/', '', t, flags=re.S)
    return re.sub(r'//[^\n]*', '', t)


def corpo_do_tipo(texto: str, inicio: int) -> str:
    """Devolve o corpo entre chaves a partir da abertura em `inicio`."""
    nivel, i = 0, inicio
    while i < len(texto):
        if texto[i] == '{':
            nivel += 1
            if nivel == 1:
                comeco = i + 1
        elif texto[i] == '}':
            nivel -= 1
            if nivel == 0:
                return texto[comeco:i]
        i += 1
    return ""


def separar_argumentos(assinatura: str) -> list[str]:
    """Separa por vírgula no nível zero de parênteses/colchetes/chaves."""
    partes, atual, nivel = [], "", 0
    for c in assinatura:
        if c in "([{<":
            nivel += 1
        elif c in ")]}>":
            nivel -= 1
        if c == "," and nivel == 0:
            partes.append(atual.strip())
            atual = ""
        else:
            atual += c
    if atual.strip():
        partes.append(atual.strip())
    return partes


class Parametro:
    def __init__(self, rotulo: str | None, tem_padrao: bool):
        self.rotulo = rotulo
        self.tem_padrao = tem_padrao


def analisar_parametros(assinatura: str) -> list[Parametro]:
    saida = []
    for parte in separar_argumentos(assinatura):
        if not parte:
            continue
        tem_padrao = "=" in parte.split(":", 1)[-1]
        cabeca = parte.split(":", 1)[0].strip()
        nomes = cabeca.split()
        if not nomes:
            continue
        rotulo = nomes[0]
        if rotulo == "_":
            saida.append(Parametro(None, tem_padrao))
        else:
            saida.append(Parametro(rotulo, tem_padrao))
    return saida


class Assinatura:
    def __init__(self, dono: str, nome: str, parametros: list[Parametro], origem: str):
        self.dono, self.nome, self.parametros, self.origem = dono, nome, parametros, origem

    def rotulos(self) -> str:
        return "(" + ", ".join((p.rotulo or "_") + ":" for p in self.parametros) + ")"


def coletar(arquivos: list[str]):
    """Devolve (inicializadores por tipo, métodos por (tipo, nome))."""
    inits: dict[str, list[Assinatura]] = {}
    metodos: dict[str, list[Assinatura]] = {}
    tipos: dict[str, str] = {}     # nome -> 'struct' | 'class' | 'enum'

    for caminho in arquivos:
        bruto = open(caminho, encoding="utf-8").read()
        texto = sem_comentarios(bruto)

        for m in re.finditer(
            r'^\s*(?:public |internal |private |fileprivate )?(?:final\s+)?'
            r'(struct|class|enum|extension)\s+(\w+)', texto, re.M
        ):
            especie, nome = m.group(1), m.group(2)
            if especie != "extension":
                tipos[nome] = especie
            corpo = corpo_do_tipo(texto, m.end())

            # inits explícitos
            for mi in re.finditer(r'\binit\s*\(', corpo):
                fim = fecha_parenteses(corpo, mi.end() - 1)
                if fim < 0:
                    continue
                inits.setdefault(nome, []).append(
                    Assinatura(nome, "init",
                               analisar_parametros(corpo[mi.end():fim]), caminho))

            # métodos (inclusive estáticos)
            for mf in re.finditer(r'\b(?:static\s+)?func\s+(\w+)\s*(?:<[^>]*>)?\s*\(', corpo):
                fim = fecha_parenteses(corpo, mf.end() - 1)
                if fim < 0:
                    continue
                # Agrupado por nome, e não por (tipo, nome): no ponto da
                # chamada `.celula(...)` não dá para saber o tipo do receptor
                # sem inferência, então basta que ALGUMA declaração case.
                metodos.setdefault(mf.group(1), []).append(
                    Assinatura(nome, mf.group(1),
                               analisar_parametros(corpo[mf.end():fim]), caminho))

            # memberwise sintetizado (só struct, e só se não houver init próprio)
            if especie == "struct":
                propriedades = []
                corpo_proprio = sem_tipos_aninhados(corpo)
                for mp in re.finditer(
                    r'^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:private\(set\)\s+)?(?:var|let)\s+'
                    r'(\w+)\s*:\s*([^\n=]+?)(\s*=\s*[^\n]+)?$', corpo_proprio, re.M
                ):
                    # Propriedade computada não entra no memberwise. Ela se
                    # revela pela chave de abertura tendo caído dentro do tipo
                    # capturado — `var body: some View {`.
                    if "{" in mp.group(2):
                        continue
                    propriedades.append(Parametro(mp.group(1), bool(mp.group(3))))
                if propriedades:
                    inits.setdefault(nome, []).append(
                        Assinatura(nome, "memberwise", propriedades, caminho))

    return inits, metodos, tipos


def sem_tipos_aninhados(corpo: str) -> str:
    """
    Remove declarações de tipo aninhadas.

    Sem isso, as propriedades de um `struct Item` declarado dentro de outro
    struct entram no init memberwise do tipo de fora — que foi exatamente o
    que aconteceu com PainelDeSorteio.
    """
    saida, i = "", 0
    while True:
        m = re.search(r'\b(?:final\s+)?(?:struct|class|enum)\s+\w+[^\n{]*\{',
                      corpo[i:])
        if not m:
            return saida + corpo[i:]
        inicio = i + m.start()
        saida += corpo[i:inicio]
        nivel, j = 0, i + m.end() - 1
        while j < len(corpo):
            if corpo[j] == '{':
                nivel += 1
            elif corpo[j] == '}':
                nivel -= 1
                if nivel == 0:
                    break
            j += 1
        i = j + 1


def fecha_parenteses(texto: str, abre: int) -> int:
    nivel = 0
    for i in range(abre, len(texto)):
        if texto[i] == '(':
            nivel += 1
        elif texto[i] == ')':
            nivel -= 1
            if nivel == 0:
                return i
    return -1


def rotulos_da_chamada(argumentos: str) -> list[str | None]:
    saida = []
    for parte in separar_argumentos(argumentos):
        if not parte:
            continue
        m = re.match(r'^(\w+)\s*:(?!:)', parte)
        saida.append(m.group(1) if m else None)
    return saida


def compativel(assinatura: Assinatura, rotulos: list[str | None],
               closure_final: bool) -> bool:
    """Casa os rótulos da chamada com os parâmetros, pulando os que têm padrão."""
    esperados = list(assinatura.parametros)
    if closure_final:
        if not esperados:
            return False
        esperados = esperados[:-1]        # o último foi pela closure final
    i = 0
    for rotulo in rotulos:
        casou = False
        while i < len(esperados):
            p = esperados[i]
            i += 1
            if p.rotulo == rotulo:
                casou = True
                break
            if not p.tem_padrao:
                return False              # parâmetro obrigatório foi pulado
        if not casou:
            return False
    while i < len(esperados):
        if not esperados[i].tem_padrao:
            return False
        i += 1
    return True


def main() -> None:
    arquivos = sorted(glob.glob(os.path.join(RAIZ, "Batutelli", "**", "*.swift"),
                                recursive=True))
    inits, metodos, tipos = coletar(arquivos)
    print(f"{len(arquivos)} arquivos · {len(tipos)} tipos próprios · "
          f"{sum(len(v) for v in inits.values())} inicializadores · "
          f"{len(metodos)} métodos\n")

    problemas = []
    chamadas_conferidas = 0

    for caminho in arquivos:
        bruto = open(caminho, encoding="utf-8").read()
        texto = sem_comentarios(bruto)
        relativo = os.path.relpath(caminho, RAIZ)

        # --- construtores dos tipos próprios ---
        for m in re.finditer(r'(?<![\w.])([A-Z]\w+)\s*\(', texto):
            nome = m.group(1)
            if nome not in inits:
                continue
            fim = fecha_parenteses(texto, m.end() - 1)
            if fim < 0:
                continue
            rotulos = rotulos_da_chamada(texto[m.end():fim])
            closure_final = bool(re.match(r'\s*\{', texto[fim + 1:fim + 6]))
            chamadas_conferidas += 1
            hipoteses = {False, closure_final}
            if not any(compativel(a, rotulos, h) for a in inits[nome] for h in hipoteses):
                linha = texto[:m.start()].count("\n") + 1
                esperado = " | ".join(a.rotulos() for a in inits[nome])
                recebido = "(" + ", ".join((r or "_") + ":" for r in rotulos) \
                           + (" {closure}" if closure_final else "") + ")"
                problemas.append(f"{relativo}:{linha}  {nome}{recebido}\n"
                                 f"      esperado: {esperado}")

        # --- métodos dos tipos próprios ---
        for nome, assinaturas in metodos.items():
            for m in re.finditer(r'\.' + re.escape(nome) + r'\s*\(', texto):
                fim = fecha_parenteses(texto, m.end() - 1)
                if fim < 0:
                    continue
                rotulos = rotulos_da_chamada(texto[m.end():fim])
                closure_final = bool(re.match(r'\s*\{', texto[fim + 1:fim + 6]))
                # nomes que também existem em tipos do sistema ficam de fora
                if nome in {"map", "filter", "contains", "append", "update",
                            "initialize", "deinitialize", "allocate", "advanced",
                            "min", "max", "count", "frame", "fill", "stroke"}:
                    continue
                chamadas_conferidas += 1
                hipoteses = {False, closure_final}
                if not any(compativel(a, rotulos, h)
                           for a in assinaturas for h in hipoteses):
                    linha = texto[:m.start()].count("\n") + 1
                    esperado = " | ".join(a.rotulos() for a in assinaturas)
                    recebido = "(" + ", ".join((r or "_") + ":" for r in rotulos) \
                               + (" {closure}" if closure_final else "") + ")"
                    donos = ", ".join(sorted({a.dono for a in assinaturas}))
                    problemas.append(f"{relativo}:{linha}  .{nome}{recebido}\n"
                                     f"      esperado: {esperado}  [{donos}]")

    print(f"{chamadas_conferidas} chamadas conferidas contra declarações\n")
    if problemas:
        print("=== divergências ===")
        for p in sorted(set(problemas)):
            print("  " + p)
        print(f"\n{len(set(problemas))} divergências")
        raise SystemExit(1)
    print("Nenhuma divergência de rótulo, ordem ou quantidade de argumento.")
    print("\nLembrete: isto não é compilação. Tipos, SwiftUI e AVFoundation")
    print("continuam sem verificação — só o Xcode responde por eles.")


if __name__ == "__main__":
    main()
