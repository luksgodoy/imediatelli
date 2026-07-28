#!/usr/bin/env python3
"""
Porta a lógica de tempo do MotorDeAudio para Python e a executa de verdade.

O ambiente onde o app é escrito não tem macOS nem Xcode, então este script
existe para que o relógio do sequenciador seja testado por execução, e não só
por leitura. Ele reproduz exatamente o laço de `renderizar` e `avancarPasso`:
corte do bloco na fronteira do passo, swing e acúmulo da sobra fracionária.

Uso:
    python3 Tools/testar_sequenciador.py
"""

from __future__ import annotations

import math


class Sequenciador:
    """Mesma lógica de MotorDeAudio.renderizar/avancarPasso/duracaoDoPasso."""

    PASSOS = 16

    def __init__(self, taxa=48000.0, bpm=120.0, swing=0.0, acumular=True):
        self.taxa = taxa
        self.bpm = bpm
        self.swing = swing
        self.acumular = acumular       # False reproduz o bug de sobrescrever
        self.passo_corrente = -1
        self.amostras_restantes = 0.0
        self.disparos = []             # (quadro absoluto, passo)
        self.quadro = 0

    def duracao_do_passo(self, passo: int) -> float:
        bpm = min(max(self.bpm, 40), 240)
        base = 60.0 / bpm / 4.0 * self.taxa
        s = min(max(self.swing, 0.0), 0.6)
        return base * (1 + s) if passo % 2 == 0 else base * (1 - s)

    def avancar_passo(self) -> None:
        self.passo_corrente = (self.passo_corrente + 1) % self.PASSOS
        self.disparos.append((self.quadro, self.passo_corrente))
        d = self.duracao_do_passo(self.passo_corrente)
        if self.acumular:
            self.amostras_restantes += d
        else:
            self.amostras_restantes = d

    def renderizar(self, quadros: int) -> int:
        """Devolve quantas iterações o laço interno deu (detecta laço infinito)."""
        posicao = 0
        voltas = 0
        while posicao < quadros:
            voltas += 1
            if voltas > quadros + 8:
                raise RuntimeError("laço do render não converge")
            pedaco = quadros - posicao
            if self.amostras_restantes <= 0:
                self.avancar_passo()
            pedaco = min(pedaco, max(1, math.ceil(self.amostras_restantes)))
            self.amostras_restantes -= pedaco
            self.quadro += pedaco
            posicao += pedaco
        return voltas


def rodar(seq: Sequenciador, segundos: float, bloco: int) -> None:
    total = int(segundos * seq.taxa)
    feito = 0
    while feito < total:
        n = min(bloco, total - feito)
        seq.renderizar(n)
        feito += n


def falhar(condicao: bool, mensagem: str) -> bool:
    print(("  ok   " if condicao else "  FALHA") + "  " + mensagem)
    return condicao


def main() -> None:
    tudo_ok = True
    print("Relógio do sequenciador — lógica portada de MotorDeAudio.swift\n")

    # ------------------------------------------------------------------
    print("1. Um compasso a 120 BPM dura 2,000 s (16 semicolcheias)")
    for taxa in (44100.0, 48000.0):
        for bloco in (64, 256, 512, 1024):
            seq = Sequenciador(taxa=taxa, bpm=120.0)
            rodar(seq, 8.0, bloco)
            # tempo entre o disparo do passo 0 e o do compasso seguinte
            zeros = [q for q, p in seq.disparos if p == 0]
            duracoes = [(zeros[i + 1] - zeros[i]) / taxa for i in range(len(zeros) - 1)]
            pior = max(abs(d - 2.0) for d in duracoes)
            tudo_ok &= falhar(pior < 1e-4,
                              f"taxa {taxa:.0f} Hz, bloco {bloco:4d}: "
                              f"erro máximo {pior * 1000:.4f} ms")

    # ------------------------------------------------------------------
    print("\n2. O swing não altera a duração do compasso")
    for swing in (0.0, 0.16, 0.3, 0.6):
        seq = Sequenciador(taxa=48000.0, bpm=120.0, swing=swing)
        rodar(seq, 8.0, 256)
        zeros = [q for q, p in seq.disparos if p == 0]
        duracoes = [(zeros[i + 1] - zeros[i]) / 48000.0 for i in range(len(zeros) - 1)]
        pior = max(abs(d - 2.0) for d in duracoes)
        tudo_ok &= falhar(pior < 1e-4, f"swing {swing:.2f}: erro {pior * 1000:.4f} ms")

    # ------------------------------------------------------------------
    print("\n3. O swing atrasa mesmo os passos ímpares (é o efeito esperado)")
    seq = Sequenciador(taxa=48000.0, bpm=120.0, swing=0.3)
    rodar(seq, 4.0, 256)
    q = {p: [] for p in range(16)}
    for quadro, passo in seq.disparos:
        q[passo].append(quadro)
    base = 60.0 / 120.0 / 4.0 * 48000.0
    atraso = (q[1][0] - q[0][0]) / base
    tudo_ok &= falhar(abs(atraso - 1.3) < 0.01,
                      f"passo 1 cai a {atraso:.3f} do passo (esperado 1,300)")
    par_impar = (q[2][0] - q[1][0]) / base
    tudo_ok &= falhar(abs(par_impar - 0.7) < 0.01,
                      f"passo 2 cai a {par_impar:.3f} depois do 1 (esperado 0,700)")

    # ------------------------------------------------------------------
    print("\n4. Sem desvio acumulado numa música de 5 minutos")
    for bpm in (88.0, 120.0, 174.0):
        seq = Sequenciador(taxa=48000.0, bpm=bpm)
        rodar(seq, 300.0, 256)
        n = len(seq.disparos)
        esperado = (n - 1) * (60.0 / bpm / 4.0) * 48000.0
        real = seq.disparos[-1][0] - seq.disparos[0][0]
        desvio_ms = abs(real - esperado) / 48000.0 * 1000
        tudo_ok &= falhar(desvio_ms < 1.0,
                          f"{bpm:5.0f} BPM, {n} passos: desvio {desvio_ms:.3f} ms")

    # ------------------------------------------------------------------
    print("\n5. Acumular a sobra é mensuravelmente melhor que sobrescrever")
    # Comparação direta entre as duas versões, nas mesmas condições.
    def desvio_em_ms(acumular: bool) -> float:
        seq = Sequenciador(taxa=48000.0, bpm=174.0, acumular=acumular)
        rodar(seq, 300.0, 256)
        n = len(seq.disparos)
        esperado = (n - 1) * (60.0 / 174.0 / 4.0) * 48000.0
        real = seq.disparos[-1][0] - seq.disparos[0][0]
        return abs(real - esperado) / 48000.0 * 1000

    com_soma = desvio_em_ms(True)
    com_atribuicao = desvio_em_ms(False)
    print(f"         5 min a 174 BPM: somando {com_soma:.3f} ms, "
          f"atribuindo {com_atribuicao:.3f} ms")
    tudo_ok &= falhar(com_atribuicao > 1.0,
                      "atribuir acumula desvio audível ao longo da música")
    tudo_ok &= falhar(com_soma < com_atribuicao / 50,
                      f"somar reduz o desvio em {com_atribuicao / max(com_soma, 1e-9):.0f}x")

    # ------------------------------------------------------------------
    print("\n6. O laço do render sempre termina, em qualquer extremo")
    for bpm in (40.0, 240.0):
        for bloco in (1, 7, 4096):
            seq = Sequenciador(taxa=48000.0, bpm=bpm, swing=0.6)
            try:
                rodar(seq, 2.0, bloco)
                ok = True
            except RuntimeError:
                ok = False
            tudo_ok &= falhar(ok, f"{bpm:.0f} BPM, bloco {bloco}: termina")

    # ------------------------------------------------------------------
    print("\n7. Nenhum passo é pulado nem repetido")
    seq = Sequenciador(taxa=48000.0, bpm=200.0, swing=0.45)
    rodar(seq, 30.0, 128)
    sequencia = [p for _, p in seq.disparos]
    contiguo = all((sequencia[i] + 1) % 16 == sequencia[i + 1]
                   for i in range(len(sequencia) - 1))
    tudo_ok &= falhar(contiguo, f"{len(sequencia)} disparos em ordem estrita 0..15")

    print("\n" + ("TODOS OS TESTES PASSARAM" if tudo_ok else "HÁ FALHAS ACIMA"))
    raise SystemExit(0 if tudo_ok else 1)


if __name__ == "__main__":
    main()
