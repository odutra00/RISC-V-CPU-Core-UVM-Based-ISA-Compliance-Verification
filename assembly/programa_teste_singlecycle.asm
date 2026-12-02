# programa_teste.s: teste do conjunto mínimo do RISC-V single cycle
# (add, sub, and, or, slt, addi, lw, sw, bne e lui). Ao final, a memória de dados
# deve conter: mem[0] = 55, mem[1] = 40, mem[2] = 7, mem[3] = 63,
# mem[4] = 1, mem[5] = 0, mem[6] = 0 e mem[7] = 1.
        lui  x12, 0x80001     # x12 = 0x80001000, base dos dados (mem[0])
        addi x1, x0, 10       # x1 = 10 (contador)
        addi x2, x0, 0        # x2 = 0 (soma)
laco:   add  x2, x2, x1       # soma = soma + contador
        addi x1, x1, -1       # contador = contador - 1
        bne  x1, x0, laco     # repete enquanto contador != 0
        sw   x2, 0(x12)       # mem[0] = 55 (10 + 9 + ... + 1)
        lw   x3, 0(x12)       # x3 = 55, lido de volta da memória
        addi x4, x0, 15       # x4 = 15
        sub  x5, x3, x4       # x5 = 55 - 15 = 40
        and  x6, x3, x4       # x6 = 55 & 15 = 7
        or   x7, x3, x4       # x7 = 55 | 15 = 63
        slt  x8, x4, x3       # x8 = (15 < 55) = 1
        slt  x9, x3, x4       # x9 = (55 < 15) = 0
        addi x10, x0, -3      # x10 = -3
        slt  x11, x10, x0     # x11 = (-3 < 0) = 1 (comparação com sinal)
        addi x0, x0, 5        # a escrita em x0 é ignorada
        sw   x5, 4(x12)       # mem[1] = 40
        sw   x6, 8(x12)       # mem[2] = 7
        sw   x7, 12(x12)      # mem[3] = 63
        sw   x8, 16(x12)      # mem[4] = 1
        sw   x9, 20(x12)      # mem[5] = 0
        sw   x0, 24(x12)      # mem[6] = 0 (x0 continua em zero)
        sw   x11, 28(x12)     # mem[7] = 1
fim:    bne  x8, x0, fim      # laço infinito: fim do programa
