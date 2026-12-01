# program_mem_lh_sh_lw.asm — teste da memória de dados endereçável por byte (memTopo32LittleEndian)
# Exercita SW, SH, SB e LW, LH, LHU, LB, LBU em todos os offsets alinhados, com e sem extensão de sinal,
# little-endian, escrita parcial sobre palavra já escrita e dependências load-use e store-data.
# O scoreboard compara cada instrução que escreve rd: cada load verifica o que os stores gravaram.
#
# Cuidados com o DUT:
#  - a memória de dados do DUT só enxerga addr[5:0] (16 palavras = 64 bytes): a área de teste é um
#    bloco de 64 bytes alinhado (.align 6), então os offsets 0..63 do DUT e do Spike coincidem;
#  - a memória de dados não é inicializada pelo .hex (INIT_FILE_RAM não chega ao memTopo):
#    só se lê o que foi escrito antes;
#  - só acessos alinhados (o Spike gera exceção em acesso desalinhado).

.section .data
.align 6
ram:
    .space 64

.align 8
.global tohost
.global fromhost
tohost:   .dword 0
fromhost: .dword 0

.section .text
.global start

start:
    lui  t2, %hi(ram)
    addi t2, t2, %lo(ram)      # t2 = &ram (base, alinhada em 64 bytes)

# -------------------------------------------------------------
# 1) SW + LW/LH/LHU/LB/LBU com bytes negativos (bit 7 = 1)
#    palavra 0 = 0xDDCCBBAA -> bytes AA BB CC DD (little-endian)
# -------------------------------------------------------------
    li   t0, 0xDDCCBBAA
    sw   t0, 0(t2)             # store-data dependente da instrução anterior (forwarding)
    lw   a0, 0(t2)             # a0 = 0xDDCCBBAA
    lh   a1, 0(t2)             # a1 = 0xFFFFBBAA
    lh   a2, 2(t2)             # a2 = 0xFFFFDDCC
    lhu  a3, 0(t2)             # a3 = 0x0000BBAA
    lhu  a4, 2(t2)             # a4 = 0x0000DDCC
    lb   a5, 0(t2)             # a5 = 0xFFFFFFAA
    lb   a6, 1(t2)             # a6 = 0xFFFFFFBB
    lb   a7, 2(t2)             # a7 = 0xFFFFFFCC
    lb   s2, 3(t2)             # s2 = 0xFFFFFFDD
    lbu  s3, 0(t2)             # s3 = 0x000000AA
    lbu  s4, 1(t2)             # s4 = 0x000000BB
    lbu  s5, 2(t2)             # s5 = 0x000000CC
    lbu  s6, 3(t2)             # s6 = 0x000000DD

# -------------------------------------------------------------
# 2) SW + loads com bytes positivos (extensão de sinal não muda nada)
#    palavra 1 = 0x12345678
# -------------------------------------------------------------
    li   t0, 0x12345678
    sw   t0, 4(t2)
    lw   a0, 4(t2)             # 0x12345678
    lh   a1, 4(t2)             # 0x00005678
    lh   a2, 6(t2)             # 0x00001234
    lb   a3, 5(t2)             # 0x00000056
    lb   a4, 7(t2)             # 0x00000012

# -------------------------------------------------------------
# 3) SH nos dois offsets alinhados de uma palavra
#    palavra 2 = 0x8001_7FFF
# -------------------------------------------------------------
    li   t0, 0x7FFF
    sh   t0, 8(t2)             # meia palavra inferior
    li   t1, 0x8001
    sh   t1, 10(t2)            # meia palavra superior
    lw   a0, 8(t2)             # 0x80017FFF
    lh   a1, 8(t2)             # 0x00007FFF
    lh   a2, 10(t2)            # 0xFFFF8001
    lhu  a3, 10(t2)            # 0x00008001
    lb   a4, 11(t2)            # 0xFFFFFF80

# -------------------------------------------------------------
# 4) Escrita parcial sobre palavra já escrita (os outros bytes se mantêm)
#    palavra 3: SW 0xFFFFFFFF; SB 0x00 no byte 1; SH 0x1234 na metade superior
#    -> 0x123400FF
# -------------------------------------------------------------
    li   t0, -1
    sw   t0, 12(t2)
    sb   x0, 13(t2)
    li   t1, 0x1234
    sh   t1, 14(t2)
    lw   a0, 12(t2)            # 0x123400FF
    lbu  a1, 12(t2)            # 0x000000FF
    lbu  a2, 13(t2)            # 0x00000000
    lhu  a3, 14(t2)            # 0x00001234

# -------------------------------------------------------------
# 5) SB nos quatro offsets, montando uma palavra byte a byte
#    palavra 4 = 0x44332211
# -------------------------------------------------------------
    li   t0, 0x11
    sb   t0, 16(t2)
    li   t0, 0x22
    sb   t0, 17(t2)
    li   t0, 0x33
    sb   t0, 18(t2)
    li   t0, 0x44
    sb   t0, 19(t2)
    lw   a0, 16(t2)            # 0x44332211
    lhu  a1, 18(t2)            # 0x00004433

# -------------------------------------------------------------
# 6) Load-use: o valor carregado é usado na instrução seguinte
# -------------------------------------------------------------
    lw   t3, 0(t2)             # 0xDDCCBBAA
    add  t4, t3, t3            # usa t3 logo em seguida
    lh   t5, 8(t2)             # 0x00007FFF
    addi t6, t5, 1             # 0x00008000
    lbu  t3, 16(t2)            # 0x11
    sw   t3, 20(t2)            # store-data vindo de um load (palavra 5 = 0x00000011)
    lw   a0, 20(t2)            # 0x00000011

# -------------------------------------------------------------
# 7) Endereço calculado na instrução anterior (forwarding no rs1)
#    e store seguido de load no mesmo endereço
# -------------------------------------------------------------
    addi t1, t2, 24            # t1 = &ram + 24 (palavra 6)
    li   t0, 0xCAFEBABE
    sw   t0, 0(t1)
    lw   a1, 0(t1)             # 0xCAFEBABE
    sh   x0, 2(t1)             # zera a metade superior
    lw   a2, 0(t1)             # 0x0000BABE
    lb   a3, 1(t1)             # 0xFFFFFFBA

# -------------------------------------------------------------
# 8) Última palavra do bloco (offset 60): limite do endereço da memória do DUT
# -------------------------------------------------------------
    li   t0, 0x80000001
    sw   t0, 60(t2)
    lw   a0, 60(t2)            # 0x80000001
    lb   a1, 63(t2)            # 0xFFFFFF80
    lhu  a2, 60(t2)            # 0x00000001

shutdown:
    j    shutdown              # o Spike fica preso aqui (fim do teste)
