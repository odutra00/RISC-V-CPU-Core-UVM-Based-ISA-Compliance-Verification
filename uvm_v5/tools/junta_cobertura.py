#!/usr/bin/env python3
"""junta_cobertura.py -- junta as contagens de bins (cobertura_*.txt) de várias execuções e gera o relatório.
Uso: junta_cobertura.py [arquivos...]   (padrão: cobertura_*.txt)  ->  cobertura.txt (resumo e bins não cobertos)
Bins que nenhuma instrução implementada pode atingir ficam fora do total (lista INATINGIVEIS, com o motivo)."""
import glob, sys, collections
INATINGIVEIS = {
    # rs2 de x1, x3, x4: o gerador reserva esses registradores aos valores derivados do PC (nunca são fontes)
    'instr.rs2.x1': 'registrador reservado (PC)', 'instr.rs2.x3': 'registrador reservado (PC)',
    'instr.rs2.x4': 'registrador reservado (PC)',
    # Entrada 100 do forwarding (PC + 4 do EX/MEM), inatingível nesta microarquitetura: o jal é resolvido no ID e
    # descarta 1 instrução (a do IF); o jalr, no EX, descarta 2 (IF e ID). A primeira instrução que pode ler o
    # registrador de ligação é a buscada no destino, que entra no pipeline depois do flush; quando ela chega ao EX,
    # o jal já está no MEM/WB (o valor vem pelo forwarding do WB, 001), e o jalr já saiu do pipeline (o valor vem do
    # register file); nunca pelo 100.
    'fwd.a.4.x': 'PC + 4 do EX/MEM (100): inatingível; jal descarta 1 instrução e jalr 2, e o consumidor do '
                 'registrador de ligação chega ao EX com o jal já no MEM/WB (forwarding 001) e o jalr fora do pipeline',
    'fwd.b.4.x': 'idem (operando B)',
    'ctrl.result.imm': 'ResultSrc 11 não é usado no IP: o lui passa o imediato pela ALU (passaB, ResultSrc 00)',
}
arqs = sys.argv[1:] or sorted(glob.glob('cobertura_*.txt'))
tot = collections.Counter()
for a in arqs:
    for linha in open(a):
        k, v = linha.split()
        tot[k] += int(v)
grupos = collections.defaultdict(lambda: [0, 0])
faltam = []
for k in sorted(tot):
    if k in INATINGIVEIS:
        continue
    g = '.'.join(k.split('.')[:2])
    grupos[g][1] += 1
    if tot[k] > 0:
        grupos[g][0] += 1
    else:
        faltam.append(k)
linhas = [f'Cobertura juntada de {len(arqs)} execuções', '']
cob = sum(v[0] for v in grupos.values()); n = sum(v[1] for v in grupos.values())
for g, (c, t) in sorted(grupos.items()):
    linhas.append(f'{g:16s} {c:4d}/{t:<4d} {100.0*c/t:6.1f}%')
linhas += ['', f'{"TOTAL":16s} {cob:4d}/{n:<4d} {100.0*cob/n:6.1f}%', '', 'Bins não cobertos:']
linhas += [f'  {k}' for k in faltam] or ['  (nenhum)']
linhas += ['', 'Excluídos do total:'] + [f'  {k}: {m}' for k, m in INATINGIVEIS.items()]
open('cobertura.txt', 'w').write('\n'.join(linhas) + '\n')
print('\n'.join(linhas))
