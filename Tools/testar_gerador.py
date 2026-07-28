#!/usr/bin/env python3
"""
Porta o GeradorDePadroes.swift para Python e mede o que ele produz.

Sortear é fácil; sortear e sair groove é que não é. Estes testes existem
porque "parece certo no código" não responde se o bumbo cai no lugar, se
DENSIDADE controla mesmo a quantidade de batidas, ou se EVOLUIR preserva o
esqueleto — só a estatística de muitos sorteios responde.

Uso:
    python3 Tools/testar_gerador.py
"""

from __future__ import annotations

import math

FAIXAS = 10
PASSOS = 16
CODIGOS = ["BD1", "BD2", "SD", "CP", "CH", "OH", "TT", "RS", "PC", "LP"]

# Mesmos papéis de PapeisDasFaixas.todos
PAPEIS = [
    ([1.00,.02,.10,.04, .30,.03,.14,.05, .80,.03,.12,.05, .26,.06,.18,.08], 4.0, 0.15, 0.35, 0.7),
    ([0.05,.06,.18,.08, .10,.07,.22,.10, .08,.07,.20,.09, .12,.10,.26,.14], 2.2, 0.40, 0.50, 0.9),
    ([0.02,.02,.05,.03,1.00,.03,.08,.06, .04,.03,.07,.05, .95,.04,.12,.10], 2.4, 0.50, 0.45, 0.8),
    ([0.02,.01,.03,.02, .70,.02,.05,.03, .03,.02,.04,.03, .68,.03,.06,.05], 1.4, 0.30, 0.55, 0.8),
    ([0.90,.30,.70,.32, .85,.30,.70,.34, .88,.30,.70,.32, .85,.32,.72,.40], 8.0, 1.00, 0.70, 0.82),
    ([0.05,.04,.35,.05, .06,.04,.40,.06, .05,.04,.35,.05, .06,.05,.45,.10], 2.0, 0.25, 0.65, 0.7),
    ([0.03,.02,.04,.03, .03,.03,.06,.04, .04,.03,.08,.05, .05,.06,.22,.18], 1.1, 0.60, 0.60, 0.78),
    ([0.06,.10,.14,.10, .06,.12,.16,.10, .06,.10,.15,.10, .07,.12,.18,.12], 2.2, 0.90, 0.80, 0.95),
    ([0.10,.12,.18,.10, .10,.14,.20,.12, .10,.12,.18,.10, .12,.14,.22,.14], 3.0, 0.80, 0.85, 0.95),
    ([0.35,.01,.02,.01, .02,.01,.03,.01, .06,.01,.02,.01, .03,.01,.05,.03], 1.0, 0.05, 0.40, 0.8),
]

MASCARA = (1 << 64) - 1


class Rnd:
    """SplitMix64, igual ao GeradorAleatorio do Swift."""

    def __init__(self, semente: int):
        self.estado = semente & MASCARA

    def proximo(self) -> int:
        self.estado = (self.estado + 0x9E3779B97F4A7C15) & MASCARA
        z = self.estado
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASCARA
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASCARA
        return z ^ (z >> 31)

    def real(self, a=0.0, b=1.0) -> float:
        u = (self.proximo() >> 11) * (1.0 / 9007199254740992.0)
        return a + u * (b - a)

    def inteiro(self, n: int) -> int:
        return 0 if n <= 0 else self.proximo() % n

    def sorteia(self, p: float) -> bool:
        return self.real() < p

    def um_de(self, itens):
        return itens[self.inteiro(len(itens))] if itens else None


DESLOC_BASE = {
    "RETO":    lambda p: 0.0,
    "SUAVE":   lambda p: 0.055 if p % 2 == 1 else 0.0,
    "FIRME":   lambda p: 0.0,
    "MINIMAL": lambda p: -0.045 if p % 4 == 2 else 0.0,
}
FATOR_DRIFT = {"RETO": 1.0, "SUAVE": 1.0, "FIRME": 0.22, "MINIMAL": 0.65}
CONTRASTE_EXTRA = {"RETO": 0.0, "SUAVE": 0.0, "FIRME": 0.18, "MINIMAL": 0.0}


def caracter_padrao(**kw):
    c = dict(densidade=0.50, caos=0.18, randvel=0.30, subbatidas=0.15, acento=0.55,
             swing=0.0, drift=0.35, evolucao=0.30, modelo="RETO")
    c.update(kw)
    return c


def eh_esqueleto(faixa: int, passo: int) -> bool:
    pesos, _, _, _, limiar = PAPEIS[faixa]
    return pesos[passo] >= limiar * max(pesos)


def quantidade_alvo(faixa: int, densidade: float) -> int:
    base = PAPEIS[faixa][1]
    return max(0, min(PASSOS, round(base * (0.35 + 1.3 * densidade))))


def escolher_passos(faixa, quantidade, caos, rnd, apenas=None):
    candidatos = list(range(PASSOS)) if apenas is None else list(apenas)
    if quantidade <= 0 or not candidatos:
        return []
    pesos_papel = PAPEIS[faixa][0]
    NITIDEZ = 2.6          # igual ao `nitidez` do Swift
    expoente = NITIDEZ * (1.0 - min(max(caos, 0.0), 1.0))
    chaves = []
    for passo in candidatos:
        peso = max(pesos_papel[passo], 0.01) ** expoente
        u = max(rnd.real(), 1e-12)
        chaves.append((u ** (1.0 / peso), passo))
    chaves.sort(reverse=True)
    return [p for _, p in chaves[:min(quantidade, len(candidatos))]]


def velocidade_de(passo, c, rnd):
    base = [1.00, 0.62, 0.78, 0.60][passo % 4]
    contraste = min(0.35 + 0.65 * c["acento"] + CONTRASTE_EXTRA[c["modelo"]], 1.0)
    v = 1.0 - (1.0 - base) * contraste
    v -= rnd.real() * c["randvel"] * 0.40
    return min(max(v, 0.22), 1.0)


def sortear_sub(faixa, c, passo, rnd):
    fraco = 0.35 if passo % 4 == 0 else 1.0
    if not rnd.sorteia(c["subbatidas"] * PAPEIS[faixa][2] * 0.45 * fraco):
        return 1
    s = rnd.real()
    return 2 if s < 0.60 else (3 if s < 0.88 else 4)


def desloc_de(faixa, passo, c, rnd):
    base = DESLOC_BASE[c["modelo"]](passo)
    tremor = rnd.real(-1, 1) * c["drift"] * 0.09 * PAPEIS[faixa][3] * FATOR_DRIFT[c["modelo"]]
    return min(max(base + tremor, -0.15), 0.15)


def aplicar(padrao, faixa, passo, c, rnd):
    padrao["vel"][faixa][passo] = velocidade_de(passo, c, rnd)
    padrao["sub"][faixa][passo] = sortear_sub(faixa, c, passo, rnd)
    padrao["des"][faixa][passo] = desloc_de(faixa, passo, c, rnd)


def vazio():
    return {"vel": [[0.0] * PASSOS for _ in range(FAIXAS)],
            "sub": [[1] * PASSOS for _ in range(FAIXAS)],
            "des": [[0.0] * PASSOS for _ in range(FAIXAS)]}


def evitar_choques(p):
    for passo in range(PASSOS):
        if p["vel"][4][passo] > 0 and p["vel"][5][passo] > 0:
            # sai quem NÃO é esqueleto; no empate, o aberto fica
            perde = 5 if (eh_esqueleto(4, passo) and not eh_esqueleto(5, passo)) else 4
            p["vel"][perde][passo] = 0.0
            p["sub"][perde][passo] = 1
            p["des"][perde][passo] = 0.0


def garantir_ancora(p, c, rnd):
    if c["densidade"] <= 0.18:
        return
    if any(p["vel"][f][0] > 0 for f in range(min(3, FAIXAS))):
        return
    p["vel"][0][0] = 1.0
    p["sub"][0][0] = 1
    p["des"][0][0] = desloc_de(0, 0, c, rnd)


def gerar(c, semente):
    rnd = Rnd(semente)
    p = vazio()
    for faixa in range(FAIXAS):
        alvo = quantidade_alvo(faixa, c["densidade"])
        if alvo <= 0:
            continue
        for passo in escolher_passos(faixa, alvo, c["caos"], rnd):
            aplicar(p, faixa, passo, c, rnd)
    evitar_choques(p)
    garantir_ancora(p, c, rnd)
    return p


def batidas(p, faixa):
    return [s for s in range(PASSOS) if p["vel"][faixa][s] > 0]


def escolher_faixa(p, rnd):
    pesos = [len(batidas(p, f)) or 0.35 for f in range(FAIXAS)]
    total = sum(pesos)
    alvo = rnd.real() * total
    for f, w in enumerate(pesos):
        alvo -= w
        if alvo <= 0:
            return f
    return FAIXAS - 1


def evoluir(p, c, semente):
    rnd = Rnd(semente)
    novo = {k: [linha[:] for linha in v] for k, v in p.items()}
    for _ in range(max(1, round(c["evolucao"] * 9))):
        faixa = escolher_faixa(novo, rnd)
        moveis = [s for s in batidas(novo, faixa) if not eh_esqueleto(faixa, s)]
        livres = [s for s in range(PASSOS) if novo["vel"][faixa][s] == 0]

        alvo_faixa = quantidade_alvo(faixa, c["densidade"])
        atuais = len(batidas(novo, faixa))
        chance_acrescentar = 0.74 if atuais < alvo_faixa else (
            0.26 if atuais > alvo_faixa else 0.5)

        acao = rnd.real()
        if acao < 0.40:
            if not moveis:
                continue
            origem = rnd.um_de(moveis)
            destino = None
            for _ in range(4):
                salto = 1 if rnd.sorteia(0.7) else 2
                direcao = salto if rnd.sorteia(0.5) else -salto
                alvo_d = (origem + direcao) % PASSOS
                if novo["vel"][faixa][alvo_d] == 0 and not eh_esqueleto(faixa, alvo_d):
                    destino = alvo_d
                    break
            if destino is None:
                continue
            v, s = novo["vel"][faixa][origem], novo["sub"][faixa][origem]
            novo["vel"][faixa][origem] = 0.0
            novo["sub"][faixa][origem] = 1
            novo["des"][faixa][origem] = 0.0
            novo["vel"][faixa][destino] = v
            novo["sub"][faixa][destino] = s
            novo["des"][faixa][destino] = desloc_de(faixa, destino, c, rnd)
        elif acao < 0.78:
            if rnd.sorteia(chance_acrescentar):
                destino = escolher_passos(faixa, 1, c["caos"], rnd, apenas=livres)
                if destino:
                    aplicar(novo, faixa, destino[0], c, rnd)
            elif moveis:
                alvo = rnd.um_de(moveis)
                novo["vel"][faixa][alvo] = 0.0
                novo["sub"][faixa][alvo] = 1
                novo["des"][faixa][alvo] = 0.0
        else:
            pool = moveis or batidas(novo, faixa)
            if not pool:
                continue
            alvo = rnd.um_de(pool)
            if rnd.sorteia(0.5):
                novo["vel"][faixa][alvo] = min(max(
                    novo["vel"][faixa][alvo] + rnd.real(-0.22, 0.22), 0.25), 1.0)
            else:
                novo["sub"][faixa][alvo] = sortear_sub(faixa, c, alvo, rnd)
    evitar_choques(novo)
    garantir_ancora(novo, c, rnd)
    if novo == p:                      # rede de segurança, igual ao Swift
        faixa = escolher_faixa(novo, rnd)
        pool = batidas(novo, faixa)
        if pool:
            passo = rnd.um_de(pool)
            atual = novo["vel"][faixa][passo]
            delta = -0.14 if atual > 0.6 else 0.14
            novo["vel"][faixa][passo] = min(max(atual + delta, 0.25), 1.0)
    return novo


# ---------------------------------------------------------------------------

def ok(condicao: bool, mensagem: str) -> bool:
    print(("  ok    " if condicao else "  FALHA ") + mensagem)
    return condicao


def main() -> None:
    tudo = True
    N = 400
    print("Gerador de padrões — lógica portada de GeradorDePadroes.swift\n")

    # ------------------------------------------------------------------
    print("1. DENSIDADE controla mesmo a quantidade de batidas")
    medias = []
    for d in (0.0, 0.25, 0.5, 0.75, 1.0):
        c = caracter_padrao(densidade=d)
        total = [sum(len(batidas(gerar(c, s), f)) for f in range(FAIXAS)) for s in range(N)]
        m = sum(total) / len(total)
        medias.append(m)
        print(f"          densidade {d:.2f} → {m:5.1f} batidas por compasso "
              f"(min {min(total)}, max {max(total)})")
    tudo &= ok(all(medias[i] < medias[i + 1] for i in range(len(medias) - 1)),
               "a curva é estritamente crescente")
    tudo &= ok(medias[-1] / medias[0] > 2.5,
               f"a faixa útil é ampla ({medias[0]:.0f} a {medias[-1]:.0f} batidas)")

    # ------------------------------------------------------------------
    print("\n2. Cada instrumento cai onde deveria (caos baixo)")
    c = caracter_padrao(caos=0.05)
    conta = [[0] * PASSOS for _ in range(FAIXAS)]
    for s in range(N):
        p = gerar(c, s + 5000)
        for f in range(FAIXAS):
            for passo in batidas(p, f):
                conta[f][passo] += 1
    def taxa(f, passos):
        return sum(conta[f][s] for s in passos) / N
    tudo &= ok(taxa(0, [0]) > 0.90, f"BD1 no passo 1 em {taxa(0,[0])*100:.0f}% dos sorteios")
    tudo &= ok(taxa(2, [4, 12]) > 1.60,
               f"SD nos passos 5 e 13: {taxa(2,[4,12]):.2f} batidas por compasso (de 2)")
    pares = taxa(4, [0, 2, 4, 6, 8, 10, 12, 14])
    impares = taxa(4, [1, 3, 5, 7, 9, 11, 13, 15])
    tudo &= ok(pares > impares * 1.5,
               f"CH prefere as colcheias ({pares:.1f}) às semicolcheias ({impares:.1f})")
    fim = taxa(6, [10, 14, 15]) / max(taxa(6, list(range(PASSOS))), 1e-9)
    tudo &= ok(fim > 0.40, f"TT concentra {fim*100:.0f}% das batidas no fim do compasso")

    # ------------------------------------------------------------------
    print("\n3. CAOS achata a distribuição, sem mudar a quantidade")
    for caos in (0.0, 0.5, 1.0):
        c = caracter_padrao(caos=caos)
        conta_bd = [0] * PASSOS
        totais = []
        for s in range(N):
            p = gerar(c, s + 9000)
            for passo in batidas(p, 0):
                conta_bd[passo] += 1
            totais.append(sum(len(batidas(p, f)) for f in range(FAIXAS)))
        dist = [x / sum(conta_bd) for x in conta_bd]
        entropia = -sum(x * math.log(x) for x in dist if x > 0) / math.log(PASSOS)
        print(f"          caos {caos:.1f} → entropia do BD1 {entropia:.3f}, "
              f"{sum(totais)/len(totais):.1f} batidas")
        if caos == 0.0: e0 = entropia
        if caos == 1.0: e1 = entropia
    tudo &= ok(e1 > e0 + 0.25, f"caos leva a entropia de {e0:.2f} a {e1:.2f}")

    # ------------------------------------------------------------------
    print("\n4. EVOLUIR mantém o esqueleto e move o resto")
    c = caracter_padrao(evolucao=0.5)
    esqueleto_intacto, mudou, iguais = 0, [], 0
    for s in range(N):
        p = gerar(c, s + 20000)
        q = evoluir(p, c, s + 77000)
        antes = {(f, s2) for f in range(FAIXAS) for s2 in batidas(p, f)
                 if eh_esqueleto(f, s2)}
        depois = {(f, s2) for f in range(FAIXAS) for s2 in batidas(q, f)
                  if eh_esqueleto(f, s2)}
        if antes <= depois:
            esqueleto_intacto += 1
        a = {(f, s2) for f in range(FAIXAS) for s2 in batidas(p, f)}
        b = {(f, s2) for f in range(FAIXAS) for s2 in batidas(q, f)}
        mudou.append(len(a ^ b))
        if p == q:
            iguais += 1
    tudo &= ok(esqueleto_intacto == N,
               f"esqueleto preservado em {esqueleto_intacto}/{N} evoluções")
    tudo &= ok(iguais == 0,
               f"{iguais} evoluções de {N} não mudaram nada (padrão inteiro)")
    print(f"          mudança média: {sum(mudou)/len(mudou):.1f} células por evolução")

    # ------------------------------------------------------------------
    print("\n5. EVOLUCAO dosa o tamanho da mudança")
    curva = []
    for e in (0.0, 0.3, 0.6, 1.0):
        c = caracter_padrao(evolucao=e)
        d = []
        for s in range(N):
            p = gerar(c, s + 31000)
            q = evoluir(p, c, s + 41000)
            a = {(f, s2) for f in range(FAIXAS) for s2 in batidas(p, f)}
            b = {(f, s2) for f in range(FAIXAS) for s2 in batidas(q, f)}
            d.append(len(a ^ b))
        m = sum(d) / len(d)
        curva.append(m)
        print(f"          evolução {e:.1f} → {m:4.1f} células mudadas")
    tudo &= ok(all(curva[i] < curva[i + 1] for i in range(len(curva) - 1)),
               "mais evolução muda mais coisa, sempre")

    # ------------------------------------------------------------------
    print("\n6. Evoluir muitas vezes seguidas não desmancha o groove")
    c = caracter_padrao(evolucao=0.5)
    p = gerar(c, 4242)
    inicial = sum(len(batidas(p, f)) for f in range(FAIXAS))
    ancora = 0
    for volta in range(200):
        p = evoluir(p, c, 60000 + volta)
        if p["vel"][0][0] > 0:
            ancora += 1
    final = sum(len(batidas(p, f)) for f in range(FAIXAS))
    tudo &= ok(0.45 * inicial < final < 2.2 * inicial,
               f"depois de 200 evoluções: {inicial} → {final} batidas (não explode nem esvazia)")
    tudo &= ok(ancora == 200, f"o bumbo do passo 1 sobreviveu às 200 voltas")

    # ------------------------------------------------------------------
    print("\n7. Chimbal aberto e fechado nunca no mesmo passo")
    choques = 0
    for s in range(N):
        p = gerar(caracter_padrao(densidade=0.9, caos=0.6), s + 51000)
        choques += sum(1 for x in range(PASSOS)
                       if p["vel"][4][x] > 0 and p["vel"][5][x] > 0)
    tudo &= ok(choques == 0, f"{choques} choques em {N} sorteios densos")

    # ------------------------------------------------------------------
    print("\n8. ALEATORIO não produz padrões vazios nem entupidos")
    vazios, cheios, totais = 0, 0, []
    for s in range(N):
        rnd = Rnd(s + 61000)
        c = caracter_padrao(
            densidade=rnd.real(0.25, 0.85), caos=rnd.real(0.04, 0.55),
            randvel=rnd.real(0.10, 0.65), subbatidas=rnd.real(0.0, 0.50),
            acento=rnd.real(0.30, 0.90),
            swing=0.0 if rnd.sorteia(0.5) else rnd.real(0.10, 0.38),
            drift=rnd.real(0.10, 0.65),
            modelo=rnd.um_de(["RETO", "SUAVE", "FIRME", "MINIMAL"]))
        p = gerar(c, (s + 61000) * 0x2545F4914F6CDD1D % (1 << 64) + 1)
        n = sum(len(batidas(p, f)) for f in range(FAIXAS))
        totais.append(n)
        vazios += n < 8
        cheios += n > 110
    print(f"          {min(totais)} a {max(totais)} batidas, média {sum(totais)/len(totais):.1f}")
    tudo &= ok(vazios == 0, f"{vazios} padrões vazios em {N}")
    tudo &= ok(cheios == 0, f"{cheios} padrões entupidos em {N}")

    print("\n" + ("TODOS OS TESTES PASSARAM" if tudo else "HÁ FALHAS ACIMA"))
    raise SystemExit(0 if tudo else 1)


if __name__ == "__main__":
    main()
