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




# IP_RISCV — microarquitetura RISC-V RV32I/RV32IF em pipeline de 5 estágios (v5)

Este projeto implementa um IP de uma microarquitetura RISC-V RV32I, e na v4 RV32IF (apenas modo usuário), com o wrapper que compensa a latência do pipeline para a comparação de commits entre o DUT e o *golden model* (Spike, emulador oficial RISC-V) num ambiente UVM.

**Versão 5 (abstração `core`, para a síntese)**: a v4 sem as memórias. O pipeline, o forwarding, a FPU e os register files são os da v4, sem mudança, e ficam no módulo `core` (`rtl/core.v`), o único que vai para a síntese. As memórias de programa e de dados saem do núcleo e ficam no `cpu` (`rtl/cpu.v`), que passa a ser um topo **só de simulação**: instancia o `core` e as duas memórias em RTL, inicializadas por `$readmemh`, como na v4. Ver a seção "Versão 5: core sem memórias".

![Abstração core (síntese) e topo de simulação cpu com as memórias](core_wrapper.png)

**Versão 4 (RV32IF)**: versão 3 + **FPU** e **Register File F** (livro, Tópico "RISC-V FPU"). Os dois bancos são lidos em paralelo (campos fA e fB no ID/EX); a FPU combinacional fica em paralelo à ALU no EX, e muxes escolhem a entrada A da FPU (fA ou A, para `fmv.w.x` e `fcvt.s.w`), o resultado que segue no D (ALU ou FPU) e o dado de store (B ou fB, para `fsw`). O forwarding de 5 entradas vale também para fA e fB: cada operando tem um seletor, e o `fowardingControl` compara o endereço e a classe (X ou F) do registrador fonte. O dado do WB vai aos dois bancos, com `xWE` e `fWE`.

Instruções F suportadas (as da FPU do livro, arredondamento sempre ao par mais próximo): `flw`, `fsw`, `fadd.s`, `fsub.s`, `fmul.s`, `fmin.s`, `fmax.s`, `feq.s`, `flt.s`, `fle.s`, `fmv.x.w`, `fmv.w.x`, `fcvt.s.w`, `fcvt.w.s`, e `fmv.s`/`fneg.s` (`fsgnj.s`/`fsgnjn.s` com rs1 = rs2). A v4 implementa também o **`auipc`** (PC + imediato U), que a pseudoinstrução `la` gera (`auipc` + `addi`): um mux na entrada A da ALU recebe o PC da instrução (o PC + 4 do pipeline do PC, menos 4).

Não há divisão, raiz quadrada, FMA, conversões sem sinal, `fclass` nem CSRs: uma instrução F não suportada não escreve em nenhum banco, e as instruções de CSR são decodificadas como instruções sem efeito.

![Microarquitetura](microarquitetura_pipeline.png)

A imagem do projeto original está em `estagios_flow_ajustado_escrita_sincrona_foward_ORIGINAL.png`.

## Versões

O repositório evolui em seis versões, cada uma marcada por uma *tag* do git (`git checkout v1.1`, ou o `.zip` da *release* no GitHub). São as mesmas do livro *Front-End de Desenvolvimento de Circuitos Integrados* (cap. 8, Tópico "Pipeline RISC", Seção "Pipeline readequado a memórias com leitura síncrona"; a v4, Tópico "RISC-V FPU"; a v5, cap. 13, "Projeto completo de front-end"):

| Versão | Controle de fluxo | Forwarding | NOPs no programa |
|---|---|---|---|
| `v1.1` | não (sem branches, JAL e JALR) | não | *data hazards* |
| `v1.2` | só JAL e JALR, sem flush | não | *data hazards* e depois dos saltos |
| `v2` | branches, JAL e JALR, com flush | não | *data hazards* |
| `v3` | branches, JAL e JALR, com flush | sim (5 entradas) | nenhum |
| `v4` | como a v3, + FPU e Register File F (RV32IF) | sim (5 entradas, também em fA e fB) | nenhum |
| `v5` | como a v4; memórias fora do `core` (síntese só do `core`) | como a v4 | nenhum |

`git diff v1.2 v2` mostra só o que uma versão acrescenta à anterior.

## Versão 5: core sem memórias

**Por que as memórias saem.** A v4 só tem, como entradas, `clk` e `rst`, e nenhuma saída de dados: o programa é carregado por `$readmemh` e os resultados ficam dentro do processador. A ferramenta de síntese elimina toda lógica que não influencia nenhuma saída, e, num circuito sem saídas de dados, isso é praticamente o circuito inteiro. Além disso, memórias descritas em RTL viram milhares de flip-flops e multiplexadores na síntese: num chip, elas seriam blocos prontos, gerados por um compilador de memória (macros de SRAM/ROM), e não lógica sintetizada; se entrassem na síntese, dominariam a área e a potência e esconderiam o PPA do processador. Por isso, na v5:

- `core.v` = o pipeline da v4 inteiro, menos as duas memórias. As interfaces das memórias viram portas do `core`:

  | Porta | Direção | Largura | Função |
  |---|---|---|---|
  | `imem_addr` | saída | 32 | endereço da instrução (o PC) |
  | `imem_rdata` | entrada | 32 | instrução lida |
  | `dmem_addr` | saída | 32 | endereço do dado (resultado da ALU no EX/MEM) |
  | `dmem_we` | saída | 1 | escrita (store) |
  | `dmem_be` | saída | 4 | habilitação de escrita por byte (`sb`, `sh`, `sw`) |
  | `dmem_wdata` | saída | 32 | dado de escrita, já alinhado ao byte |
  | `dmem_rdata` | entrada | 32 | palavra lida |

  Com essas portas, o `core` tem entradas e saídas de dados, e a síntese não elimina a lógica. A parte "processador" do acesso por byte fica no `core` (alinhamento do dado de escrita, `byteEnableDecoder` e `memReadManager`, que extrai e estende o byte ou a meia palavra lida): a memória externa só guarda palavras, com escrita por byte;
- `cpu.v` = topo **só de simulação**, com os mesmos parâmetros e portas (`clk`, `rst`) da v4: instancia `u_core` e as memórias em RTL (`memory_write_first` para o programa; `memByteAddressable32WF` ou `memory_write_first` para os dados), na borda de descida (`n_clk`), como na v4. O comportamento ciclo a ciclo é o mesmo da v4 (a regressão UVM dá os mesmos commits);
- `cpu_wrapper.sv` e `cpu_TB.v` observam os sinais internos por `DUT.u_core.`.

**Temporização das portas de memória.** As memórias leem e escrevem na borda de descida. Para o `core`, isso quer dizer que `imem_addr` e as saídas `dmem_*` precisam chegar à memória em meio ciclo (antes da descida), e que `imem_rdata` e `dmem_rdata` chegam depois da descida e têm o outro meio ciclo até o registrador seguinte (IF/ID e MEM/WB, na subida). No SDC (`synth/constraints.sdc`), os atrasos de entrada e saída dessas portas são referidos à borda de descida (`-clock_fall`).

**Correções da v5** (sem mudar o comportamento):

- `branchControl.v`: o `case` sem `default` e o `branchTaken` lido no próprio `always` formavam um laço combinacional, que o Genus quebrava com *loop breakers*; agora há um `default` e uma variável `cond`;
- memória de programa do `cpu.v`: com `BYTE_WORD_PROG = 0` (endereço por byte), o endereço tem 2 *bits* a mais; na v4, só 1/4 das `MEMORY_SIZE_PROG` palavras era alcançável (256 de 1024).

**Verificação.** Mesmos resultados da v4 no ambiente UVM original: `teste_v4_word` 102/102, `teste_v4_byte` 114/114, `teste_v3_word` 59/59, `teste_v3_byte` 71/71, `program_mem_lh_sh_lw` 63/63, sem `UVM_ERROR`. A segunda versão do ambiente (`uvm_v5/` no repositório UVM) acrescenta programas aleatórios com restrições e cobertura funcional do `core`.

## Síntese (pasta `synth/`)

Genus 22.1, SkyWater 130 nm com a biblioteca OSU 12 trilhas *high speed* (`sky130_osu_sc_12T_hs`), uma só biblioteca e um só *corner* (típico, 1,8 V, 25 °C). Só o `core` é sintetizado.

```
cd synth
make programa               # monta programa/teste_fpu.s (programa do livro, cap13) com o linker script do livro
make vcd PERIOD=150         # atividade: tb_atividade.sv roda o programa e grava vcd/atividade_150.vcd
make baseline VCD=vcd/atividade_150.vcd   # período de 150 ns
make ppa1     VCD=vcd/atividade_120.vcd   # 120 ns
make ppa2     VCD=vcd/atividade_50.vcd    # 50 ns
make potencia RUN=ppa1 PERIOD=120         # só a potência com o VCD, sobre o .db já sintetizado
```

- `constraints.sdc`: as *constraints* da tabela do livro, em porcentagem do período (`PERIOD`): incerteza de *setup* 10 %, transição do *clock* 10 %, latência de fonte 5 % e de rede 3 %, atrasos de E/S de 30 % (das portas de memória, referidos à borda de descida), carga de 0,04 pF nas saídas;
- `genus_script.tcl`: lê o RTL do `core`, aplica o SDC, sintetiza (`syn_generic`, `syn_map`, `syn_opt`), lê a atividade do VCD (`read_stimulus`) e grava os relatórios em `reports/<cenário>/` (área, *timing*, potência, QoR) e a *netlist* em `outputs/<cenário>/`; `potencia.tcl` refaz só a potência (`power.rpt` com o VCD, `power_padrao.rpt` sem);
- `tb_atividade.sv`: *testbench* do `cpu` (core + memórias) que roda o programa do livro (os dados entram pelo próprio *testbench* nos bancos de bytes da memória de dados), confere o resultado (3,975 = 0x407E6680 e 4) e grava o VCD só do `u_core`, até o laço final.

**Escolha dos períodos.** Na primeira rodada (30, 20 e 10 ns; relatórios em `synth/rodada1_30_20_10_reports/`), nenhum cenário cumpriu o *timing*: o pior caminho, nos três, é o de meio ciclo `dmem_rdata` (30 % do período depois da borda de descida) → extensão do byte (`memReadManager`) → forwarding do dado lido (011) → multiplicador da FPU → `D_EX_MEM`, com folga de só 10 % do período menos o setup. Os caminhos internos limitam o `core` a ~60 MHz (16–17 ns). Com 100 ns, o PPA1 ainda deixou −0,41 ns; por isso os cenários do livro são 150, 120 e 50 ns: dois cumprem o *timing* e o terceiro não, para a análise do caminho crítico (Atividade 6 do livro).

Resultados (Genus 22.1, sky130 OSU 12T_hs, tt 1,8 V 25 °C; potência com o VCD do programa do livro, 26 instruções em 26 ciclos):

| Métrica | baseline (150 ns) | PPA1 (120 ns) | PPA2 (50 ns) |
|---|---|---|---|
| Área de células (µm²) | 276 748 | 281 391 | 284 057 |
| Células (sequenciais) | 22 851 (2 557) | 23 970 (2 557) | 23 788 (2 557) |
| Potência total (mW): interna + chaveamento | 6,07 | 6,89 | 14,13 |
| Potência de fuga (µW) | 3,96 | 4,15 | 3,80 |
| WNS / TNS (ns) | 0 / 0 | 0 / 0 | −4,27 / −146,2 |
| Caminhos com violação | 0 | 0 | 96 |
| Slack reg → reg (ns) | 105,46 | 80,54 | 19,21 |
| Slack reg → saída (ns) | 13,90 | 10,19 | 3,23 |
| Energia por instrução (pJ; CPI = 1) | 911 | 827 | 706 |

No PPA2, o caminho crítico (8,3 ns, para ~4 ns de folga) tem ~1,7 ns de leitura e forwarding, ~2,4 ns de multiplicador e ~4,3 ns de normalização, arredondamento e mux do resultado. Uma bolha no load-use (sem o forwarding 011) ou memórias na borda de subida (o acesso passa a ter o ciclo inteiro) fariam o PPA2 cumprir o *timing*; um multiplicador com árvore de Wallace e CPA, sozinho, não.

## Memória de dados: parâmetro `BYTE_ADDRESSABLE`

Em todas as versões, a memória de dados é escolhida pelo parâmetro `BYTE_ADDRESSABLE` do `cpu.v` (e do `cpu_wrapper.sv`), sem diretivas de pré-compilação:

- `BYTE_ADDRESSABLE = 1` (padrão): na v4, `memTopo32LittleEndian`; na v5, `memByteAddressable32WF` no `cpu.v`, com o alinhamento e a extensão no `core`; com `lb`/`lbu`/`lh`/`lhu`/`lw` e `sb`/`sh`/`sw`. O programa deve inicializar a memória com stores;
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
│  │              cpu.v (core.v + memórias)                  │  │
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

**cpu_wrapper.sv** NÃO faz parte da microarquitetura. Não deve ser sintetizado. Na v5, o **cpu.v** também não: ele só junta o `core` e as memórias para a simulação.

Ele existe apenas para integração com o ambiente UVM,
permitindo:

1. exposição do estado arquitetural necessário ao commit;
2. alinhamento temporal dos sinais até WB;
3. criação de pipelines auxiliares de verificação;
4. adaptação de reset e interfaces.

A síntese do processador deve ser realizada diretamente
sobre **core.v** (pasta `synth/`).

Assim, alterações realizadas no wrapper, mesmo que utilizando estruturas sintetizáveis, não afetam a lógica
sintetizável do processador.


```












