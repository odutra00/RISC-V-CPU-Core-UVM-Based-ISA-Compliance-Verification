# Teste do IP_RISCV v2, memória de dados byte. Gerado por gera.py (NOPs automáticos: sim).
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
    lui  t2, 0x80000         # t2 = base da RAM
    addi t0, x0, 5
    addi t1, x0, -3
    nop                   # data hazard
    nop                   # data hazard
    add  t3, t0, t1          # 2
    sub  t4, t0, t1          # 8
    and  t5, t0, t1          # 5
    or   t6, t0, t1          # -3
    slt  a0, t1, t0          # 1
    slti a1, t0, 10          # 1
    ori  a2, t0, 0x30        # 0x35
    andi a3, t1, 0xff        # 0xFD
    lui  a4, 0x12345
    nop                   # data hazard
    nop                   # data hazard
    addi a4, a4, 0x678       # 0x12345678
    nop                   # data hazard
    nop                   # data hazard
    sw   a4, 0(t2)
    sw   t4, 4(t2)
    sw   t6, 8(t2)
    lw   a5, 0(t2)           # 0x12345678
    lw   a6, 4(t2)           # 8
    lw   a7, 8(t2)           # -3
    nop                   # data hazard
    add  s2, a5, a6
    nop                   # data hazard
    nop                   # data hazard
    add  s3, s2, a7
    nop                   # data hazard
    nop                   # data hazard
    sw   s3, 12(t2)
    lw   s4, 12(t2)
    nop                   # data hazard
    nop                   # data hazard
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
    nop                   # data hazard
    nop                   # data hazard
    addi t3, t3, 1           # 0x8001
    nop                   # data hazard
    nop                   # data hazard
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
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    sb   t0, 0(t1)
    addi t1, t1, 1
    addi t0, t0, -1
    nop                   # data hazard
    nop                   # data hazard
    bne  t0, x0, laco1
    addi t1, t2, 32
    addi t0, x0, 4
laco2:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    lb   t3, 0(t1)
    nop                   # data hazard
    nop                   # data hazard
    add  s0, s0, t3          # 10
    addi t1, t1, 1
    addi t0, t0, -1
    nop                   # data hazard
    nop                   # data hazard
    blt  x0, t0, laco2
    addi a0, x0, -1
    addi a1, x0, 1
    nop                   # data hazard
    nop                   # data hazard
    beq  a0, a1, erro        # não toma
    bge  a0, a1, erro        # não toma (-1 < 1)
    bltu a0, a1, erro        # não toma (0xFFFFFFFF > 1)
    blt  a0, a1, ok1         # toma
    addi s1, x0, 111         # pulada
ok1:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    addi s1, x0, 1
    bgeu a0, a1, ok2         # toma
    addi s1, x0, 222         # pulada
ok2:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    addi s1, s1, 1           # 2
    bge  a1, a1, ok3         # toma (igual)
    addi s1, x0, 333
ok3:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    addi s1, s1, 1           # 3
    jal  x0, cont
erro:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    addi s1, x0, -1          # não deve executar
cont:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    jal  ra, sub1            # chamada
    add  s0, t5, t6          # depois do retorno: 123 + 124
    jal  x0, pula            # salto para frente
    addi s1, x0, 99          # pulada
pula:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    addi s1, s0, 1
fim:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    jal  x0, fim             # fim do teste
sub1:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    addi t5, x0, 123
    nop                   # data hazard
    nop                   # data hazard
    addi t6, t5, 1
    jalr x0, 0(ra)           # retorno
