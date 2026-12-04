// cobertura_core.sv -- cobertura funcional do core (IP_RISCV v5), amostrada por dentro do processador (caixa-branca).
// Instanciado no riscv_tb_top com os sinais do u_core (caminhos hierárquicos; nenhum pino novo no core).
// Grupos:
//   cg_instr : instrução que entra no EX (decodificada no ID e não descartada por flush): mnemônico, rd, rs1, rs2,
//              com cruzamentos do mnemônico com o banco do destino;
//   cg_ctrl  : sinais de controle gerados no ID (ALUControl, ImmSrc, ResultSrc, ALUSrc, escritas, operação da FPU);
//   cg_fluxo : desvios tomados e não tomados por tipo, flush do JAL e do JALR;
//   cg_fwd   : seletores do forwarding de 5 entradas nos operandos A e B, por classe (X ou F) do registrador fonte.
module cobertura_core (
  input logic        clk,
  input logic        rst,
  input logic [31:0] inst_ID,
  input logic        flushBranch, flushJALR, flushJAL,
  input logic        regFileWE_ID, regFileWEF_ID, memWE_ID, ALUSrc_ID, branchOpFlag_ID,
  input logic [2:0]  ALUControl_ID, ImmSrc_ID,
  input logic [1:0]  ResultSrc_ID,
  input logic [4:0]  FPUSel_ID,
  input logic        branchOpFlag_EX, takeBranch,
  input logic [2:0]  funct3_EX,
  input logic [2:0]  operand_a_sel, operand_b_sel,
  input logic        rsAF_EX, rsBF_EX
);
  // mnemônicos das instruções implementadas
  typedef enum int {
    I_INVALIDA, I_ADD, I_SUB, I_AND, I_OR, I_SLT, I_ADDI, I_SLTI, I_ORI, I_ANDI, I_LUI, I_AUIPC,
    I_LB, I_LH, I_LW, I_LBU, I_LHU, I_SB, I_SH, I_SW,
    I_BEQ, I_BNE, I_BLT, I_BGE, I_BLTU, I_BGEU, I_JAL, I_JALR,
    I_FLW, I_FSW, I_FADD, I_FSUB, I_FMUL, I_FMIN, I_FMAX, I_FSGNJ, I_FSGNJN, I_FEQ, I_FLT, I_FLE,
    I_FMVXW, I_FMVWX, I_FCVTWS, I_FCVTSW, I_CSR
  } mnem_t;

  function automatic mnem_t decodifica(logic [31:0] i);
    logic [6:0] op = i[6:0]; logic [2:0] f3 = i[14:12]; logic [6:0] f7 = i[31:25];
    case (op)
      7'b0110011: case (f3) 3'b000: return f7[5] ? I_SUB : I_ADD; 3'b010: return I_SLT;
                            3'b110: return I_OR; 3'b111: return I_AND; default: return I_INVALIDA; endcase
      7'b0010011: case (f3) 3'b000: return I_ADDI; 3'b010: return I_SLTI; 3'b110: return I_ORI;
                            3'b111: return I_ANDI; default: return I_INVALIDA; endcase
      7'b0110111: return I_LUI;
      7'b0010111: return I_AUIPC;
      7'b0000011: case (f3) 3'b000: return I_LB; 3'b001: return I_LH; 3'b010: return I_LW;
                            3'b100: return I_LBU; 3'b101: return I_LHU; default: return I_INVALIDA; endcase
      7'b0100011: case (f3) 3'b000: return I_SB; 3'b001: return I_SH; 3'b010: return I_SW;
                            default: return I_INVALIDA; endcase
      7'b1100011: case (f3) 3'b000: return I_BEQ; 3'b001: return I_BNE; 3'b100: return I_BLT;
                            3'b101: return I_BGE; 3'b110: return I_BLTU; 3'b111: return I_BGEU;
                            default: return I_INVALIDA; endcase
      7'b1101111: return I_JAL;
      7'b1100111: return I_JALR;
      7'b0000111: return I_FLW;
      7'b0100111: return I_FSW;
      7'b1110011: return I_CSR;
      7'b1010011: case (f7)
                    7'b0000000: return I_FADD; 7'b0000100: return I_FSUB; 7'b0001000: return I_FMUL;
                    7'b0010100: return f3 == 3'b000 ? I_FMIN : I_FMAX;
                    7'b0010000: return f3 == 3'b000 ? I_FSGNJ : I_FSGNJN;
                    7'b1010000: case (f3) 3'b010: return I_FEQ; 3'b001: return I_FLT; 3'b000: return I_FLE;
                                          default: return I_INVALIDA; endcase
                    7'b1110000: return I_FMVXW; 7'b1111000: return I_FMVWX;
                    7'b1100000: return I_FCVTWS; 7'b1101000: return I_FCVTSW;
                    default: return I_INVALIDA;
                  endcase
      default: return I_INVALIDA;
    endcase
  endfunction

  mnem_t m;
  logic  valida;                 // instrução real no ID que segue para o EX (não é bolha nem caminho errado)
  assign m      = decodifica(inst_ID);
  assign valida = !rst && inst_ID != 32'b0 && !(flushBranch || flushJALR);

  covergroup cg_instr @(posedge clk iff valida);
    option.per_instance = 1;
    cp_mnem : coverpoint m { ignore_bins inv = {I_INVALIDA}; }
    cp_rd   : coverpoint inst_ID[11:7]  iff (regFileWE_ID || regFileWEF_ID);
    cp_rs1  : coverpoint inst_ID[19:15] iff (inst_ID[6:0] != 7'b0110111 && inst_ID[6:0] != 7'b0010111
                                             && inst_ID[6:0] != 7'b1101111);
    cp_rs2  : coverpoint inst_ID[24:20] iff (inst_ID[6:0] inside {7'b0110011, 7'b0100011, 7'b1100011,
                                                                  7'b0100111, 7'b1010011});
    cp_bdst : coverpoint {regFileWEF_ID, regFileWE_ID} { bins nenhum = {2'b00}; bins x = {2'b01}; bins f = {2'b10}; }
  endgroup

  covergroup cg_ctrl @(posedge clk iff valida);
    option.per_instance = 1;
    cp_alu    : coverpoint ALUControl_ID { bins soma = {3'b000}; bins sub = {3'b001}; bins e = {3'b010};
                                           bins ou = {3'b011}; bins slt = {3'b101}; bins passaB = {3'b110}; }
    cp_imm    : coverpoint ImmSrc_ID     { bins I = {3'b000}; bins S = {3'b001}; bins B = {3'b010};
                                           bins J = {3'b011}; bins U = {3'b100}; }
    cp_result : coverpoint ResultSrc_ID  { bins alu = {2'b00}; bins mem = {2'b01}; bins pc4 = {2'b10}; bins imm = {2'b11}; }
    cp_alusrc : coverpoint ALUSrc_ID;
    cp_memwe  : coverpoint memWE_ID;
    cp_xwe    : coverpoint regFileWE_ID;
    cp_fwe    : coverpoint regFileWEF_ID;
    cp_fpu    : coverpoint FPUSel_ID iff (inst_ID[6:0] == 7'b1010011)
                  { bins op[] = {0, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15}; }
  endgroup

  covergroup cg_fluxo @(posedge clk iff !rst);
    option.per_instance = 1;
    cp_branch : coverpoint {funct3_EX, takeBranch} iff (branchOpFlag_EX) {
                  bins beq_nt = {4'b0000}; bins beq_t = {4'b0001}; bins bne_nt = {4'b0010}; bins bne_t = {4'b0011};
                  bins blt_nt = {4'b1000}; bins blt_t = {4'b1001}; bins bge_nt = {4'b1010}; bins bge_t = {4'b1011};
                  bins bltu_nt = {4'b1100}; bins bltu_t = {4'b1101}; bins bgeu_nt = {4'b1110}; bins bgeu_t = {4'b1111}; }
    cp_fjal   : coverpoint flushJAL  { bins sim = {1}; }
    cp_fjalr  : coverpoint flushJALR { bins sim = {1}; }
  endgroup

  covergroup cg_fwd @(posedge clk iff !rst);
    option.per_instance = 1;
    // 000: register file; 001: WB; 010: ALU no EX/MEM; 011: dado lido da memória; 100: PC + 4 no EX/MEM
    cp_a  : coverpoint operand_a_sel { bins s[] = {[0:4]}; }
    cp_b  : coverpoint operand_b_sel { bins s[] = {[0:4]}; }
    cp_af : coverpoint rsAF_EX;
    cp_bf : coverpoint rsBF_EX;
    x_a   : cross cp_a, cp_af { ignore_bins pc_f = binsof(cp_a) intersect {4} && binsof(cp_af) intersect {1}; }
    x_b   : cross cp_b, cp_bf { ignore_bins pc_f = binsof(cp_b) intersect {4} && binsof(cp_bf) intersect {1}; }
  endgroup

  cg_instr ci = new();
  cg_ctrl  cc = new();
  cg_fluxo cf = new();
  cg_fwd   cw = new();

  // ---------------------------------------------------------------------------------------------------------------
  // Contagem de bins em texto (cobertura_<teste>.txt), para juntar várias execuções sem ferramenta proprietária
  // (tools/junta_cobertura.py). Os bins são os mesmos dos covergroups acima.
  // ---------------------------------------------------------------------------------------------------------------
  int unsigned cnt[string];
  string arq, nome_arq;
  function automatic void bin_(string k); if (!cnt.exists(k)) cnt[k] = 0; endfunction
  function automatic void hit(string k);  cnt[k] = cnt.exists(k) ? cnt[k] + 1 : 1; endfunction
  string nome_alu[int]   = '{0:"soma", 1:"sub", 2:"e", 3:"ou", 5:"slt", 6:"passaB"};
  string nome_imm[int]   = '{0:"I", 1:"S", 2:"B", 3:"J", 4:"U"};
  string nome_res[int]   = '{0:"alu", 1:"mem", 2:"pc4", 3:"imm"};
  string nome_br[int]    = '{0:"beq", 1:"bne", 4:"blt", 5:"bge", 6:"bltu", 7:"bgeu"};
  int    fpu_ops[$]      = '{0, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15};
  initial begin
    mnem_t mm;
    mm = mm.first(); mm = mm.next();               // pula I_INVALIDA
    do begin bin_({"instr.mnem.", mm.name()}); mm = mm.next(); end while (mm != mm.first());
    for (int r = 0; r < 32; r++) begin bin_($sformatf("instr.rd.x%0d", r)); bin_($sformatf("instr.rs1.x%0d", r));
                                        bin_($sformatf("instr.rs2.x%0d", r)); end
    foreach (nome_alu[k]) bin_({"ctrl.alu.", nome_alu[k]});
    foreach (nome_imm[k]) bin_({"ctrl.imm.", nome_imm[k]});
    foreach (nome_res[k]) bin_({"ctrl.result.", nome_res[k]});
    foreach (fpu_ops[k])  bin_($sformatf("ctrl.fpu.%0d", fpu_ops[k]));
    foreach (nome_br[k]) begin bin_({"fluxo.branch.", nome_br[k], "_tomado"}); bin_({"fluxo.branch.", nome_br[k], "_nao"}); end
    bin_("fluxo.flush.jal"); bin_("fluxo.flush.jalr");
    for (int k = 0; k <= 4; k++) begin
      bin_($sformatf("fwd.a.%0d.x", k)); bin_($sformatf("fwd.b.%0d.x", k));
      if (k != 4) begin bin_($sformatf("fwd.a.%0d.f", k)); bin_($sformatf("fwd.b.%0d.f", k)); end
    end
    if (!$value$plusargs("COVNOME=%s", arq)) arq = "teste";
    nome_arq = $sformatf("cobertura_%s.txt", arq);
    $display("COBERTURA arquivo: %s", nome_arq);
  end
  always @(posedge clk) begin
    if (valida && m != I_INVALIDA) begin
      hit({"instr.mnem.", m.name()});
      if (regFileWE_ID || regFileWEF_ID) hit($sformatf("instr.rd.x%0d", inst_ID[11:7]));
      if (!(inst_ID[6:0] inside {7'b0110111, 7'b0010111, 7'b1101111})) hit($sformatf("instr.rs1.x%0d", inst_ID[19:15]));
      if (inst_ID[6:0] inside {7'b0110011, 7'b0100011, 7'b1100011, 7'b0100111, 7'b1010011})
        hit($sformatf("instr.rs2.x%0d", inst_ID[24:20]));
      if (nome_alu.exists(ALUControl_ID)) hit({"ctrl.alu.", nome_alu[ALUControl_ID]});
      if (nome_imm.exists(ImmSrc_ID))     hit({"ctrl.imm.", nome_imm[ImmSrc_ID]});
      hit({"ctrl.result.", nome_res[ResultSrc_ID]});
      if (inst_ID[6:0] == 7'b1010011) hit($sformatf("ctrl.fpu.%0d", FPUSel_ID));
    end
    if (!rst) begin
      if (branchOpFlag_EX && nome_br.exists(funct3_EX)) hit({"fluxo.branch.", nome_br[funct3_EX], takeBranch ? "_tomado" : "_nao"});
      if (flushJAL)  hit("fluxo.flush.jal");
      if (flushJALR) hit("fluxo.flush.jalr");
      if (operand_a_sel <= 4) hit($sformatf("fwd.a.%0d.%s", operand_a_sel, rsAF_EX ? "f" : "x"));
      if (operand_b_sel <= 4) hit($sformatf("fwd.b.%0d.%s", operand_b_sel, rsBF_EX ? "f" : "x"));
    end
  end
  final begin
    int fd;
    fd = $fopen(nome_arq, "w");
    foreach (cnt[k]) $fdisplay(fd, "%s %0d", k, cnt[k]);
    $fclose(fd);
    $display("COBERTURA cg_instr=%0.1f%% cg_ctrl=%0.1f%% cg_fluxo=%0.1f%% cg_fwd=%0.1f%%",
             ci.get_inst_coverage(), cc.get_inst_coverage(), cf.get_inst_coverage(), cw.get_inst_coverage());
  end
endmodule
