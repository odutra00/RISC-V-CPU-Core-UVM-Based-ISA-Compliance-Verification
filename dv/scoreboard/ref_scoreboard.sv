`include "uvm_macros.svh"
`include "riscv_defs.svh"
import uvm_pkg::*;

class ref_scoreboard extends uvm_component;
  `uvm_component_utils(ref_scoreboard)

  `uvm_analysis_imp_decl(_dut)
  `uvm_analysis_imp_decl(_ref)

  uvm_analysis_imp_dut #(commit_s, ref_scoreboard) imp_dut;
  uvm_analysis_imp_ref #(commit_s, ref_scoreboard) imp_ref;

  commit_s dut_q[$];
  commit_s ref_q[$];

  int unsigned match_cnt, mismatch_cnt;
  int unsigned fora_cnt;      // commits do DUT fora da faixa do programa (ignorados)
  longint unsigned prog_end;  // fim do programa (relativo à base 0x80000000), de +prog_end=<último PC>
  bit tem_prog_end;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    imp_dut = new("imp_dut", this);
    imp_ref = new("imp_ref", this);
    // último PC do programa (absoluto, do objdump, passado pelo Makefile): os commits do DUT depois
    // dele são ignorados, como o parser.py faz com o trace do Spike (por exemplo, um processador sem
    // desvios, que passa do fim do programa e volta a executar a memória de instruções)
    tem_prog_end = $value$plusargs("prog_end=%h", prog_end);
    if (tem_prog_end) prog_end = prog_end - 64'h80000000 + 4;
  endfunction


  //------------------------------------------
  // recebe do DUT
  //------------------------------------------
  function void write_dut(commit_s tr);
    if (tem_prog_end && tr.pc >= prog_end) begin
      fora_cnt++;
      return;
    end
    dut_q.push_back(tr);
    //-> compare_event;
    //compare_queues();
  endfunction


  //------------------------------------------
  // recebe do REF (Spike)
  //------------------------------------------
  function void write_ref(commit_s tr);
    ref_q.push_back(tr);
    //-> compare_event;
    //compare_queues();
  endfunction




    task run_phase(uvm_phase phase);
      forever begin
        wait (dut_q.size() > 0 && ref_q.size() > 0);
        compare_queues();
      end
    endtask

  //------------------------------------------
  // compara
  //------------------------------------------
  task compare_queues();
    while (dut_q.size() > 0 && ref_q.size() > 0) begin
      commit_s a = dut_q.pop_front();
      commit_s b = ref_q.pop_front();

      if (a.valid != b.valid) begin
        `uvm_error("CMP",
          $sformatf("valid mismatch: dut=%0b ref=%0b",
          a.valid,b.valid))
        mismatch_cnt++;
      end
      else if (a.valid) begin
        bit ok = 1;

        ok &= (a.pc      == b.pc);
        ok &= (a.instr   == b.instr);
        ok &= (a.rd_addr == b.rd_addr);
        ok &= (a.rd_data == b.rd_data);
        ok &= (a.trap    == b.trap);

        if (!ok) begin
          `uvm_error("CMP",
            $sformatf(
            "Mismatch: PC %h/%h instr %h/%h rd %s%0d/%s%0d val %0d/%0d",
            a.pc,b.pc,
            a.instr,b.instr,
            (a.rd_addr >= 32) ? "f" : "x", a.rd_addr % 32,
            (b.rd_addr >= 32) ? "f" : "x", b.rd_addr % 32,
            a.rd_data,b.rd_data))
          mismatch_cnt++;
        end
        else begin
          match_cnt++;
          `uvm_info("CMP",
            $sformatf("Match PC=%h rd=%s%0d val=%0d",
            a.pc,(a.rd_addr >= 32) ? "f" : "x",a.rd_addr % 32,a.rd_data),
            UVM_LOW)
        end
      end
    end
  endtask


  function void report_phase(uvm_phase phase);

  `uvm_info("SUM",
    $sformatf("Matches=%0d Mismatches=%0d",
              match_cnt,
              mismatch_cnt),
    UVM_NONE)

  if (fora_cnt > 0)
    `uvm_info("FORA",
      $sformatf("%0d commits do DUT depois do fim do programa (PC >= %h), ignorados", fora_cnt, prog_end),
      UVM_NONE)

  // commits que sobraram sem par: o DUT ou o Spike executou instruções que o outro não executou
  // (por exemplo, o Spike parou numa exceção, como um acesso a endereço sem memória, ou o DUT
  // não chegou ao fim do programa no tempo da simulação). Sem esta verificação, a comparação
  // aos pares daria PASS com só parte do programa conferida.
  if (dut_q.size() > 0 || ref_q.size() > 0) begin
    `uvm_error("LEFT",
      $sformatf("Commits sem par ao final: DUT=%0d REF=%0d (primeiro PC sem par: %s)",
                dut_q.size(), ref_q.size(),
                (dut_q.size() > 0) ? $sformatf("DUT %h", dut_q[0].pc)
                                   : $sformatf("REF %h", ref_q[0].pc)))
    mismatch_cnt++;
  end

  if (mismatch_cnt == 0 && match_cnt > 0)
    `uvm_info("PASS",
      "DUT == REF (mock) - PASS",
      UVM_NONE)

  else if (match_cnt == 0 && mismatch_cnt == 0)
    `uvm_warning("EMPTY",
      "No commits compared.")

endfunction

endclass
