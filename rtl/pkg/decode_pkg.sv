// decode_pkg: the decoder, a pure function from an instruction word to a
// micro-op. Imports isa_pkg and uarch_pkg, so it compiles after both.
//
// The encoding constants (OPC_/F3_/F5_/F7_/F12_) are in isa_pkg; the micro-op
// types are in uarch_pkg.
//
// Decode sets only these fields; everything else in uop_t is filled later:
//   ctrl.*                     (all of it)
//   src.rs1, src.rs2, src.rs1_used, src.rs2_used,
//   src.op1_select, src.op2_select, src.imm
//   dst.rd
//   excp.*                     (illegal instruction, ecall, ebreak)
// Not decode's: src.prs1/prs2/ready (rename), src.ftq_* (front end),
//   dst.pdst/rob_idx/rob_wrap (rename/dispatch), spec.* (front end, rename).

package decode_pkg;

  import isa_pkg::*;
  import uarch_pkg::*;

  /* verilator lint_off UNUSEDPARAM */
  /* verilator lint_off UNUSEDSIGNAL */

  /* -------------------------------
      ILLEGAL INSTRUCTION
  -------------------------------- */

  // Every encoding decode doesn't recognise ends up here.
  function automatic uop_t illegal_inst(logic [31:0] inst);
    uop_t u;
    u = '0;

    // u = '0 also leaves rd = x0 and rs1/rs2_used = 0: no register is renamed or allocated.
    u.ctrl.fu_type = FU_NONE;           // nothing to execute: straight to the ROB, trap at the head
    u.excp.e_valid = 1'b1;
    u.excp.e_type  = EXC_ILLEGAL_INST;
    u.excp.tval    = '0;                // the spec allows 0 or the instruction bits; 0 avoids carrying inst

    return u;
  endfunction

  /* -------------------------------
      DECODE
  -------------------------------- */

  function automatic uop_t decode(logic [31:0] inst, b_type_e b_type);
    uop_t u;

    // Instruction fields (same bit positions in every format that has them)
    logic [6:0]  opcode;
    logic [2:0]  funct3;
    logic [6:0]  funct7;
    logic [4:0]  funct5;   // AMO: inst[31:27]
    logic [11:0] funct12;  // SYSTEM: inst[31:20]

    opcode  = inst[6:0];
    funct3  = inst[14:12];
    funct7  = inst[31:25];
    funct5  = inst[31:27];
    funct12 = inst[31:20];

    // ---- Defaults: what an instruction gets unless its case says otherwise
    u = '0;

    u.src.rs1  = inst[19:15];
    u.src.rs2  = inst[24:20];
    u.dst.rd   = inst[11:7];

    u.ctrl.fu_type            = FU_NONE;
    u.ctrl.fu_op              = '0;
    u.ctrl.b_type             = B_NONE;
    u.ctrl.mem_sign           = MEM_SIGNED;
    u.ctrl.mem_width          = MEM_WORD;
    u.ctrl.is_amo = 1'b0;
    u.ctrl.is_lr = 1'b0;
    u.ctrl.is_sc = 1'b0;

    u.src.rs1_used   = 1'b0;
    u.src.rs2_used   = 1'b0;
    u.src.op1_select = OP_SEL_REG;
    u.src.op2_select = OP_SEL_REG;
    u.src.imm        = '0;

    u.excp.e_valid = 1'b0;

    // ---- Per-opcode decode
    unique case (opcode_e'(opcode))

      // ------------------------------------------------------------ U-type
      OPC_LUI: begin
        u.ctrl.fu_type   = FU_ALU;
        u.ctrl.fu_op     = ALU_ADD;
        u.src.op1_select = OP_SEL_IMM;
        u.src.op2_select = OP_SEL_ZERO;
        u.src.rs1_used   = 0;
        u.src.rs2_used   = 0;
        u.src.imm        = {inst[31:12], 12'b0};
      end

      OPC_AUIPC: begin
        u.ctrl.fu_type   = FU_ALU;
        u.ctrl.fu_op     = ALU_ADD;
        u.src.op1_select = OP_SEL_IMM;
        u.src.op2_select = OP_SEL_PC;
        u.src.rs1_used   = 0;
        u.src.rs2_used   = 0;
        u.src.imm        = {inst[31:12], 12'b0};
      end

      // ------------------------------------------------------------ J-type
      OPC_JAL: begin
        u.ctrl.fu_type   = FU_BR;
        u.ctrl.fu_op     = BR_JAL;
        u.ctrl.b_type    = b_type;   // call if rd is a link register (x1/x5)
        // These ops are used for the target computation, the link will always be pc + 4
        u.src.op1_select = OP_SEL_PC;   // link value: pc + 4
        u.src.op2_select = OP_SEL_IMM;
        u.src.rs1_used   = 0;
        u.src.rs2_used   = 0;
        u.src.imm        = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};
      end

      // ------------------------------------------------------------ I-type
      OPC_JALR: begin
        if (funct3 == F3_JALR) begin
          u.ctrl.fu_type   = FU_BR;
          u.ctrl.fu_op     = BR_JALR;
          u.ctrl.b_type    = b_type;   // call / return / call+return from rd and rs1 (x1/x5)
          // These ops are used for the target computation, the link will always be pc + 4
          u.src.op1_select = OP_SEL_REG;   // link value: pc + 4
          u.src.op2_select = OP_SEL_IMM; // Fetch will handle setting pc with rs1
          u.src.rs1_used   = 1;
          u.src.rs2_used   = 0;
          u.src.imm        = {{20{inst[31]}}, inst[31:20]};
        end else begin
          u = illegal_inst(inst);
        end
      end

      // ------------------------------------------------------------ B-type
      OPC_BRANCH: begin
        u.ctrl.fu_type   = FU_BR;
        u.ctrl.b_type    = B_COND;
        // These op sels route the target adder
        // from the b_type we will know to perform the comparison
        u.src.op1_select = OP_SEL_PC;
        u.src.op2_select = OP_SEL_IMM;
        u.src.rs1_used   = 1;
        u.src.rs2_used   = 1;
        u.dst.rd = '0;
        u.src.imm        = {{20{inst[31]}}, inst[7], inst[30:25], inst[11:8], 1'b0};

        unique case (funct3)
          F3_BEQ:  u.ctrl.fu_op = BR_BEQ;
          F3_BNE:  u.ctrl.fu_op = BR_BNE;
          F3_BLT:  u.ctrl.fu_op = BR_BLT;
          F3_BGE:  u.ctrl.fu_op = BR_BGE;
          F3_BLTU: begin
            u.ctrl.fu_op = BR_BLTU;
          end
          F3_BGEU: begin
            u.ctrl.fu_op = BR_BGEU;
          end
          default: u = illegal_inst(inst);
        endcase
      end

      // ------------------------------------------------------------ I-type
      OPC_LOAD: begin
        u.ctrl.fu_type   = FU_MEM;
        u.ctrl.fu_op     = MEM_LOAD;
        u.ctrl.addr_calc = 1;   // a load's only packet is its address calc
        // For address computation
        u.src.op1_select = OP_SEL_REG;
        u.src.op2_select = OP_SEL_IMM;
        u.src.rs1_used   = 1;
        u.src.rs2_used   = 0;
        u.src.imm        = {{20{inst[31]}}, inst[31:20]};

        unique case (funct3)
          F3_LB:  begin 
            u.ctrl.mem_width = MEM_BYTE; 
            u.ctrl.mem_sign = MEM_SIGNED; 
          end
          F3_LH:  begin 
            u.ctrl.mem_width = MEM_HALF; 
            u.ctrl.mem_sign = MEM_SIGNED; 
          end
          F3_LW:  begin 
            u.ctrl.mem_width = MEM_WORD; 
            u.ctrl.mem_sign = MEM_SIGNED; 
          end
          F3_LBU: begin 
            u.ctrl.mem_width = MEM_BYTE;
            u.ctrl.mem_sign = MEM_UNSIGNED;
          end
          F3_LHU: begin
            u.ctrl.mem_width = MEM_HALF; 
            u.ctrl.mem_sign = MEM_UNSIGNED; 
          end
          default: u = illegal_inst(inst);
        endcase
      end

      // ------------------------------------------------------------ S-type
      OPC_STORE: begin
        u.ctrl.fu_type   = FU_MEM;
        u.ctrl.fu_op     = MEM_STORE;
        // This is the DATA packet: 0 + rs2 on an ALU (ALU_ADD), result to the SQ data.
        // The address packet (rs1 + imm) comes from addr_packet() at dispatch.
        u.src.op1_select = OP_SEL_ZERO;
        u.src.op2_select = OP_SEL_REG;
        u.src.rs1_used   = 1;   // still renamed: the address packet needs prs1
        u.src.rs2_used   = 1;   // store data
        u.src.imm        = {{20{inst[31]}}, inst[31:25], inst[11:7]};   // offset, for the address packet
        u.dst.rd = '0;

        unique case (funct3)
          F3_SB:  u.ctrl.mem_width = MEM_BYTE;
          F3_SH:  u.ctrl.mem_width = MEM_HALF;
          F3_SW:  u.ctrl.mem_width = MEM_WORD;
          default: u = illegal_inst(inst);
        endcase
      end

      // ------------------------------------------------------------ I-type
      OPC_OP_IMM: begin
        u.ctrl.fu_type   = FU_ALU;
        u.src.op1_select = OP_SEL_REG;
        u.src.op2_select = OP_SEL_IMM;
        u.src.rs1_used   = 1;
        u.src.rs2_used   = 0;
        u.src.imm        = {{20{inst[31]}}, inst[31:20]};

        unique case (funct3)
          F3_ADD_SUB: u.ctrl.fu_op = ALU_ADD;   // addi
          F3_SLT:     u.ctrl.fu_op = ALU_SLT;   // slti
          F3_SLTU:    u.ctrl.fu_op = ALU_SLTU;   // sltiu
          F3_XOR:     u.ctrl.fu_op = ALU_XOR;   // xori
          F3_OR:      u.ctrl.fu_op = ALU_OR;   // ori
          F3_AND:     u.ctrl.fu_op = ALU_AND;   // andi
          // Shift immediates: the amount is shamt = inst[24:20]; the funct7 bits
          // above it select the shift, so they're left out of imm.
          F3_SLL: begin                  // slli: funct7 must be the base value
            u.src.imm = {27'b0, inst[24:20]};
            if (funct7 == F7_BASE) u.ctrl.fu_op = ALU_SLL;
            else                   u = illegal_inst(inst);
          end
          F3_SRL_SRA: begin              // srli / srai, told apart by funct7
            u.src.imm = {27'b0, inst[24:20]};
            if      (funct7 == F7_BASE) u.ctrl.fu_op = ALU_SRL;   // srli
            else if (funct7 == F7_ALT)  u.ctrl.fu_op = ALU_SRA;   // srai
            else                        u = illegal_inst(inst);
          end
          default: u = illegal_inst(inst);
        endcase
      end

      // ------------------------------------------------------------ R-type
      OPC_OP: begin
        u.ctrl.fu_type   = FU_ALU;   // overridden below for M-extension ops
        u.src.op1_select = OP_SEL_REG;
        u.src.op2_select = OP_SEL_REG;
        u.src.rs1_used   = 1;
        u.src.rs2_used   = 1;

        unique case (funct7)
          F7_BASE: begin
            unique case (funct3)
              F3_ADD_SUB: u.ctrl.fu_op = ALU_ADD;   // add
              F3_SLL:     u.ctrl.fu_op = ALU_SLL;   // sll
              F3_SLT:     u.ctrl.fu_op = ALU_SLT;   // slt
              F3_SLTU:    u.ctrl.fu_op = ALU_SLTU;   // sltu
              F3_XOR:     u.ctrl.fu_op = ALU_XOR;   // xor
              F3_SRL_SRA: u.ctrl.fu_op = ALU_SRL;   // srl
              F3_OR:      u.ctrl.fu_op = ALU_OR;   // or
              F3_AND:     u.ctrl.fu_op = ALU_AND;   // and
              default:    u = illegal_inst(inst);
            endcase
          end

          F7_ALT: begin
            unique case (funct3)
              F3_ADD_SUB: u.ctrl.fu_op = ALU_SUB;   // sub
              F3_SRL_SRA: u.ctrl.fu_op = ALU_SRA;   // sra
              default:    u = illegal_inst(inst);
            endcase
          end

          F7_MULDIV: begin
            unique case (funct3)
              F3_MUL:    begin u.ctrl.fu_type = FU_MUL; u.ctrl.fu_op = MUL_MUL; end
              F3_MULH:   begin u.ctrl.fu_type = FU_MUL; u.ctrl.fu_op = MUL_MULH; end
              F3_MULHSU: begin u.ctrl.fu_type = FU_MUL; u.ctrl.fu_op = MUL_MULHSU; end
              F3_MULHU:  begin u.ctrl.fu_type = FU_MUL; u.ctrl.fu_op = MUL_MULHU; end
              F3_DIV:    begin u.ctrl.fu_type = FU_DIV; u.ctrl.fu_op = DIV_DIV; end
              F3_DIVU:   begin u.ctrl.fu_type = FU_DIV; u.ctrl.fu_op = DIV_DIVU; end
              F3_REM:    begin u.ctrl.fu_type = FU_DIV; u.ctrl.fu_op = DIV_REM; end
              F3_REMU:   begin u.ctrl.fu_type = FU_DIV; u.ctrl.fu_op = DIV_REMU; end
            endcase
          end

          default: u = illegal_inst(inst);
        endcase
      end

      // ------------------------------------------------------------ R-type (A extension)
      // AMOs and stores need to get broken into two ops in the issue qu
      OPC_AMO: begin
        if (funct3 == F3_AMO_W) begin
          u.ctrl.fu_type            = FU_MEM;
          u.ctrl.mem_width          = MEM_WORD;
          u.ctrl.mem_sign           = MEM_SIGNED;
          u.src.rs1_used            = 1;   // address (renamed for the address packet)
          /* rs2 (the AMO operand / SC data) must be marked used so rename looks up
          prs2. The address packet ignores it. */
          u.src.rs2_used            = 1;
          u.src.imm                 = '0;  // no offset: the address is rs1

          // Default: the DATA packet of an AMO, new value = loaded value OP rs2.
          // op1 is this micro-op's own pdst, which the address packet loads into.
          u.ctrl.is_amo             = 1'b1;
          u.src.op1_select          = OP_SEL_DST;
          u.src.op2_select          = OP_SEL_REG;

          unique case (funct5)
            // lr.w is a load: its only packet is the address calc. No rs2 (the field must be 0).
            F5_LR: begin
              u.ctrl.fu_op.mem  = MEM_LR;
              u.ctrl.is_lr      = 1'b1;
              u.ctrl.is_amo     = 1'b0;
              u.ctrl.addr_calc  = 1'b1;
              u.src.op1_select  = OP_SEL_REG;
              u.src.op2_select  = OP_SEL_IMM;
              u.src.rs2_used    = 0;
              if (inst[24:20] != 5'd0) u = illegal_inst(inst);
            end
            // sc.w is store-like: data packet 0 + rs2, plus an address packet.
            F5_SC: begin
              u.ctrl.fu_op.mem  = MEM_SC;
              u.ctrl.is_amo     = 1'b0;
              u.ctrl.is_sc      = 1'b1;
              u.src.op1_select  = OP_SEL_ZERO;
            end
            // amoswap's new value is just rs2 (0 + rs2), so its data packet
            // doesn't wait for the load.
            F5_AMOSWAP: begin
              u.ctrl.fu_op.alu  = ALU_ADD;
              u.src.op1_select  = OP_SEL_ZERO;
            end
            F5_AMOADD:  u.ctrl.fu_op.alu = ALU_ADD;
            F5_AMOXOR:  u.ctrl.fu_op.alu = ALU_XOR;
            F5_AMOAND:  u.ctrl.fu_op.alu = ALU_AND;
            F5_AMOOR:   u.ctrl.fu_op.alu = ALU_OR;
            F5_AMOMIN:  u.ctrl.fu_op.alu = ALU_MIN;
            F5_AMOMAX:  u.ctrl.fu_op.alu = ALU_MAX;
            F5_AMOMINU: u.ctrl.fu_op.alu = ALU_MINU;
            F5_AMOMAXU: u.ctrl.fu_op.alu = ALU_MAXU;
            default:    u = illegal_inst(inst);
          endcase
        end else begin
          u = illegal_inst(inst);
        end
      end

      // ------------------------------------------------------------ fences
      OPC_MISC_MEM: begin
        unique case (funct3)
          // Wait at head of rob until store buffer emptys then commit
          F3_FENCE: begin
            u.ctrl.fu_type            = FU_NONE;
            u.ctrl.fu_op              = SYS_FENCE;
            u.src.rs1_used            = 0;
            u.src.rs2_used            = 0;
            u.dst.rd = '0;
            u.src.imm                 = 0;   // pred/succ bits, if you keep them
          end
          // wait at head, drain store queue, inval every icache line, writeback every dirty line (inval)
          F3_FENCE_I: begin
            u.ctrl.fu_type            = FU_NONE;
            u.ctrl.fu_op              = SYS_FENCE_I;
            u.src.rs1_used            = 0;
            u.src.rs2_used            = 0;
            u.dst.rd = '0;
          end
          default: u = illegal_inst(inst);
        endcase
      end

      // ------------------------------------------------------------ SYSTEM
      OPC_SYSTEM: begin
        unique case (funct3)
          // ---- Privileged instructions (funct3 = PRIV), told apart by funct12 / funct7
          F3_PRIV: begin
            if (funct7 == F7_SFENCE_VMA) begin
              u.ctrl.fu_type            = FU_NONE;
              u.ctrl.fu_op              = SYS_SFENCE_VMA;
              u.src.rs1_used            = 1;   // vaddr
              u.src.rs2_used           = 1;   // asid
              u.dst.rd = '0;
              if (inst[11:7] != 5'd0) u = illegal_inst(inst);   // the rd field must be 0
            end else if (inst[19:7] != '0) begin
              // ecall, ebreak, mret, sret and wfi need rs1 = 0, funct3 = 0 (already
              // matched) and rd = 0; anything else is a reserved encoding.
              u = illegal_inst(inst);
            end else begin
              unique case (funct12)
                F12_ECALL: begin
                  u.ctrl.fu_type = FU_NONE;
                  u.ctrl.fu_op.sys = SYS_ECALL;
                  u.excp.e_valid = 0;
                  // When this at rob head we need to reassign this based on priv levl
                  u.excp.e_type  = EXC_ECALL_U;   // depends on the current privilege: may be filled in later
                  u.excp.tval    = 0;
                end
                F12_EBREAK: begin
                  u.ctrl.fu_type = FU_NONE;
                  u.ctrl.fu_op.sys = SYS_EBREAK;
                  u.excp.e_valid = 1;
                  u.excp.e_type  = EXC_BREAKPOINT;
                  u.excp.tval    = 0;
                end
                // No unit: commit does the work at the head (read mepc/sepc, restore
                // the privilege, redirect fetch; wfi may complete as a no-op).
                // Privilege checks (mret below M, sret below S or with mstatus.TSR,
                // wfi with mstatus.TW) need the current privilege, so they happen at the head too.
                F12_MRET: begin
                  u.ctrl.fu_type            = FU_NONE;
                  u.ctrl.fu_op.sys          = SYS_MRET;
                end
                F12_SRET: begin
                  u.ctrl.fu_type            = FU_NONE;
                  u.ctrl.fu_op.sys          = SYS_SRET;
                end
                F12_WFI: begin
                  u.ctrl.fu_type            = FU_NONE;
                  u.ctrl.fu_op.sys          = SYS_WFI;
                end
                default: u = illegal_inst(inst);
              endcase
            end
          end

          // ---- CSR instructions: register forms
          F3_CSRRW, F3_CSRRS, F3_CSRRC: begin
            // op1 = the write source (rs1), op2 = the CSR address (imm[11:0]).
            // csrrs/csrrc with rs1 = x0 read without writing; the CSR unit checks rs1 == 0.
            u.ctrl.fu_type            = FU_CSR;
            u.src.op1_select          = OP_SEL_REG;
            u.src.op2_select          = OP_SEL_IMM;
            u.src.rs1_used            = 1'b1;
            u.src.rs2_used            = 1'b0;
            u.src.imm                 = {20'b0, inst[31:20]};   // CSR address

            unique case (funct3)
              F3_CSRRW: u.ctrl.fu_op.csr = CSR_RW;
              F3_CSRRS: u.ctrl.fu_op.csr = CSR_RS;
              F3_CSRRC: u.ctrl.fu_op.csr = CSR_RC;
              default:  ;
            endcase
          end

          // ---- CSR instructions: immediate forms (zimm in the rs1 field)
          F3_CSRRWI, F3_CSRRSI, F3_CSRRCI: begin
            // The rs1 field is zimm, not a register: rs1_used = 0 so rename doesn't
            // look it up. op1 = zimm (imm[16:12], zero-extended by the CSR unit),
            // op2 = the CSR address (imm[11:0]). csrrsi/csrrci with zimm = 0 don't write.
            u.ctrl.fu_type            = FU_CSR;
            u.src.op1_select          = OP_SEL_IMM;
            u.src.op2_select          = OP_SEL_IMM;
            u.src.rs1_used            = 1'b0;
            u.src.rs2_used            = 1'b0;
            u.src.imm                 = {15'b0, inst[19:15], inst[31:20]};   // {zimm, CSR address}

            unique case (funct3)
              F3_CSRRWI: u.ctrl.fu_op.csr = CSR_RW;
              F3_CSRRSI: u.ctrl.fu_op.csr = CSR_RS;
              F3_CSRRCI: u.ctrl.fu_op.csr = CSR_RC;
              default:   ;
            endcase
          end

          default: u = illegal_inst(inst);
        endcase
      end

      default: u = illegal_inst(inst);
    endcase

    return u;
  endfunction

  /* verilator lint_on UNUSEDSIGNAL */
  /* verilator lint_on UNUSEDPARAM */

endpackage
