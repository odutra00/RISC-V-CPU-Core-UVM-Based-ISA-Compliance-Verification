# Teste do IP_RISCV v1.2, memória de dados palavra. Gerado por gera.py (NOPs automáticos: sim).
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
    jal  ra, sub1            # chamada
    nop                   # sem flush: instrução buscada depois do JAL
    add  s0, t5, t6          # depois do retorno: 123 + 124
    jal  x0, pula            # salto para frente
    nop                   # sem flush: instrução buscada depois do JAL
    addi s1, x0, 99          # pulada
pula:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    addi s1, s0, 1
fim:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    jal  x0, fim             # fim do teste
    nop                   # sem flush: instrução buscada depois do JAL
sub1:
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    nop                   # alvo de desvio/salto: distância dos registradores escritos antes
    addi t5, x0, 123
    nop                   # data hazard
    nop                   # data hazard
    addi t6, t5, 1
    jalr x0, 0(ra)           # retorno
    nop                   # sem flush: instruções buscadas depois do JALR
    nop                   # sem flush: instruções buscadas depois do JALR
