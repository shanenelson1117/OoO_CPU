// isa_pkg: facts from the RISC-V specs (opcodes, function codes, CSR addresses,
// exception causes, instruction field and immediate extraction).
// Imports nothing.

package isa_pkg;

  /* verilator lint_off UNUSEDPARAM */
  /* verilator lint_off UNUSEDSIGNAL */

  /* -------------------------------
      MAJOR OPCODES (inst[6:0])
  -------------------------------- */

  // The opcodes RV32IMA + Zicsr + Zifencei use. Any other value is an illegal
  // instruction (this includes the F/D, C and custom opcode spaces).
  typedef enum logic [6:0] {
    OPC_LOAD     = 7'b0000011,  // lb, lh, lw, lbu, lhu
    OPC_MISC_MEM = 7'b0001111,  // fence, fence.i
    OPC_OP_IMM   = 7'b0010011,  // addi, slti, sltiu, xori, ori, andi, slli, srli, srai
    OPC_AUIPC    = 7'b0010111,  // auipc
    OPC_STORE    = 7'b0100011,  // sb, sh, sw
    OPC_AMO      = 7'b0101111,  // lr.w, sc.w, amo*.w
    OPC_OP       = 7'b0110011,  // add ... and (funct7 0000000/0100000); mul ... remu (funct7 0000001)
    OPC_LUI      = 7'b0110111,  // lui
    OPC_BRANCH   = 7'b1100011,  // beq, bne, blt, bge, bltu, bgeu
    OPC_JALR     = 7'b1100111,  // jalr
    OPC_JAL      = 7'b1101111,  // jal
    OPC_SYSTEM   = 7'b1110011   // ecall, ebreak, mret, sret, wfi, sfence.vma, csrr*
  } opcode_e;

  /* -------------------------------
      FUNCTION CODES
  -------------------------------- */

  // funct3 = inst[14:12], funct7 = inst[31:25], funct5 = inst[31:27] (AMO),
  // funct12 = inst[31:20] (SYSTEM with funct3 = PRIV).
  // The same funct3 value means different things under different opcodes, and an
  // enum can't hold two names with one value, so there is one enum per opcode group.
  // Compare them against the raw instruction fields in decode.

  // JALR (funct3 must be 000)
  typedef enum logic [2:0] {
    F3_JALR = 3'b000
  } jalr_f3_e;

  // BRANCH (010 and 011 are illegal)
  typedef enum logic [2:0] {
    F3_BEQ  = 3'b000,
    F3_BNE  = 3'b001,
    F3_BLT  = 3'b100,
    F3_BGE  = 3'b101,
    F3_BLTU = 3'b110,
    F3_BGEU = 3'b111
  } branch_f3_e;

  // LOAD (011, 110, 111 are illegal on RV32)
  typedef enum logic [2:0] {
    F3_LB  = 3'b000,
    F3_LH  = 3'b001,
    F3_LW  = 3'b010,
    F3_LBU = 3'b100,
    F3_LHU = 3'b101
  } load_f3_e;

  // STORE (011 and above are illegal on RV32)
  typedef enum logic [2:0] {
    F3_SB = 3'b000,
    F3_SH = 3'b001,
    F3_SW = 3'b010
  } store_f3_e;

  // OP and OP_IMM when funct7 is F7_BASE / F7_ALT (OP_IMM has no subi: addi is just F3_ADD_SUB)
  typedef enum logic [2:0] {
    F3_ADD_SUB = 3'b000,  // add / sub (funct7 BASE / ALT); addi
    F3_SLL     = 3'b001,  // sll, slli (slli: funct7 must be BASE)
    F3_SLT     = 3'b010,  // slt, slti
    F3_SLTU    = 3'b011,  // sltu, sltiu
    F3_XOR     = 3'b100,  // xor, xori
    F3_SRL_SRA = 3'b101,  // srl / sra (funct7 BASE / ALT); srli / srai the same way
    F3_OR      = 3'b110,  // or, ori
    F3_AND     = 3'b111   // and, andi
  } alu_f3_e;

  // OP when funct7 is F7_MULDIV (M extension)
  typedef enum logic [2:0] {
    F3_MUL    = 3'b000,
    F3_MULH   = 3'b001,
    F3_MULHSU = 3'b010,
    F3_MULHU  = 3'b011,
    F3_DIV    = 3'b100,
    F3_DIVU   = 3'b101,
    F3_REM    = 3'b110,
    F3_REMU   = 3'b111
  } muldiv_f3_e;

  // funct7 values (OP, the shift immediates in OP_IMM, and SYSTEM's sfence.vma)
  typedef enum logic [6:0] {
    F7_BASE       = 7'b0000000,  // add, srl, sll, ... ; slli, srli
    F7_ALT        = 7'b0100000,  // sub, sra; srai
    F7_MULDIV     = 7'b0000001,  // mul ... remu
    F7_SFENCE_VMA = 7'b0001001   // sfence.vma (SYSTEM, funct3 PRIV, rd = 0)
  } f7_e;

  // AMO (only word width on RV32; 011 would be the .d forms)
  typedef enum logic [2:0] {
    F3_AMO_W = 3'b010
  } amo_f3_e;

  // AMO funct5 = inst[31:27]; inst[26] = aq, inst[25] = rl
  typedef enum logic [4:0] {
    F5_AMOADD  = 5'b00000,
    F5_AMOSWAP = 5'b00001,
    F5_LR      = 5'b00010,  // lr.w: rs2 field must be 0
    F5_SC      = 5'b00011,
    F5_AMOXOR  = 5'b00100,
    F5_AMOOR   = 5'b01000,
    F5_AMOAND  = 5'b01100,
    F5_AMOMIN  = 5'b10000,
    F5_AMOMAX  = 5'b10100,
    F5_AMOMINU = 5'b11000,
    F5_AMOMAXU = 5'b11100
  } amo_f5_e;

  // MISC_MEM
  typedef enum logic [2:0] {
    F3_FENCE   = 3'b000,  // fence (fm, pred, succ in inst[31:20]); fence.tso is fm = 1000
    F3_FENCE_I = 3'b001   // fence.i (Zifencei)
  } misc_mem_f3_e;

  // SYSTEM (100 is illegal)
  typedef enum logic [2:0] {
    F3_PRIV   = 3'b000,  // ecall, ebreak, mret, sret, wfi (funct12), sfence.vma (funct7)
    F3_CSRRW  = 3'b001,
    F3_CSRRS  = 3'b010,
    F3_CSRRC  = 3'b011,
    F3_CSRRWI = 3'b101,  // rs1 field is a 5-bit zero-extended immediate (zimm)
    F3_CSRRSI = 3'b110,
    F3_CSRRCI = 3'b111
  } system_f3_e;

  // SYSTEM with funct3 = PRIV: the whole inst[31:20] (rs1 and rd must also be 0)
  typedef enum logic [11:0] {
    F12_ECALL  = 12'b0000000_00000,  // 0x000
    F12_EBREAK = 12'b0000000_00001,  // 0x001
    F12_SRET   = 12'b0001000_00010,  // 0x102
    F12_WFI    = 12'b0001000_00101,  // 0x105
    F12_MRET   = 12'b0011000_00010   // 0x302
  } f12_e;

  /* -------------------------------
      CONTROL-FLOW (BRANCH) TYPES
  -------------------------------- */

  // How an instruction changes control flow, including the call/return hints
  // from the spec's RAS table (unprivileged spec, JALR section). A link
  // register is x1 or x5. Shared by decode and the front end's predecode.
  //
  //   rd link? | rs1 link? | rs1 == rd? | RAS action      | type
  //   ---------+-----------+------------+-----------------+-------------
  //   no       | no        | -          | none            | B_JALR
  //   no       | yes       | -          | pop             | B_RET
  //   yes      | no        | -          | push            | B_JALR_CALL
  //   yes      | yes       | no         | pop, then push  | B_RET_CALL
  //   yes      | yes       | yes        | push            | B_JALR_CALL
  //
  // jal has no rs1: it is a call (push) when rd is a link register.
  typedef enum logic [2:0] {
    B_NONE,       // not a control-flow instruction
    B_COND,       // beq, bne, blt, bge, bltu, bgeu: direction predicted, target pc + imm
    B_JAL,        // jal, rd not a link register: always taken, target pc + imm
    B_JAL_CALL,   // jal, rd a link register: direct call, push pc + 4
    B_JALR,       // jalr, no RAS action: indirect jump, target predicted (BTB/ITTAGE)
    B_JALR_CALL,  // jalr, rd a link register: indirect call, push pc + 4
    B_RET,        // jalr, rs1 a link register, rd not: return, pop for the target
    B_RET_CALL    // jalr, rd and rs1 different link registers: pop for the target, then push pc + 4
  } b_type_e;

  /* -------------------------------
      TRAP CAUSES (mcause / scause)
  -------------------------------- */

  // xcause = {interrupt, exception code}: bit 31 is 1 for an interrupt and 0
  // for an exception, and the code sits in the low bits (zero-extend these
  // 4-bit codes into the register). Values are from the privileged spec
  // (mcause table); gaps are reserved. Codes 18 (software check) and
  // 19 (hardware error) from the newer spec are not used here.

  // Synchronous exceptions (interrupt bit = 0). The load cause is for loads and
  // lr.w; the store/AMO cause is for stores, sc.w and amo*.w.
  typedef enum logic [3:0] {
    EXC_INST_MISALIGNED  = 4'd0,   // fetch target not 4-byte aligned (jal/jalr/branch target; no C extension)
    EXC_INST_ACCESS      = 4'd1,   // fetch from a physical address PMA/PMP forbids
    EXC_ILLEGAL_INST     = 4'd2,   // undecodable instruction, bad CSR access, privileged op at low privilege
    EXC_BREAKPOINT       = 4'd3,   // ebreak (or a debug trigger)
    EXC_LOAD_MISALIGNED  = 4'd4,   // load address not aligned to its size
    EXC_LOAD_ACCESS      = 4'd5,   // load from a physical address PMA/PMP forbids
    EXC_STORE_MISALIGNED = 4'd6,   // store/AMO address not aligned to its size
    EXC_STORE_ACCESS     = 4'd7,   // store/AMO to a forbidden physical address (incl. an AMO or LR/SC to I/O)
    EXC_ECALL_U          = 4'd8,   // ecall from U-mode
    EXC_ECALL_S          = 4'd9,   // ecall from S-mode
    EXC_ECALL_M          = 4'd11,  // ecall from M-mode
    EXC_INST_PAGE_FAULT  = 4'd12,  // fetch translation failed (invalid PTE, no X, U/S mismatch, A clear)
    EXC_LOAD_PAGE_FAULT  = 4'd13,  // load translation failed (invalid PTE, no R (MXR), U/S mismatch, A clear)
    EXC_STORE_PAGE_FAULT = 4'd15   // store/AMO translation failed (invalid PTE, no W, U/S mismatch, A or D clear)
  } excp_type_e;

  // Interrupts (interrupt bit = 1). The code is also the bit position in mip/mie
  // (and sip/sie for the S-mode ones).
  typedef enum logic [3:0] {
    IRQ_S_SOFT  = 4'd1,   // supervisor software interrupt
    IRQ_M_SOFT  = 4'd3,   // machine software interrupt (CLINT msip)
    IRQ_S_TIMER = 4'd5,   // supervisor timer interrupt
    IRQ_M_TIMER = 4'd7,   // machine timer interrupt (mtime >= mtimecmp)
    IRQ_S_EXT   = 4'd9,   // supervisor external interrupt (PLIC)
    IRQ_M_EXT   = 4'd11   // machine external interrupt (PLIC)
  } irq_cause_e;

  // Privilege levels (mstatus.MPP encoding; 2 is reserved)
  typedef enum logic [1:0] {
    PRIV_U = 2'd0,
    PRIV_S = 2'd1,
    PRIV_M = 2'd3
  } priv_e;

  // When one instruction has several exceptions, the spec says which is taken
  // (privileged spec, synchronous exception priority table; highest first):
  //   1. fetch: the first page fault or access fault met while translating
  //      (an access fault on a PTE read is reported as the access fault of the
  //      original access type), then an access fault on the final physical address
  //   2. illegal instruction, instruction misaligned, ecall, ebreak (at most one applies)
  //   3. load/store/AMO misaligned: the implementation may report it here...
  //   4. load/store/AMO: the first page fault or access fault met while translating,
  //      then an access fault on the final physical address
  //   5. ...or here, below everything else. Pick one place and keep it.
  // Pending interrupts are taken in the order MEI > MSI > MTI > SEI > SSI > STI.

  /* verilator lint_on UNUSEDSIGNAL */
  /* verilator lint_on UNUSEDPARAM */

endpackage
