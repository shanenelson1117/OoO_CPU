// uarch_pkg: types shared across pipeline stages (tags, the micro-op,
// broadcast buses) and their helper functions.

package uarch_pkg;

  import core_cfg_pkg::*;
  import isa_pkg::*;

  /* verilator lint_off UNUSEDPARAM */
  /* verilator lint_off UNUSEDSIGNAL */

  /* -------------------------------
      MICRO OP AND ALL SUBFIELDS
  -------------------------------- */
  
  // ctrl_t is assembled at decode
  typedef struct packed {
    /* Which fu should this op be routed to? */
    fu_type_e fu_type;
    /* Once in an FU what operation should we execute */
    fu_op_e fu_op;
    /* Is this a conditional branch, indirect, call or return, unconditional? */
    b_type_e b_type;
    /* How much data is this op operating on, and should the data be sign or zero extended? */
    mem_sign_e mem_sign;
    mem_width_e mem_width;
    /* writer csr ins as well as priv returns and some fences need to flush all later ops */
    logic flush_after_commit;
    /* A simplification we are making is that some ops such as CSR ops only begin once they are head of rob */
    logic wait_head;
  } ctrl_t;

  // This struct track op operands, partially compiled at decode and rename
  typedef struct packed {
    // Architectural sources
    reg_t rs1, rs2;
    // Not all ops use both srcs, set at decode
    logic rs1_used, rs2_used;
    // Operands can come from pc, imm, +4, regs, 0 if x0
    op_sel_e op1_select, op2_select;
    // Physical register of each operand
    preg_t prs1, prs2;
    // Are our src values ready?
    logic prs1_ready, prs2_ready;
    // Immediate operand
    imm_t imm;
    // Ftq idx and offset in fetch target to retrieve
    ftq_idx_t ftq_index;
    ft_idx_t ftq_offset;
  } src_t;

  // This struct tracks op destination, compiled at decode and rename
  typedef struct packed {
    // Arch destination, no rd valid here, just use a macro
    reg_t rd;
    // renamed destination, no need to store stale_pdst here, can assign to rob entry
    preg_t pdst;
    // entry into rob
    rob_idx_t rob_idx;
    logic rob_wrap;
  } dst_t;

  /* Exception tracking. Can be sourced from fetch (misaligned fetch, access fault, page fault),
  decode (illegal instruction, ecall, ebreak), csr unit (illegal perms/ access), LSU (misallign,
  access fault, page fault). Passed to uop from fetch, then on carried on rob and written in wb */
  typedef struct packed {
    // For now just keep faulting address or ins bits here, not too worried about width compression yet
    addr_t tval;
    // Riscv defined exception id
    excp_type_e e_type;
    logic e_valid;
  } excp_t;

  /* fields necessary for speculation */
  typedef struct packed {
    logic pred_taken, taken;
    // if high, the pred address is the next entries address, else pc + 4
    logic ends_ft;
    // used for checkpointing on a mispredicted branch
    br_tag_t br_tag;
    br_mask_t br_mask;
  } spec_t;

  // The big daddy
  typedef struct packed {
    ctrl_t ctrl;
    src_t src;
    dst_t dst;
    excp_t excp;
    spec_t spec;
  } uop_t;


  /* --------------------------------
    BUSES AND THEIR FIELDS
  ---------------------------------- */

  /* verilator lint_on UNUSEDSIGNAL */
  /* verilator lint_on UNUSEDPARAM */

endpackage
