#################################################
# UVM v5 (IP_RISCV v5: core sem memórias + cpu.v de simulação com as memórias em RTL)
# O ambiente da raiz do repositório continua como estava; este é a segunda versão, com:
#  - programas aleatórios com restrições (tools/gera_programa.py, perfis em perfis/), além dos programas fixos;
#  - cobertura funcional do core (dv/cov/cobertura_core.sv), juntada entre várias sementes por tools/junta_cobertura.py.
# USO
# make full SRC=assembly/teste_v4_byte.asm [MEM=word]     programa fixo
# make aleatorio SEMENTE=7 [N=300] [PERFIL=perfis/padrao.json] [MEM=byte]
# make regressao SEMENTES="1 2 3 4 5" [N=300] [PERFIL=...]  várias sementes + cobertura juntada
# make cobertura                                           relatório da cobertura juntada (cobertura.txt)
#################################################
#################################################
# USO
# make asm
# make hex
# make trace
# make sim
# make gui
# make full
# make full SRC=assembly/teste_v3_word.asm MEM=word   (MEM=byte é o padrão)
# make clean

#make run
#monta program.asm → main.elf
#gera main.hex
#roda Spike
#gera trace.log
#parseia para trace_pushBack.log
#injeta no spike_dpi.cc
#pronto para rodar UVM
#################################################

#################################################
# TOOLCHAIN RISC-V
#################################################
AS      = /opt/riscv/bin/riscv64-unknown-elf-as
LD      = /opt/riscv/bin/riscv64-unknown-elf-ld
CC      = /opt/riscv/bin/riscv64-unknown-elf-gcc
OBJCOPY = /opt/riscv/bin/riscv64-unknown-elf-objcopy
OBJDUMP = /opt/riscv/bin/riscv64-unknown-elf-objdump
SPIKE   = /opt/riscv/bin/spike
# PK    = /opt/riscv/riscv64-unknown-elf/bin/pk

#################################################
# DIRETÓRIOS / ARQUIVOS
#################################################
ASM_DIR = assembly

SRC      = $(ASM_DIR)/teste_v4_byte.asm
LDFILE   = $(ASM_DIR)/link.ld  
OBJ      = $(ASM_DIR)/main.o
ELF      = $(ASM_DIR)/main.elf
#HEX      = $(ASM_DIR)/main.hex
HEX_TEXT = $(ASM_DIR)/main_text.hex
HEX_DATA = $(ASM_DIR)/main_data.hex
TRACE    = $(ASM_DIR)/trace.log
PUSHBK   = $(ASM_DIR)/trace_pushBack.log

#################################################
# FLAGS
#################################################
ASFLAGS = -march=rv32if -mabi=ilp32   # RV32F aceito (IP_RISCV v4); programas RV32I não mudam
# LDFLAGS = -m elf32lriscv -N -T $(LDFILE)
LDFLAGS = -march=rv32if -mabi=ilp32 -nostdlib -T $(LDFILE)

#################################################
# XRUN / UVM
#################################################
XRUN = xrun

UVM_HOME = /apps/cds/XCELIUM2409/tools.lnx86/methodology/UVM/CDNS-1.2

XRUN_FLAGS = \
	-uvmhome $(UVM_HOME) \
	-uvm \
	-sv \
	-64bit \
	-access +rwc \
	-timescale 1ns/1ns \
	-clean \
	-NOWARN DLCPTH \
	-incdir dv/include \
	-incdir dv/if \
	-incdir dv/scoreboard \
	-dpi \
	-coverage functional -covworkdir cov_work -covtest $(TESTE) -covoverwrite -covdut riscv_tb_top

FILELIST = filelist.f
TESTE ?= $(notdir $(basename $(SRC)))

# memória de dados do IP_RISCV: byte (lb/lh/sb/sh, memTopo32LittleEndian) ou word (só lw/sw)
MEM ?= byte
ifeq ($(MEM),word)
BYTE_ADDRESSABLE = 0
else
BYTE_ADDRESSABLE = 1
endif
DEFPARAM = -defparam riscv_tb_top.u_dut.BYTE_ADDRESSABLE=$(BYTE_ADDRESSABLE)

#################################################
# DEFAULT
#################################################
.PHONY: all
all: asm

#################################################
# ASM
#################################################
.PHONY: asm
asm: $(ELF)

$(OBJ): $(SRC)
	$(AS) $(ASFLAGS) -o $@ $<

$(ELF): $(OBJ)
	$(CC) $(LDFLAGS) -o $@ $<
	# $(LD) $(LDFLAGS) -o $@ $<

################################################
# HEX
#################################################
.PHONY: hex
hex: $(ELF)
	# $(OBJCOPY) -O ihex $< $(HEX_TEXT)
	# $(OBJCOPY) -O ihex $< $(HEX_DATA)
	# $(OBJCOPY) -O ihex -j .text $(ELF) $(HEX_TEXT)
	# $(OBJCOPY) -O ihex -j .data $(ELF) $(HEX_DATA)
	# $(OBJCOPY) -O verilog -j .text $(ELF) $(HEX_TEXT) #em byte, little endian
	# $(OBJCOPY) -O verilog -j .data $(ELF) $(HEX_DATA)

	$(OBJDUMP) -d $(ELF) | \
	awk '/^[[:space:]]*[0-9a-f]+:/ {print $$2}' \
	> $(HEX_TEXT)

	$(OBJDUMP) -s -j .data $(ELF) | \
	awk '/^[[:space:]]+[0-9a-fA-F]{4,}/ { \
		for(i=2;i<=NF;i++) \
			if($$i ~ /^[0-9a-fA-F]{8}$$/) { \
				printf "%s\n", substr($$i,7,2) substr($$i,5,2) substr($$i,3,2) substr($$i,1,2) \
			} \
	}' > $(HEX_DATA)


#################################################
# TRACE
#################################################
.PHONY: trace
trace: $(ELF)
	@echo "Running Spike in background..."
	# Roda o Spike em segundo plano (&) e salva o ID do processo ($!)
	@$(SPIKE) --isa=RV32IMF_ZICSR_ZIFENCEI \
	          --log-commits \
	          $(ELF) > $(TRACE) 2>&1 & \
	          SPIKE_PID=$$! ; \
	          sleep 2 ; \
	          echo "Stopping Spike (PID $$SPIKE_PID)..." ; \
	          kill -9 $$SPIKE_PID || true
	@echo "Parsing trace..."
	@python3.12 ./tools/parser.py > $(PUSHBK)
	@echo "Done: $(PUSHBK)"

#################################################
# injeta trace no DPI
#################################################
.PHONY: inject
inject: trace
	python3.12 ./tools/inject_trace.py

#################################################
# RUN (asm + hex + trace)
#################################################
.PHONY: run
run: asm hex trace inject

#################################################
# SIM UVM
#################################################
.PHONY: sim
sim: $(ELF)
	$(XRUN) $(XRUN_FLAGS) \
	-f $(FILELIST) \
	$(DEFPARAM) \
	-top riscv_tb_top \
	+UVM_TESTNAME=smoke_test +COVNOME=$(TESTE) \
	+UVM_NO_RELNOTES \
	+elf=$(ELF) \
	+prog_end=$$($(OBJDUMP) -d $(ELF) | awk '/^[[:space:]]*[0-9a-f]+:/ {a=$$1} END {sub(":", "", a); print a}') \
	-l sim.log

#################################################
# GUI
#################################################
.PHONY: gui
gui: $(ELF)
	$(XRUN) $(XRUN_FLAGS) \
	-f $(FILELIST) \
	$(DEFPARAM) \
	-top riscv_tb_top \
	-gui \
	+UVM_TESTNAME=smoke_test +COVNOME=$(TESTE) \
	+UVM_NO_RELNOTES \
	+elf=$(ELF) \
	+prog_end=$$($(OBJDUMP) -d $(ELF) | awk '/^[[:space:]]*[0-9a-f]+:/ {a=$$1} END {sub(":", "", a); print a}') \
	-l sim.log \
	-input "@database -open waves -into waves.shm -default; probe -create -all -depth all; run"

#################################################
# FULL FLOW
#################################################
.PHONY: full
full: run sim

#################################################
# CLEAN
#################################################
#################################################
# PROGRAMAS ALEATÓRIOS E COBERTURA (v5)
#################################################
SEMENTE ?= 1
N       ?= 300
PERFIL  ?=
SEMENTES ?= 1 2 3 4 5
.PHONY: aleatorio regressao cobertura
aleatorio:
	python3 tools/gera_programa.py --semente $(SEMENTE) --n $(N) --mem $(MEM) $(if $(PERFIL),--perfil $(PERFIL)) -o $(ASM_DIR)/aleatorio_$(SEMENTE).asm
	rm -f $(OBJ) $(ELF)
	$(MAKE) full SRC=$(ASM_DIR)/aleatorio_$(SEMENTE).asm MEM=$(MEM) TESTE=aleatorio_$(SEMENTE)
	cp sim.log sim_aleatorio_$(SEMENTE).log

regressao:
	@for s in $(SEMENTES); do $(MAKE) --no-print-directory aleatorio SEMENTE=$$s N=$(N) MEM=$(MEM) PERFIL=$(PERFIL) > regr_$$s.out 2>&1; \
	  echo "semente $$s: $$(grep -h '\[SUM\]' sim_aleatorio_$$s.log | head -1 | sed 's/.*\[SUM\]//') $$(grep -h '^UVM_ERROR :' sim_aleatorio_$$s.log)"; done
	$(MAKE) --no-print-directory cobertura

cobertura:
	python3 tools/junta_cobertura.py

.PHONY: clean
clean:
	rm -rf xrun.history
	rm -rf xcelium.d
	rm -rf INCA_libs
	rm -rf worklib
	rm -f *.log *.key *.shm *.vcd *.vpd
	rm -f $(ASM_DIR)/*.elf
	rm -f $(ASM_DIR)/*.o
	rm -f $(ASM_DIR)/*.hex
	rm -f $(ASM_DIR)/*.log $(ASM_DIR)/aleatorio_*.asm
	rm -f sim_aleatorio_*.log regr_*.out cobertura.log
	rm -r -f cov_work
