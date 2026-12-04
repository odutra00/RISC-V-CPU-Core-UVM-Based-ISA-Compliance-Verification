# uvm_v5 — segunda versão do ambiente UVM (IP_RISCV v5)

O ambiente da raiz do repositório continua como estava. Esta pasta é uma segunda versão, para o IP_RISCV v5 (`core` sem memórias e `cpu.v` só de simulação, com as memórias em RTL; ver `hw/README.md`). Ela acrescenta:

- **programas aleatórios com restrições** (`tools/gera_programa.py`), dirigidos por um perfil (`perfis/*.json`), além dos programas fixos;
- **cobertura funcional do core** (`dv/cov/cobertura_core.sv`), juntada entre várias sementes por `tools/junta_cobertura.py`.

Como as memórias do v5 não são físicas (só simulação), o programa continua entrando por `$readmemh` nas duas memórias. O estímulo não é gerado dentro do UVM (*sequences*): um *script* chamado pelo `Makefile` gera o programa, e o resto do fluxo é o do ambiente original.

## Fluxo

```text
perfil (JSON) + semente
        │
        ▼
tools/gera_programa.py ──► assembly/aleatorio_<semente>.asm      (ou um programa fixo: SRC=...)
        │
        ▼
riscv as/ld (link.ld) ──► ELF ──► .hex (texto e dados)  ──► $readmemh nas memórias do cpu.v
        │
        ▼
Spike (fora da simulação) ──► trace ──► tools/parser.py + tools/inject_trace.py ──► referência no DPI
        │
        ▼
xrun: riscv_tb_top (cpu_wrapper + cpu.v) ── commit_if ──► scoreboard (DUT x Spike, escritas nos registradores)
                         └── u_cov (cobertura_core.sv) ──► cobertura_<teste>.txt
        │
        ▼
tools/junta_cobertura.py ──► cobertura.txt (bins de todas as sementes)
```

## Uso

```
make full SRC=assembly/teste_v4_byte.asm [MEM=word]      programa fixo
make aleatorio SEMENTE=7 [N=300] [PERFIL=perfis/padrao.json] [MEM=byte]
make regressao SEMENTES="1 2 3 4 5" [N=300] [PERFIL=...]  várias sementes + cobertura juntada
make cobertura                                            relatório da cobertura juntada (cobertura.txt)
```

## Gerador (`tools/gera_programa.py`)

O perfil dá o peso de cada classe de instrução (`int_r`, `int_i`, `lui_auipc`, `load`, `store`, `branch`, `jal`, `jalr`, `fp_rrr`, `fp_cmp`, `fp_mv`, `fp_cvt`, `fp_sgnj`, `fp_mem`) e as probabilidades que dirigem os bins: de uma instrução depender da anterior (`p_dependencia`, para o *forwarding*), de usar o `x0`, de valores especiais de ponto flutuante e de imediatos extremos. Para mudar a distribuição, basta copiar `perfis/padrao.json` e mudar os pesos.

Restrições, para o programa ser válido no processador e comparável com o Spike:

- só as instruções implementadas no IP (sem `xor`, *shifts*, `sltu`, multiplicação e divisão; CSRs só no `csrs` que habilita a FPU);
- `s11` guarda a base da memória de dados; os acessos ficam nas 16 palavras da memória por byte, alinhados ao tamanho, e essa região é inicializada no começo do programa;
- desvios e saltos só para a frente (1 a 4 blocos adiante): o programa sempre termina;
- os valores derivados do PC (`auipc`, `jal`, `jalr`) vão só para `x1`, `x3` e `x4`, que nunca são fontes (o Spike roda a partir de 0x80000000, o processador a partir de 0); no alvo de cada salto, um "consumidor" (`andi rd, xPC, imm` ou `and rd, x0, xPC`) tenta exercitar o *forwarding* do PC + 4.

## Cobertura (`dv/cov/cobertura_core.sv`)

Módulo *white-box* ligado aos sinais do `u_core` em `sim/riscv_tb_top.sv`, com os *covergroups* `cg_instr` (mnemônicos e registradores), `cg_ctrl` (operações da ULA e da FPU, tipos de imediato, origem do resultado), `cg_fluxo` (desvios tomados e não tomados, *flushes*) e `cg_fwd` (seletores do *forwarding* dos operandos A e B, X e F). O IMC não está instalado no servidor; por isso, além dos *covergroups*, o módulo conta os bins num arquivo de texto (`cobertura_<teste>.txt`), e `tools/junta_cobertura.py` junta as contagens de todas as sementes.

Resultado com 10 sementes de 300 instruções (perfil padrão, memória por byte): **0 divergências** com o Spike e **195 de 195 bins atingíveis (100 %)**: mnemônicos (44), `rd`, `rs1`, `rs2`, operações da ULA e da FPU, imediatos, origens do resultado, desvios tomados e não tomados, *flushes* e os seletores do *forwarding*.

Bins declarados inatingíveis em `tools/junta_cobertura.py` (fora da conta, listados no relatório com o motivo):

- **entrada 100 do *forwarding* (PC + 4 do EX/MEM), operandos A e B** (`fwd.a.4.x`, `fwd.b.4.x`): o `jal` é resolvido no ID e descarta 1 instrução (a do IF); o `jalr`, resolvido no EX, descarta 2 (IF e ID). A primeira instrução que pode ler o registrador de ligação é a do destino do salto, que só entra no *pipeline* depois do *flush*; quando ela chega ao EX, o `jal` já está no MEM/WB, e o valor vem pelo *forwarding* do WB (001), e o `jalr` já saiu do *pipeline*, e o valor vem do próprio *register file*. Nenhum programa leva o PC + 4 do EX/MEM ao EX: a entrada existe no hardware, mas nunca é selecionada. O gerador põe um consumidor do registrador de ligação no destino de cada salto justamente para tentar atingi-la; em 10 sementes, nenhuma vez;
- `rs2` de `x1`, `x3` e `x4`: registradores reservados pelo gerador aos valores derivados do PC;
- `ctrl.result.imm`: `ResultSrc` 11 não é usado no IP (o `lui` passa o imediato pela ULA).
