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




# IP_RISCV — microarquitetura RISC-V RV32I/RV32IF em pipeline de 5 estágios (v4)

Este projeto implementa um IP de uma microarquitetura RISC-V RV32I, e na v4 RV32IF (apenas modo usuário), com o wrapper que compensa a latência do pipeline para a comparação de commits entre o DUT e o *golden model* (Spike, emulador oficial RISC-V) num ambiente UVM.

**Versão 4 (RV32IF)**: versão 3 + **FPU** e **Register File F** (livro, Tópico "RISC-V FPU"). Os dois bancos são lidos em paralelo (campos fA e fB no ID/EX); a FPU combinacional fica em paralelo à ALU no EX, e muxes escolhem a entrada A da FPU (fA ou A, para `fmv.w.x` e `fcvt.s.w`), o resultado que segue no D (ALU ou FPU) e o dado de store (B ou fB, para `fsw`). O forwarding de 5 entradas vale também para fA e fB: cada operando tem um seletor, e o `fowardingControl` compara o endereço e a classe (X ou F) do registrador fonte. O dado do WB vai aos dois bancos, com `xWE` e `fWE`.

Instruções F suportadas (as da FPU do livro, arredondamento sempre ao par mais próximo): `flw`, `fsw`, `fadd.s`, `fsub.s`, `fmul.s`, `fmin.s`, `fmax.s`, `feq.s`, `flt.s`, `fle.s`, `fmv.x.w`, `fmv.w.x`, `fcvt.s.w`, `fcvt.w.s`, e `fmv.s`/`fneg.s` (`fsgnj.s`/`fsgnjn.s` com rs1 = rs2). A v4 implementa também o **`auipc`** (PC + imediato U), que a pseudoinstrução `la` gera (`auipc` + `addi`): um mux na entrada A da ALU recebe o PC da instrução (o PC + 4 do pipeline do PC, menos 4).

Não há divisão, raiz quadrada, FMA, conversões sem sinal, `fclass` nem CSRs: uma instrução F não suportada não escreve em nenhum banco, e as instruções de CSR são decodificadas como instruções sem efeito.

![Microarquitetura](microarquitetura_pipeline.png)

A imagem do projeto original está em `estagios_flow_ajustado_escrita_sincrona_foward_ORIGINAL.png`.

## Versões

O repositório evolui em cinco versões, cada uma marcada por uma *tag* do git (`git checkout v1.1`, ou o `.zip` da *release* no GitHub). São as mesmas do livro *Front-End de Desenvolvimento de Circuitos Integrados* (cap. 8, Tópico "Pipeline RISC", Seção "Pipeline readequado a memórias com leitura síncrona"; a v4, Tópico "RISC-V FPU"):

| Versão | Controle de fluxo | Forwarding | NOPs no programa |
|---|---|---|---|
| `v1.1` | não (sem branches, JAL e JALR) | não | *data hazards* |
| `v1.2` | só JAL e JALR, sem flush | não | *data hazards* e depois dos saltos |
| `v2` | branches, JAL e JALR, com flush | não | *data hazards* |
| `v3` | branches, JAL e JALR, com flush | sim (5 entradas) | nenhum |
| `v4` | como a v3, + FPU e Register File F (RV32IF) | sim (5 entradas, também em fA e fB) | nenhum |

`git diff v1.2 v2` mostra só o que uma versão acrescenta à anterior.

## Memória de dados: parâmetro `BYTE_ADDRESSABLE`

Em todas as versões, a memória de dados é escolhida pelo parâmetro `BYTE_ADDRESSABLE` do `cpu.v` (e do `cpu_wrapper.sv`), sem diretivas de pré-compilação:

- `BYTE_ADDRESSABLE = 1` (padrão): `memTopo32LittleEndian`, com `lb`/`lbu`/`lh`/`lhu`/`lw` e `sb`/`sh`/`sw`. O programa deve inicializar a memória com stores;
- `BYTE_ADDRESSABLE = 0`: `memory_write_first` só de palavras (`lw`/`sw`), inicializada por `INIT_FILE_RAM`. Com o padrão `BYTE_WORD_DADOS = 1`, o endereço é usado diretamente como índice da palavra (os testes acessam a memória com os mesmos endereços na escrita e na leitura); para programas que acessam dados inicializados pelo `INIT_FILE_RAM` com `la` (endereço em bytes), use `BYTE_WORD_DADOS = 0` (palavra = endereço / 4).

No ambiente UVM, a escolha é feita na linha de comando, sem editar o código: `make full SRC=assembly/teste_v3_word.asm MEM=word` ou `MEM=byte` (padrão), que passa `-defparam riscv_tb_top.u_dut.BYTE_ADDRESSABLE=...` ao `xrun`.

Os arquivos RTL desta versão estão em `filelist_rtl.f` (incluído pela `filelist.f` do ambiente UVM com `-f hw/filelist_rtl.f`).

## Verificação

Verificado com o ambiente UVM (Xcelium 24.09 + Spike em RV32IMF), sem erros nem asserções falhando: `teste_v4_word.asm` (102/102 commits), `teste_v4_byte.asm` (114/114), e, sem regressão, `teste_v3_word.asm` (59/59), `teste_v3_byte.asm` (71/71), `program_sem_bolhas.asm` (66/66) e `program_mem_lh_sh_lw.asm` (63/63).

Para a v4, o ambiente compara também as escritas no Register File F: o `cpu_wrapper.sv` gera um commit para `xWE` (rd ≠ x0) ou `fWE`, com `rd_addr = 32 + rd` para os registradores F (`commit_if.rd_addr` tem 6 bits), e o `tools/parser.py` lê as linhas `fN` do trace do Spike (ignorando os CSRs, como o `fflags`, que o IP não tem); dos valores que dependem do PC (`jal`, `jalr` e `auipc`), o parser desconta a base 0x80000000 do Spike. O programa da Atividade 2 do Tópico "RISC-V FPU" do livro (com o *linker script* do livro, ROM e RAM em 0) foi conferido por simulação, com `BYTE_WORD_DADOS = 0`: `result_fp` = 0x407E6680 (3,975) e `result_int` = 4, com o `la` relaxado (`addi`) e sem relaxamento (`auipc` + `addi`). Os programas com instruções F começam habilitando a FPU no Spike (`lui t0, 0x2` e `csrs mstatus, t0`); o IP decodifica o `csrs` como instrução sem efeito.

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
- Banco de registradores: `registerfileWF` (escrita na borda de subida, leitura combinacional com bypass *write first*); na v4, o mesmo módulo é o Register File F, com o parâmetro `R0_ZERO = 0` (o `f0` é um registrador comum, ao contrário do `x0`).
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












