// cpu_wrapper.sv: adaptação do RISC-V single cycle (atividade do tópico single cycle,
// Capítulo 7 do livro) ao ambiente UVM. Não faz parte da microarquitetura: só expõe,
// por referência hierárquica (DUT.sinal), o que a interface de commit precisa.
//! Num single cycle, a instrução inteira (busca, decodificação, execução, memória e
//! escrita) acontece no mesmo ciclo: PC, instrução, registrador de destino e o dado
//! escrito estão todos disponíveis ao mesmo tempo, antes da borda de subida que grava
//! o register file. Por isso não há pipeline auxiliar, ao contrário do wrapper do pipeline.
//! register-write commit: commit = escrita num registrador diferente de x0.
module cpu_wrapper #(
    parameter PROGRAMA         = "assembly/main_text.hex",  //! gerado pelo make (objdump do main.elf)
    parameter BYTE_ADDRESSABLE = 0   //! não usado: o Makefile do ambiente passa este parâmetro (MEM=byte|word)
)(
    input  logic clk,
    input  logic rst_n,      //! reset ativo em 0 (padrão do ambiente UVM)
    commit_if.drv cmt        //! interface de commit do ambiente UVM
);

    //------------------------------------------------------------------
    // DUT: topo do single cycle (cpu.v), sem alteração
    //------------------------------------------------------------------
    cpu #(.PROGRAMA(PROGRAMA)) DUT (
        .clk(clk),
        .rst(~rst_n)   //! cpu.v usa reset ativo alto
    );

    //------------------------------------------------------------------
    // adaptação para commit_if
    //------------------------------------------------------------------
    logic [4:0] rd;
    assign rd = DUT.INST[11:7];

    assign cmt.valid   = rst_n && DUT.RegWrite && (rd != 5'd0);
    assign cmt.pc      = {32'd0, DUT.PC};          //! interface pede 64 bits
    assign cmt.instr   = DUT.INST;
    assign cmt.rd_addr = {1'b0, rd};               //! 0..31: x0..x31
    assign cmt.rd_data = {32'd0, DUT.u_dp.W};      //! dado que será escrito no register file

    //! não usados nesta microarquitetura didática
    assign cmt.mem_we    = 1'b0;
    assign cmt.mem_addr  = 64'd0;
    assign cmt.mem_wdata = 64'd0;
    assign cmt.trap      = 1'b0;
    assign cmt.priv      = 2'd3;   //! Machine mode

endmodule
