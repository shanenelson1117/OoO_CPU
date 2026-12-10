// uarch_pkg: types shared across pipeline stages (tags, the micro-op,
// broadcast buses) and their helper functions.

package uarch_pkg;

  import core_cfg_pkg::*;
  import isa_pkg::*;

  /* verilator lint_off UNUSEDPARAM */
  /* verilator lint_off UNUSEDSIGNAL */

  // Plain translations
  typedef logic [FTQ_WIDTH - 1:0]       ftq_idx_t;
  typedef logic [FT_WIDTH - 1:0]        ft_idx_t;
  typedef logic [PREG_WIDTH - 1:0]      preg_t;
  typedef logic [BR_TAG_WIDTH - 1:0]    br_tag_t;
  typedef logic [BR_MASK_WIDTH -1:0]    br_mask_t;
  typedef logic [XLEN - 1:0]            vaddr_t;
  typedef logic [XLEN_WIDTH - 1:0]      reg_t;
  typedef logic [XLEN - 1:0]            imm_t;
  typedef logic [XLEN - 1:0]            data_t;
  typedef logic [PHYS_ADDR_WIDTH - 1:0] paddr_t;
  typedef preg_t [XLEN - 1:0]           rat_t;     // packed: 32 x PREG_WIDTH bits
  typedef logic [MSHR_WIDTH - 1:0]      mshr_id_t;
  typedef logic [LINE_ADDR_WIDTH - 1:0] line_addr_t;   // physical line address (paddr without the offset)
  typedef logic [XLEN/8 - 1:0]          byte_mask_t;

  typedef enum logic { ADDR_VIRT, ADDR_PHYS } addr_kind_e;

  // An LQ/SQ entry's address: virtual until translated, physical after.
  // A faulting entry keeps (or is rewritten to) the virtual address for tval.
  typedef struct packed {
    addr_kind_e kind;
    paddr_t     addr;     // 34 bits; a virtual address uses addr[31:0], zero-extended
  } lsq_addr_t;

  typedef struct packed {
    logic [ROB_IDX_WIDTH - 1:0] idx;
    logic wrap;
  } rob_idx_t;

  // LQ/SQ positions carry a wrap bit too: ages are compared (sq_idx snapshots,
  // oldest-offender search, the AMO oldest check).
  typedef struct packed {
    logic [LQ_IDX_WIDTH - 1:0] idx;
    logic wrap;
  } lq_idx_t;

  typedef struct packed {
    logic [SQ_IDX_WIDTH - 1:0] idx;
    logic wrap;
  } sq_idx_t;

  // Enums
  typedef enum logic [2:0] {
    FU_ALU,      // 0
    FU_BR,       // 1
    FU_MUL,      // 2
    FU_DIV,      // 3
    FU_MEM,      // 4
    FU_CSR,      // 5
    FU_NONE // This gets no fu, just send to rob, used for excepted by decode and system ops
  } fu_type_e;

  // One operation enum per unit, all 4 bits so they can share one field (fu_op_u).
  // `a` and `b` are the operands after op1_select / op2_select.

  // ALU
  typedef enum logic [3:0] {
    ALU_ADD,   // rd = a + b                     add, addi; also lui (a = 0), auipc (a = pc)
    ALU_SUB,   // rd = a - b                     sub
    ALU_SLL,   // rd = a << b[4:0]               sll, slli
    ALU_SLT,   // rd = (signed a < signed b)     slt, slti
    ALU_SLTU,  // rd = (unsigned a < unsigned b) sltu, sltiu
    ALU_XOR,   // rd = a ^ b                     xor, xori
    ALU_SRL,   // rd = a >> b[4:0], zero fill    srl, srli
    ALU_SRA,   // rd = a >>> b[4:0], sign fill   sra, srai
    ALU_OR,    // rd = a | b                     or, ori
    ALU_AND,    // rd = a & b                     and, andi
    ALU_MIN,
    ALU_MAX,
    ALU_MINU,
    ALU_MAXU
  } alu_op_e;

  // Branch unit (rd = pc + 4 for jal/jalr: op1 = pc, op2 = four)
  typedef enum logic [3:0] {
    BR_BEQ,    // taken if a == b
    BR_BNE,    // taken if a != b
    BR_BLT,    // taken if signed a < signed b
    BR_BGE,    // taken if signed a >= signed b
    BR_BLTU,   // taken if unsigned a < unsigned b
    BR_BGEU,   // taken if unsigned a >= unsigned b
    BR_JAL,    // always taken, target pc + imm
    BR_JALR    // always taken, target (rs1 + imm) & ~1
  } br_op_e;

  // Multiplier: 32 x 32 -> 64-bit product
  typedef enum logic [3:0] {
    MUL_MUL,     // low 32 bits (same for signed and unsigned)
    MUL_MULH,    // high 32 bits, signed x signed
    MUL_MULHSU,  // high 32 bits, signed rs1 x unsigned rs2
    MUL_MULHU    // high 32 bits, unsigned x unsigned
  } mul_op_e;

  // Divider (x / 0 and INT_MIN / -1 have defined results, no trap)
  typedef enum logic [3:0] {
    DIV_DIV,   // signed quotient, rounds toward zero;    x / 0 = -1, INT_MIN / -1 = INT_MIN
    DIV_DIVU,  // unsigned quotient;                      x / 0 = 2^32 - 1
    DIV_REM,   // signed remainder, sign of the dividend; x % 0 = x, INT_MIN % -1 = 0
    DIV_REMU   // unsigned remainder;                     x % 0 = x
  } div_op_e;

  // Memory unit (width and sign come from mem_width / mem_sign)
  typedef enum logic [3:0] {
    MEM_LOAD,     // rd = mem[a + imm]
    MEM_STORE,    // mem[a + imm] = rs2
    MEM_LR,       // rd = mem[a]; set a reservation on the address
    MEM_SC       // if the reservation holds: mem[a] = rs2, rd = 0; else rd = 1
  } mem_op_e;

  // CSR unit (rd = old CSR value in every case; immediate forms use op2_select = imm, zimm)
  typedef enum logic [3:0] {
    CSR_RW,   // csr = src                csrrw, csrrwi
    CSR_RS,   // csr = csr | src          csrrs, csrrsi (no write if src is x0 / zimm 0)
    CSR_RC    // csr = csr & ~src         csrrc, csrrci (no write if src is x0 / zimm 0)
  } csr_op_e;

  // System operations, all at the ROB head (ecall/ebreak need no unit: decode raises the exception)
  typedef enum logic [3:0] {
    SYS_FENCE,       // order memory accesses (pred/succ sets)
    SYS_FENCE_I,     // make earlier stores visible to instruction fetch
    SYS_SFENCE_VMA,  // flush TLB entries (rs1 = vaddr, rs2 = asid; x0 = all)
    SYS_MRET,        // return from an M-mode trap: pc = mepc, restore privilege
    SYS_SRET,        // return from an S-mode trap: pc = sepc, restore privilege
    SYS_WFI,         // wait for an interrupt (may complete as a no-op)
    SYS_ECALL,       // Need this because we need to set e_type at commit and until then its not excepted
    SYS_EBREAK       // ...
  } sys_op_e;

  // The same 4 bits, read through the member that matches ctrl.fu_type.
  typedef union packed {
    alu_op_e alu;
    br_op_e  br;
    mul_op_e mul;
    div_op_e div;
    mem_op_e mem;
    csr_op_e csr;
    sys_op_e sys;
  } fu_op_u;

  // Where an FU operand comes from. Used for both op1_select and op2_select:
  // OP_SEL_REG means rs1 for operand 1 and rs2 for operand 2.
  typedef enum logic [2:0] {
    OP_SEL_REG,   // the register value (PRF read or bypass)     most ops
    OP_SEL_PC,    // this instruction's pc, read from the FTQ     auipc, jal/jalr link (op1)
    OP_SEL_IMM,   // the decoded immediate                        *i ops, lui, auipc, loads/stores, zimm (op2)
    OP_SEL_FOUR,  // the constant 4                               jal/jalr link value pc + 4 (op2)
    OP_SEL_ZERO,  // the constant 0                               lui (op1); store/sc/amoswap data (op1)
    OP_SEL_DST    // this micro-op's own pdst                     AMO data packet (op1): the value
                  //                                              its address packet loaded into rd
  } op_sel_e;

  // Size of a memory access (loads, stores, AMOs)
  typedef enum logic [1:0] {
    MEM_BYTE,   // 8 bits     lb, lbu, sb
    MEM_HALF,   // 16 bits    lh, lhu, sh (address must be 2-byte aligned)
    MEM_WORD    // 32 bits    lw, sw, lr.w, sc.w, amo*.w (address must be 4-byte aligned)
  } mem_width_e;

  // How a load narrower than 32 bits is extended into rd (stores and word accesses ignore it)
  typedef enum logic {
    MEM_SIGNED,   // copy the top bit of the loaded value upwards    lb, lh
    MEM_UNSIGNED  // fill with zeros                                 lbu, lhu
  } mem_sign_e;

  /* -------------------------------
      MICRO OP AND ALL SUBFIELDS
  -------------------------------- */
  
  // ctrl_t is assembled at decode
  typedef struct packed {
    /* Which fu should this op be routed to? */
    fu_type_e fu_type;
    /* Once in an FU what operation should we execute */
    fu_op_u fu_op;
    /* Is this a conditional branch, indirect, call or return, unconditional? */
    b_type_e b_type;
    /* How much data is this op operating on, and should the data be sign or zero extended? */
    mem_sign_e mem_sign;
    mem_width_e mem_width;
    // Needed to compile all the packets, also AMOs get an alu op
    // (when is_amo, fu_op holds the data packet's ALU op: read it as fu_op.alu)
    logic is_amo;
    // Must reserve the line
    logic is_lr;
    // Must change commit behavior
    logic is_sc;
    // This packet computes an address (rs1 + imm): its result goes to the LSQ
    // address bus, not the CDB. Set by decode for loads and lr.w (their only
    // packet), and by addr_packet() for the extra packet of stores, sc.w and AMOs.
    // An FU_MEM packet with addr_calc = 0 is a data packet: its result goes to
    // the SQ entry's data.
    logic addr_calc;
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
  } dst_t;

  /* Exception tracking. Can be sourced from fetch (misaligned fetch, access fault, page fault),
  decode (illegal instruction, ecall, ebreak), csr unit (illegal perms/ access), LSU (misallign,
  access fault, page fault). Passed to uop from fetch, then on carried on rob and written in wb */
  typedef struct packed {
    // For now just keep faulting address or ins bits here, not too worried about width compression yet
    vaddr_t tval;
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
    STRUCTURE ENTRIES (written at dispatch from uop_t; decisions §2)
  ---------------------------------- */

  // issue queue entry: tags and what RR needs, no architectural registers
  typedef struct packed {
    logic todo;  // TODO: fields
  } iq_entry_t;

  // ROB entry: what commit needs
  typedef struct packed {
    logic todo;  // TODO: fields
  } rob_entry_t;

  // load queue entry: address, state, age (decisions §6)
  typedef struct packed {
    logic todo;  // TODO: fields
  } lq_entry_t;

  // store queue entry: address, data, committed (decisions §6)
  typedef struct packed {
    logic todo;  // TODO: fields
  } sq_entry_t;

  /* --------------------------------
    BUSES AND THEIR FIELDS
  ---------------------------------- */

  // Stubs only: one per bus that is wider than a single signal. A packed
  // struct can't be empty, so each holds a placeholder until its fields are
  // specified (A01 and the spec for the assignment that builds it).

  // ---- Front end ----

  // BPU -> FTQ: a predicted fetch target
  typedef struct packed {
    logic todo;  // TODO: fields
  } bpu_pred_t;

  // FTQ -> fetch: fetch this target, or its next chunk
  typedef struct packed {
    logic todo;  // TODO: fields
  } fetch_req_t;

  // fetch -> fetch buffer: FETCH_WIDTH instructions
  typedef struct packed {
    logic todo;  // TODO: fields
  } fetch_pkt_t;

  // predecode / branch unit / commit -> FTQ and BPU: restart fetch
  typedef struct packed {
    logic todo;  // TODO: fields
  } fe_redirect_t;

  // RR / ROB head -> FTQ: read an instruction's pc
  typedef struct packed {
    logic todo;  // TODO: fields
  } ftq_pc_req_t;

  // ---- Execute and writeback ----

  // IQ select -> RR
  typedef struct packed {
    logic todo;  // TODO: fields
  } issue_pkt_t;

  // RR -> FU: the op with its operands
  typedef struct packed {
    logic todo;  // TODO: fields
  } exec_pkt_t;

  // the single writeback/wakeup bus (decisions §4); declare as writeback_t wb [WB_PORTS]
  typedef struct packed {
    logic valid;        // Need a way to signify a default
    data_t data;
    preg_t pdst;        // Used to wakeup issue queued ops
    rob_idx_t rob_idx;  // Used to mark an alu op complete in rob
  } writeback_t;

  // ALU -> LQ/SQ: a memory packet's address or data (decisions §6)
  typedef struct packed {
    logic todo;  // TODO: fields
  } lsq_bus_t;

  // branch unit -> ROB, FTQ
  typedef struct packed {
    logic valid;
    rob_idx_t rob_idx;    // Used to access correct rob entry
    logic mispredict;     // Used to mark rob entry as should flush
    excp_t excp;          // Targets may be misalligned
    ftq_idx_t ftq_idx;    // Used to access correct ftq entry
    ft_idx_t offset;      // Need to only overwrite state if we are the oldest miss
    logic taken;          // Used to train btb
    /* If the branch is checkpointed we can resteer immediately, if not we have to wait
    for a message from commit */
    logic checkpointed;
    vaddr_t next_pc;      // Overwrite addr in ftq entry with this conditionally
  } br_update_t;

  // branch unit -> every structure holding in-flight ops (P3)
  typedef struct packed {
    logic todo;  // TODO: fields
  } br_kill_t;

  // ---- LSU (decisions §6) ----

  // each M2 and the snoop CAM -> ROB: exceptions and replays
  typedef struct packed {
    logic todo;  // TODO: fields
  } lsq_rob_t;

  // store/AMO M2 -> LQ: violation search
  typedef struct packed {
    logic todo;  // TODO: fields
  } st_search_t;

  // L1D -> event FIFO -> LQ CAM: a line this core lost
  typedef struct packed {
    logic todo;  // TODO: fields
  } line_event_t;

  // MSHR -> LQ: a fill finished
  typedef struct packed {
    logic todo;  // TODO: fields
  } fill_wake_t;

  // SQ -> LQ: a store's data arrived or it drained
  typedef struct packed {
    logic todo;  // TODO: fields
  } sq_wake_t;

  // ---- Commit, control and privilege ----

  // ROB -> architectural RAT, free list, LQ/SQ, FTQ, trace; declare as commit_t commit [COMMIT_WIDTH]
  typedef struct packed {
    logic todo;  // TODO: fields
  } commit_t;

  // ROB -> everything: discard speculative state
  typedef struct packed {
    logic todo;  // TODO: fields
  } commit_flush_t;

  // commit -> CSR file and front end: take a trap (P5)
  typedef struct packed {
    logic todo;  // TODO: fields
  } trap_t;

  // CSR unit -> CSR file (P5)
  typedef struct packed {
    logic todo;  // TODO: fields
  } csr_req_t;

  // CSR file -> MMU, fetch, LSU: privilege and translation state (P5, P9)
  typedef struct packed {
    logic todo;  // TODO: fields
  } priv_state_t;

  // commit -> TLBs and front end: sfence.vma (P9)
  typedef struct packed {
    logic todo;  // TODO: fields
  } sfence_t;

  // ---- Observability ----

  // commit -> testbench: one retired instruction (RVFI-like)
  typedef struct packed {
    logic todo;  // TODO: fields
  } commit_trace_t;

  // every stage -> testbench: Konata events (A08)
  typedef struct packed {
    logic todo;  // TODO: fields
  } pipe_event_t;

  /* --------------------------------
    MEMORY PACKET HELPERS (dispatch)
  ---------------------------------- */

  // Stores, sc.w and AMOs decode to their DATA packet. They also need an extra
  // ADDRESS packet, which shares the ROB, LQ/SQ index and renamed registers.
  // Loads and lr.w don't: their only packet is already the address calc.
  function automatic logic needs_addr_packet(uop_t u);
    return (u.ctrl.fu_type == FU_MEM) && !u.ctrl.addr_calc;
  endfunction

  // The extra address packet for a store, sc.w or AMO: rs1 + imm, waiting only on
  // rs1. Takes the renamed micro-op (not the raw instruction) because the packet
  // needs prs1, pdst, rob_idx and the LQ/SQ index, which rename and dispatch add.
  // Call it only when needs_addr_packet(u). This packet should be dispatched first.
  function automatic uop_t addr_packet(uop_t u);
    uop_t a;
    a = u;
    a.ctrl.addr_calc  = 1'b1;
    a.src.op1_select  = OP_SEL_REG;   // rs1
    a.src.op2_select  = OP_SEL_IMM;   // store offset; 0 for sc.w and AMOs
    a.src.rs1_used    = 1'b1;
    a.src.rs2_used    = 1'b0;         // the data packet waits on rs2, not this one
    return a;
  endfunction

  // The data packet for a store, sc.w or AMO: computes the value written to memory
  // on an ALU. Its result goes to the SQ entry's data (addr_calc = 0), never to the
  // CDB or the PRF. Once built it's an ordinary two-source ALU packet:
  //   stores, sc.w, amoswap:  0 + rs2                    (waits on rs2 only)
  //   other AMOs:             loaded value OP rs2        (waits on pdst and rs2)
  // For AMOs, the loaded value goes in the src1 slot (prs1 = pdst, not ready), so the
  // issue queue wakes it on the address packet's load writeback like any other
  // source: OP_SEL_DST never reaches the issue queue or the ALU.
  // In a data packet, read fu_op as fu_op.alu. Dispatch it after addr_packet(u).
  function automatic uop_t data_packet(uop_t u);
    uop_t d;
    d = u;
    d.ctrl.addr_calc = 1'b0;
    if (!u.ctrl.is_amo)
      d.ctrl.fu_op.alu = ALU_ADD;     // stores and sc.w: 0 + rs2 (AMOs already carry their op)

    d.src.op2_select = OP_SEL_REG;    // rs2
    d.src.rs2_used   = 1'b1;

    if (u.src.op1_select == OP_SEL_DST) begin
      d.src.op1_select = OP_SEL_REG;  // read through the src1 slot...
      d.src.rs1_used   = 1'b1;
      d.src.prs1       = u.dst.pdst;  // ...which now names the loaded value
      d.src.prs1_ready = 1'b0;        // just allocated: not written until the load returns
    end else begin
      d.src.op1_select = OP_SEL_ZERO;
      d.src.rs1_used   = 1'b0;        // rs1 is the address packet's source, not this one's
    end
    return d;
  endfunction

  /* verilator lint_on UNUSEDSIGNAL */
  /* verilator lint_on UNUSEDPARAM */

endpackage
