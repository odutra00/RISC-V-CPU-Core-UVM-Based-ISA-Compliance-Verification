# RISC-V single cycle no ambiente UVM

Modelo de *wrapper* para o processador *single cycle* da atividade do tópico RISC-V *single cycle*
do livro (conjunto mínimo: `add`, `sub`, `and`, `or`, `slt`, `addi`, `lw`, `sw`, `bne` e `lui`).

## Uso

1. Copiar os módulos do processador (`cpu.v` e os demais) para `hw/rtl/`.
2. Copiar `singlecycle/cpu_wrapper.sv` para `hw/rtl/` e `singlecycle/filelist_rtl.f` para
   `hw/filelist_rtl.f` (ajustar a lista se os nomes dos módulos forem outros).
3. Rodar o programa de teste:

```bash
make full SRC=assembly/programa_teste_singlecycle.asm
```

O resultado esperado é `Matches=32 Mismatches=0` e `UVM_ERROR : 0`.

## O que o processador precisa ter

- Topo `cpu #(.PROGRAMA(...)) (clk, rst)`, com reset ativo em 1, PC iniciando em 0 e memória de
  instruções carregada por `$readmemh(PROGRAMA, ...)`.
- Sinais internos usados pelo *wrapper* (referência hierárquica, sem portas novas):
  `DUT.PC`, `DUT.INST`, `DUT.RegWrite` e `DUT.u_dp.W` (dado escrito no *register file*).
  Se os nomes forem outros, ajustar só o *wrapper*.
- Memória de dados que use só os bits baixos do endereço: o programa usa a base `0x80001000`
  (`lui`), dentro da RAM do Spike (`0x80000000`); os endereços 0 a `0xfff` são do módulo de
  *debug* do Spike e não podem ser usados.

## Por que não há *pipeline* auxiliar

No *single cycle*, PC, instrução, registrador de destino e dado escrito existem no mesmo ciclo,
antes da borda que grava o *register file*; o *commit* é `RegWrite && rd != 0`, lido direto do DUT.
