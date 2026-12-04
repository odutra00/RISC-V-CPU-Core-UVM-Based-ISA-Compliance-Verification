#!/usr/bin/env python3
"""gera_programa.py -- gerador de programas aleatórios (com restrições) para o IP_RISCV v5 (RV32IF do livro).

O programa gerado é montado pelo Makefile (as/ld), executado no Spike (referência) e carregado por $readmemh nas
memórias do cpu.v (topo de simulação); o ambiente UVM compara as escritas nos registradores (commits) e a cobertura
funcional mede o que foi exercitado. O "perfil" (JSON) dá os pesos de cada classe de instrução e as probabilidades
que dirigem os bins (dependências para o forwarding, desvios tomados, valores especiais de ponto flutuante).

Uso: gera_programa.py --semente 7 --n 300 --perfil perfis/padrao.json --mem byte -o assembly/aleatorio.asm

Restrições (para o programa ser válido no processador e comparável com o Spike):
- só as instruções implementadas no IP (sem xor, shifts, sltu, mul/div, CSRs além do csrs de habilitar a FPU);
- s11 (x27) guarda a base da memória de dados (0x80010000), longe do código; os acessos ficam em 16 palavras
  (a memória de dados por byte do IP tem 16 palavras), alinhados ao tamanho; a região é inicializada no início
  (a memória do DUT começa com X, a do Spike com 0);
- desvios e saltos só para a frente (1 a 4 blocos adiante): o programa sempre termina, sem laços;
- registradores F inicializados no início por fmv.w.x, com valores "normais" ou especiais (perfil);
- arredondamento padrão (RNE), o único da FPU do livro;
- valores derivados do PC (auipc, jal, jalr) não são usados como fonte: o Spike roda a partir de 0x80000000, e o
  processador a partir de 0, e o parser só desconta essa diferença no próprio commit do auipc/jal/jalr. Por isso esses
  valores vão só para x1, x3 e x4 (ra, gp, tp, ou x0), que nunca são fontes, a não ser como base do jalr; o jalr usa
  auipc + %pcrel_lo (sem addi). Uma regra estática, porque um desvio pode pular a instrução que reescreveria o
  registrador. Exceção segura: no alvo de cada jal/jalr, um "consumidor" do registrador de ligação exercita o
  forwarding do PC + 4 (seletor 100): andi rd, xPC, imm (imm de 0 a 2047 zera o bit 31, único em que Spike e
  processador diferem) no operando A, ou and rd, x0, xPC (resultado 0) no operando B.
"""
import argparse, json, random, struct

INT_R  = ['add', 'sub', 'and', 'or', 'slt']
INT_I  = ['addi', 'slti', 'ori', 'andi']
BRANCH = ['beq', 'bne', 'blt', 'bge', 'bltu', 'bgeu']
LOADS_B  = ['lb', 'lh', 'lw', 'lbu', 'lhu']
STORES_B = ['sb', 'sh', 'sw']
FP_RRR = ['fadd.s', 'fsub.s', 'fmul.s', 'fmin.s', 'fmax.s']
FP_CMP = ['feq.s', 'flt.s', 'fle.s']
BASE = 's11'          # x27: base da memória de dados
PCREGS = ['x1', 'x3', 'x4']   # destinos de valores derivados do PC (nunca fontes)
XREGS = [f'x{i}' for i in range(1, 32) if i != 27 and f'x{i}' not in PCREGS]
FREGS = [f'f{i}' for i in range(32)]
ALIGN = {'lb': 1, 'lbu': 1, 'sb': 1, 'lh': 2, 'lhu': 2, 'sh': 2, 'lw': 4, 'sw': 4, 'flw': 4, 'fsw': 4}

PERFIL_PADRAO = {
    "pesos": {"int_r": 20, "int_i": 18, "lui_auipc": 6, "load": 10, "store": 8,
              "branch": 10, "jal": 3, "jalr": 3, "fp_rrr": 12, "fp_cmp": 4,
              "fp_mv": 4, "fp_cvt": 4, "fp_sgnj": 2, "fp_mem": 6},
    "p_dependencia": 0.5,      # rs = rd de uma das 2 instruções anteriores (forwarding EX/MEM, MEM/WB, load-use)
    "p_x0": 0.03,              # usar x0 como fonte ou destino
    "p_fp_especial": 0.15,     # valores F especiais (0, -0, inf, grandes, pequenos)
    "p_imm_extremo": 0.2       # imediatos nos extremos (-2048, 2047, 0, -1)
}

FP_NORMAIS = [1.5, -2.25, 3.0, 0.5, -0.75, 10.0, 100.25, -7.0, 1.1, 2.5, -3.75, 4.125, 0.1, 65536.0, -1.0, 2.0]
FP_ESPECIAIS = [0.0, -0.0, float('inf'), float('-inf'), 3.4e38, -3.4e38, 1.2e-38, 2147483648.0, -2147483904.0]

def f2bits(v):
    return struct.unpack('<I', struct.pack('<f', v))[0]

class Gerador:
    def __init__(self, semente, perfil, mem):
        self.r = random.Random(semente)
        self.p = perfil
        self.mem = mem
        self.recentes_x = []   # destinos X das últimas instruções
        self.recentes_f = []
        self.blocos = []       # cada bloco: lista de linhas (unidade para os rótulos dos desvios)
        self.nrot = 0
        self.consumidor = {}   # bloco-alvo de um jal/jalr -> registrador de ligação a consumir

    # ---- escolha de registradores ----
    def xdst(self):
        if self.r.random() < self.p['p_x0']:
            return 'x0'
        return self.r.choice(XREGS)
    def xsrc(self):
        rec = self.recentes_x[-2:]
        if rec and self.r.random() < self.p['p_dependencia']:
            return self.r.choice(rec)
        if self.r.random() < self.p['p_x0']:
            return 'x0'
        return self.r.choice(XREGS)
    def fdst(self):
        return self.r.choice(FREGS)
    def fsrc(self):
        if self.recentes_f and self.r.random() < self.p['p_dependencia']:
            return self.r.choice(self.recentes_f[-2:])
        return self.r.choice(FREGS)
    def marca_x(self, rd):
        if rd != 'x0' and rd not in PCREGS:
            self.recentes_x = (self.recentes_x + [rd])[-2:]
    def pcdst(self):
        return 'x0' if self.r.random() < self.p['p_x0'] else self.r.choice(PCREGS)
    def marca_f(self, rd):
        self.recentes_f = (self.recentes_f + [rd])[-2:]
    def imm12(self):
        if self.r.random() < self.p['p_imm_extremo']:
            return self.r.choice([-2048, 2047, 0, -1, 1])
        return self.r.randint(-2048, 2047)
    def off(self, instr):
        a = ALIGN[instr]
        return self.r.randrange(0, 64, a)

    # ---- classes de instrução (cada uma devolve um bloco de linhas) ----
    def int_r(self):
        op, rd = self.r.choice(INT_R), self.xdst()
        l = [f'{op} {rd}, {self.xsrc()}, {self.xsrc()}']; self.marca_x(rd); return l
    def int_i(self):
        op, rd = self.r.choice(INT_I), self.xdst()
        l = [f'{op} {rd}, {self.xsrc()}, {self.imm12()}']; self.marca_x(rd); return l
    def lui_auipc(self):
        op = self.r.choice(['lui', 'auipc'])
        rd = self.pcdst() if op == 'auipc' else self.xdst()
        # auipc: imediato até 0x7ffff, para PC + imm não passar de 32 bits no Spike (que roda a partir de 0x80000000)
        imm = self.r.randrange(0, 1 << 19) if op == 'auipc' else self.r.randrange(0, 1 << 20)
        l = [f'{op} {rd}, {imm}']; self.marca_x(rd); return l
    def load(self):
        op = self.r.choice(LOADS_B if self.mem == 'byte' else ['lw'])
        rd = self.xdst()
        l = [f'{op} {rd}, {self.off(op)}({BASE})']; self.marca_x(rd); return l
    def store(self):
        op = self.r.choice(STORES_B if self.mem == 'byte' else ['sw'])
        return [f'{op} {self.xsrc()}, {self.off(op)}({BASE})']
    def fp_mem(self):
        if self.r.random() < 0.5:
            rd = self.fdst(); l = [f'flw {rd}, {self.off("flw")}({BASE})']; self.marca_f(rd); return l
        return [f'fsw {self.fsrc()}, {self.off("fsw")}({BASE})']
    def branch(self):
        return [('BR', f'{self.r.choice(BRANCH)} {self.xsrc()}, {self.xsrc()}')]
    def jal(self):
        return [('BR', f'jal {self.pcdst()}')]
    def jalr(self):
        return [('LA', self.r.choice(PCREGS), self.pcdst())]
    def consome(self, rl):
        rd = self.r.choice(XREGS)
        if self.r.random() < 0.5:
            l = f'andi {rd}, {rl}, {self.r.randint(0, 2047)}    # forwarding do PC + 4 (operando A)'
        else:
            l = f'and {rd}, x0, {rl}    # forwarding do PC + 4 (operando B)'
        return l
    def fp_rrr(self):
        op, rd = self.r.choice(FP_RRR), self.fdst()
        l = [f'{op} {rd}, {self.fsrc()}, {self.fsrc()}']; self.marca_f(rd); return l
    def fp_cmp(self):
        op, rd = self.r.choice(FP_CMP), self.xdst()
        l = [f'{op} {rd}, {self.fsrc()}, {self.fsrc()}']; self.marca_x(rd); return l
    def fp_mv(self):
        if self.r.random() < 0.5:
            rd = self.fdst(); l = [f'fmv.w.x {rd}, {self.xsrc()}']; self.marca_f(rd); return l
        rd = self.xdst(); l = [f'fmv.x.w {rd}, {self.fsrc()}']; self.marca_x(rd); return l
    def fp_cvt(self):
        if self.r.random() < 0.5:
            rd = self.fdst(); l = [f'fcvt.s.w {rd}, {self.xsrc()}']; self.marca_f(rd); return l
        rd = self.xdst(); l = [f'fcvt.w.s {rd}, {self.fsrc()}']; self.marca_x(rd); return l
    def fp_sgnj(self):
        rs, rd = self.fsrc(), self.fdst()
        op = self.r.choice(['fmv.s', 'fneg.s'])
        l = [f'{op} {rd}, {rs}']; self.marca_f(rd); return l

    def prologo(self):
        l = ['# Habilita a FPU no Spike (mstatus.FS); no IP, o csrs não tem efeito.',
             'lui  t0, 0x2', 'csrs mstatus, t0',
             f'lui  {BASE}, 0x80010          # base da memória de dados']
        for k in range(16):    # inicializa a região de dados (16 palavras)
            v = self.r.randrange(0, 1 << 32)
            l += [f'li   t1, {v:#010x}', f'sw   t1, {4*k}({BASE})']
        for x in XREGS + PCREGS:   # registradores X com valores aleatórios
            l.append(f'li   {x}, {self.r.randrange(-(1 << 31), 1 << 31)}')
        for f in FREGS:        # registradores F: normais ou especiais
            v = (self.r.choice(FP_ESPECIAIS) if self.r.random() < self.p['p_fp_especial']
                 else self.r.choice(FP_NORMAIS) * self.r.choice([1, 1, -1]))
            l += [f'li   t1, {f2bits(v):#010x}', f'fmv.w.x {f}, t1']
        return l

    def gera(self, n):
        classes = list(self.p['pesos'].keys())
        pesos = [self.p['pesos'][c] for c in classes]
        for _ in range(n):
            self.blocos.append(getattr(self, self.r.choices(classes, pesos)[0])())
        # rótulos: um por bloco; desvios para 1 a 4 blocos adiante (ou o fim)
        nb = len(self.blocos)
        out = []
        for i, b in enumerate(self.blocos):
            out.append(f'B{i}:')
            if i in self.consumidor:
                out.append(self.consome(self.consumidor[i]))
            for item in b:
                if isinstance(item, tuple) and item[0] == 'BR':
                    alvo = min(i + self.r.randint(1, 4), nb)
                    rot = f'B{alvo}' if alvo < nb else 'fim'
                    out.append(f'{item[1]}, {rot}')
                    rl = item[1].split()[1]
                    if item[1].startswith('jal ') and rl != 'x0' and alvo < nb:
                        self.consumidor.setdefault(alvo, rl)
                elif isinstance(item, tuple) and item[0] == 'LA':
                    alvo = min(i + self.r.randint(1, 4), nb)
                    rot = f'B{alvo}' if alvo < nb else 'fim'
                    self.nrot += 1
                    out.append(f'J{self.nrot}: auipc {item[1]}, %pcrel_hi({rot})')
                    out.append(f'jalr {item[2]}, %pcrel_lo(J{self.nrot})({item[1]})')
                    if item[2] != 'x0' and alvo < nb:
                        self.consumidor.setdefault(alvo, item[2])
                else:
                    out.append(item)
        return out

def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('--semente', type=int, default=1)
    ap.add_argument('--n', type=int, default=300, help='número de blocos (instruções) aleatórios')
    ap.add_argument('--perfil', default=None, help='JSON com pesos e probabilidades (padrão: embutido)')
    ap.add_argument('--mem', choices=['byte', 'word'], default='byte')
    ap.add_argument('-o', '--saida', required=True)
    a = ap.parse_args()
    perfil = dict(PERFIL_PADRAO)
    if a.perfil:
        p = json.load(open(a.perfil))
        perfil.update({k: v for k, v in p.items() if k != 'pesos'})
        perfil['pesos'] = {**PERFIL_PADRAO['pesos'], **p.get('pesos', {})}
    g = Gerador(a.semente, perfil, a.mem)
    corpo = g.prologo() + g.gera(a.n)
    with open(a.saida, 'w') as f:
        f.write(f'# Gerado por gera_programa.py --semente {a.semente} --n {a.n} --mem {a.mem}'
                f'{" --perfil " + a.perfil if a.perfil else ""}\n')
        f.write('.section .data\n.align 8\n.global tohost\n.global fromhost\n'
                'tohost:   .dword 0\nfromhost: .dword 0\n\n.section .text\n.global start\nstart:\n')
        for l in corpo:
            f.write(l + '\n' if l.endswith(':') else '    ' + l + '\n')
        f.write('fim:\n    beq x0, x0, fim\n')

if __name__ == '__main__':
    main()
