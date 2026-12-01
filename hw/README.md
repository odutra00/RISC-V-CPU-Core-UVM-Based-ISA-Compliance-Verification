---
mainfont: "DejaVu Serif"
monofont: "DejaVu Sans Mono"
header-includes:
  - \usepackage{fontspec}
  - \directlua{luaotfload.add_fallback("EmojiFallback", {"Symbola:mode=node;"})}
  - \setmainfont[RawFeature={fallback=EmojiFallback}]{DejaVu Serif}
  - \setmonofont[RawFeature={fallback=EmojiFallback}]{DejaVu Sans Mono}
pdf-engine: lualatex
---




# IP_RISCV — microarquitetura RISC-V RV32I em pipeline de 5 estágios (v3)

Este projeto implementa um IP de uma microarquitetura RISC-V RV32I (apenas modo usuário), com o wrapper que compensa a latência do pipeline para a comparação de commits entre o DUT e o *golden model* (Spike, emulador oficial RISC-V) num ambiente UVM.

**Versão 3 (completa)**: versão 2 + **forwarding** de 5 entradas (Register File, WB, ALU no EX/MEM, dado lido da memória no MEM e PC + 4 no EX/MEM). Como a memória de dados é lida na borda de descida, o forwarding do dado lido resolve também o *load-use*, sem bolha; o programa não precisa de NOPs.

![Microarquitetura](microarquitetura_pipeline.png)

A imagem do projeto original está em `estagios_flow_ajustado_escrita_sincrona_foward_ORIGINAL.png`.

## Versões

O repositório evolui em quatro versões, cada uma marcada por uma *tag* do git (`git checkout v1.1`, ou o `.zip` da *release* no GitHub). São as mesmas do livro *Front-End de Desenvolvimento de Circuitos Integrados* (cap. 8, Tópico "Pipeline RISC", Seção "Pipeline readequado a memórias com leitura síncrona"):

| Versão | Controle de fluxo | Forwarding | NOPs no programa |
|---|---|---|---|
| `v1.1` | não (sem branches, JAL e JALR) | não | *data hazards* |
| `v1.2` | só JAL e JALR, sem flush | não | *data hazards* e depois dos saltos |
| `v2` | branches, JAL e JALR, com flush | não | *data hazards* |
| `v3` | branches, JAL e JALR, com flush | sim (5 entradas) | nenhum |

`git diff v1.2 v2` mostra só o que uma versão acrescenta à anterior.

## Memória de dados: parâmetro `BYTE_ADDRESSABLE`

Em todas as versões, a memória de dados é escolhida pelo parâmetro `BYTE_ADDRESSABLE` do `cpu.v` (e do `cpu_wrapper.sv`), sem diretivas de pré-compilação:

- `BYTE_ADDRESSABLE = 1` (padrão): `memTopo32LittleEndian`, com `lb`/`lbu`/`lh`/`lhu`/`lw` e `sb`/`sh`/`sw`. O programa deve inicializar a memória com stores;
- `BYTE_ADDRESSABLE = 0`: `memory_write_first` só de palavras (`lw`/`sw`), inicializada por `INIT_FILE_RAM`.

No ambiente UVM, a escolha é feita na linha de comando, sem editar o código: `make full SRC=assembly/teste_v3_word.asm MEM=word` ou `MEM=byte` (padrão), que passa `-defparam riscv_tb_top.u_dut.BYTE_ADDRESSABLE=...` ao `xrun`.

Os arquivos RTL desta versão estão em `filelist_rtl.f` (incluído pela `filelist.f` do ambiente UVM com `-f hw/filelist_rtl.f`).

## Verificação

Verificado com o ambiente UVM (Xcelium 24.09 + Spike), sem erros nem asserções falhando: `teste_v3_word.asm` (59/59 commits), `teste_v3_byte.asm` (71/71), `program_sem_bolhas.asm` (66/66) e `program_mem_lh_sh_lw.asm` (63/63).

## Papel do cpu_wrapper.sv

```text
┌───────────────────────────────────────────────────────────────┐
│                        cpu_wrapper.sv                         │
│                                                               │
│  Função: adaptação para UVM                                   │
│                                                               │
│  ┌─────────────────────────────────────────────────────────┐  │
│  │                       cpu.sv                            │  │
│  │                                                         │  │
│  │  IF → ID → EX → MEM → WB                                │  │
│  │                                                         │  │
│  │  Program Memory  (readmemh)                             │  │
│  │  Data Memory     (readmemh)                             │  │
│  │  Register File                                          │  │
│  └─────────────────────────────────────────────────────────┘  │
│                                                               │
│                 sinais internos do DUT                        │
│                                                               │
│      pc_IF_Inst      rd_WB      writeBack_WB                  │
│           │            │             │                        │
│           ▼            ▼             ▼                        │
│                                                               │
│      Commit Adapter Logic                                     │
│                                                               │
│      valid = regFileWE_WB && rd_WB!=0                         │
│                                                               │
│      pc      = PC levado pelo pipeline auxiliar                                 │
│      rd_addr = rd_WB                                          │
│      rd_data = writeBack_WB                                   │
│                                                               │
│                                                               │
│      Pipeline auxiliar de instrução                           │
│                                                               │
│      inst_IF                                                  │
│         │                                                     │
│         ▼                                                     │
│      inst_ID_commit                                           │
│         │                                                     │
│         ▼                                                     │
│      inst_EX_commit                                           │
│         │                                                     │
│         ▼                                                     │
│      inst_MEM_commit                                          │
│         │                                                     │
│         ▼                                                     │
│      commit_instr                                             │
│                                                               │
│      (não existe originalmente em cpu.sv)                     │
│                                                               │
└───────────────────────┬───────────────────────────────────────┘
                        │
                        ▼
                commit_if interface
                        │
```

O pipeline auxiliar leva até o WB a instrução e o PC dela (`pc_IF_Inst`), que nem todas as versões levam: a v1.1 não implementa JAL e JALR e, por isso, não tem o PC + 4 no WB.

## Memórias e banco de registradores

Os módulos de memória e o banco de registradores são os mesmos do livro (cap. 8, "Memórias aplicadas a pipelines"):

- `memory_write_first`: escrita **e leitura síncronas** (write first: durante uma escrita, a saída recebe o dado escrito). Do projeto ficam só a inicialização e o endereçamento (`MEMORY_SIZE`, `INIT_FILE`, `BYTE_WORD`, `$readmemh`).
- Memória de programa (`programMemory`) e memória de dados: leem e escrevem na **borda de descida** (`n_clk`). O PC muda e os registradores de pipeline capturam na borda de subida; a memória tem meio ciclo para ler. Nenhum registrador de pipeline foi acrescentado.
- Banco de registradores: `registerfileWF` (escrita na borda de subida, leitura combinacional com bypass *write first*).
- Registradores de pipeline (`register.v`): **reset assíncrono** e **flush síncrono** numa porta própria (`flush`).
- Figura (`microarquitetura_pipeline.png`): gerada de `tikz/microarquitetura_pipeline.tex` (`xelatex microarquitetura_pipeline_wrapper.tex`), sobre as bases do livro (`tikz/tikz_estilos.tex`, `tikz/tikz_pipeline.tex` e `tikz/tikz_pipeline_sincrono.tex`).

## ⚠️ OBSERVAÇÃO

**cpu_wrapper.sv** NÃO faz parte da microarquitetura. Não deve ser sintetizada.

Ele existe apenas para integração com o ambiente UVM,
permitindo:

1. exposição do estado arquitetural necessário ao commit;
2. alinhamento temporal dos sinais até WB;
3. criação de pipelines auxiliares de verificação;
4. adaptação de reset e interfaces.

A síntese do processador deve ser realizada diretamente
sobre **cpu.sv**.

Assim, alterações realizadas no wrapper, mesmo que utilizando estrturas sintetízáveis, não afetam a lógica
sintetizável do processador.


```












