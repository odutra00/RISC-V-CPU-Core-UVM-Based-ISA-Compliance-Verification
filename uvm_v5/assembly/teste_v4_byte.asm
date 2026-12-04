# Teste do IP_RISCV v4 (RV32IF), memória de dados byte. Gerado por gera.py (NOPs automáticos: não).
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
    # Habilita a FPU no Spike (mstatus.FS = Initial). O IP_RISCV não tem CSRs: decodifica
    # o csrs como instrução sem efeito (não escreve em registrador nem na memória).
    lui  t0, 0x2
    csrs mstatus, t0
    lui  t2, 0x80000         # t2 = base da RAM
    addi t0, x0, 5
    addi t1, x0, -3
    add  t3, t0, t1          # 2
    sub  t4, t0, t1          # 8
    and  t5, t0, t1          # 5
    or   t6, t0, t1          # -3
    slt  a0, t1, t0          # 1
    slti a1, t0, 10          # 1
    ori  a2, t0, 0x30        # 0x35
    andi a3, t1, 0xff        # 0xFD
    lui  a4, 0x12345
    addi a4, a4, 0x678       # 0x12345678
    sw   a4, 0(t2)
    sw   t4, 4(t2)
    sw   t6, 8(t2)
    lw   a5, 0(t2)           # 0x12345678
    lw   a6, 4(t2)           # 8
    lw   a7, 8(t2)           # -3
    add  s2, a5, a6
    add  s3, s2, a7
    sw   s3, 12(t2)
    lw   s4, 12(t2)
    sub  s5, s4, a5          # 5
    sb   t0, 16(t2)
    sb   t1, 17(t2)
    sh   a2, 18(t2)
    lw   s6, 16(t2)          # 0x0035FD05
    lb   s7, 17(t2)          # -3
    lbu  s8, 17(t2)          # 0xFD
    lh   s9, 18(t2)          # 0x35
    lhu  s10, 16(t2)         # 0xFD05
    lh   s11, 16(t2)         # 0xFFFFFD05
    sw   x0, 20(t2)          # palavra 5 inteira definida antes das escritas parciais
    lui  t3, 0x8
    addi t3, t3, 1           # 0x8001
    sh   t3, 22(t2)
    lh   t4, 22(t2)          # 0xFFFF8001
    lhu  t5, 22(t2)          # 0x00008001
    lb   t6, 23(t2)          # 0xFFFFFF80
    sb   x0, 21(t2)
    lw   a0, 20(t2)          # 0x80010000
    addi t0, x0, 4           # i = 4
    addi s0, x0, 0           # acumulador
    addi t1, t2, 32          # ponteiro
laco1:
    sb   t0, 0(t1)
    addi t1, t1, 1
    addi t0, t0, -1
    bne  t0, x0, laco1
    addi t1, t2, 32
    addi t0, x0, 4
laco2:
    lb   t3, 0(t1)
    add  s0, s0, t3          # 10
    addi t1, t1, 1
    addi t0, t0, -1
    blt  x0, t0, laco2
    addi a0, x0, -1
    addi a1, x0, 1
    beq  a0, a1, erro        # não toma
    bge  a0, a1, erro        # não toma (-1 < 1)
    bltu a0, a1, erro        # não toma (0xFFFFFFFF > 1)
    blt  a0, a1, ok1         # toma
    addi s1, x0, 111         # pulada
ok1:
    addi s1, x0, 1
    bgeu a0, a1, ok2         # toma
    addi s1, x0, 222         # pulada
ok2:
    addi s1, s1, 1           # 2
    bge  a1, a1, ok3         # toma (igual)
    addi s1, x0, 333
ok3:
    addi s1, s1, 1           # 3
    jal  x0, cont
erro:
    addi s1, x0, -1          # não deve executar
cont:
    jal  ra, sub1            # chamada
    add  s0, t5, t6          # depois do retorno: 123 + 124
    jal  x0, pula            # salto para frente
    addi s1, x0, 99          # pulada
pula:
    addi s1, s0, 1
    # ---------------- RV32F (v4) ----------------
    lui     t0, 0x3fc00      # 1.5
    fmv.w.x f1, t0           # F <- X: forwarding X para o operando A da FPU
    lui     t1, 0x40200      # 2.5
    fmv.w.x f2, t1
    fadd.s  f3, f1, f2       # 4.0: forwarding F do EX/MEM e do WB
    fsub.s  f4, f1, f2       # -1.0
    fmul.s  f5, f3, f4       # -4.0
    fmin.s  f6, f3, f4       # -1.0
    fmax.s  f7, f3, f4       # 4.0
    feq.s   a0, f3, f7       # 1 (X <- F)
    flt.s   a1, f4, f1       # 1
    fle.s   a2, f3, f4       # 0
    addi    a3, a0, 10       # 11: forwarding X do resultado da FPU
    fsw     f5, 48(t2)       # store F: forwarding no dado
    lw      a4, 48(t2)       # 0xC0800000
    flw     f8, 48(t2)       # load F
    fadd.s  f9, f8, f8       # -8.0: load-use no F
    fsw     f9, 52(t2)
    flw     f0, 52(t2)       # f0 é um registrador comum
    fmv.x.w a5, f0           # 0xC1000000
    addi    t3, x0, -7
    fcvt.s.w f10, t3         # -7.0
    fcvt.w.s a6, f10         # -7
    fcvt.w.s a7, f2          # 2 (2,5 arredonda ao par)
    fneg.s  f11, f1          # -1.5 (fsgnjn.s f11, f1, f1)
    fmv.s   f12, f11         # -1.5 (fsgnj.s)
    fadd.s  f12, f12, f1     # +0.0
    lui     t5, 0x7f800      # +infinito
    fmv.w.x f13, t5
    fsub.s  f14, f13, f13    # NaN canônico 0x7FC00000
    fcvt.w.s s6, f13         # saturação: 0x7FFFFFFF
    feq.s   s7, f14, f14     # 0 (NaN)
    lui     t0, 0x12         # Q16.16 de 1,1 (72090 = 0x1199A)
    addi    t0, t0, -0x666   # 0x12000 - 0x666 = 0x1199A
    fcvt.s.w f15, t0
    lui     t1, 0x37800      # 2^-16
    fmv.w.x f16, t1
    fmul.s  f17, f15, f16    # 1,1000061 (72090 / 65536)
    fcvt.w.s s8, f17         # 1
    bne     a0, x0, okf      # desvio com operando vindo da FPU (feq)
    addi    s9, x0, 444      # pulada
okf:
    jal     x0, okf2
    fadd.s  f1, f1, f1       # descartada pelo flush do JAL (não pode escrever no F)
okf2:
    fadd.s  f18, f1, f17     # 2,6000061 (f1 continua 1,5)
    fsw     f18, 56(t2)
    lw      s10, 56(t2)
    # ---------------- AUIPC (v4) ----------------
    auipc   a0, 0            # PC (o parser desconta a base 0x80000000 do Spike)
    auipc   a1, 0x1          # PC + 0x1000
    sub     a2, a1, a0       # 0x1004: forwarding dos dois auipc (EX/MEM e WB)
fim:
    jal  x0, fim             # fim do teste
sub1:
    addi t5, x0, 123
    addi t6, t5, 1
    jalr x0, 0(ra)           # retorno
