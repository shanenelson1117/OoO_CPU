// core_cfg_pkg: structure sizes and the widths derived from them.
// Imports nothing.

package core_cfg_pkg;

  /* verilator lint_off UNUSEDPARAM */
  /* verilator lint_off UNUSEDSIGNAL */

  // Safe log
  function automatic int unsigned clog2_safe(int unsigned n);
    return (n <= 1) ? 1 : $clog2(n);
  endfunction

  // ---- Sizes 
  localparam int unsigned XLEN        = 32;
  localparam int unsigned ROB_ENTRIES = 64;
  localparam int unsigned PREGS       = 96;   
  localparam int unsigned FTQ_ENTRIES = 80;   // will need a safe compare when checking next entry
  localparam int unsigned FT_INSTS    = 1;    // 1 for now (stubbed fe)
  localparam int unsigned BR_TAGS     = 8;    // branches in flight at once

  // ---- Widths derived from them
  localparam int unsigned ROB_IDX_WIDTH   = clog2_safe(ROB_ENTRIES);
  localparam int unsigned PREG_WIDTH      = clog2_safe(PREGS);
  localparam int unsigned FTQ_WIDTH       = clog2_safe(FTQ_ENTRIES);
  localparam int unsigned FT_WIDTH        = clog2_safe(FT_INSTS);
  localparam int unsigned BR_TAG_WIDTH    = clog2_safe(BR_TAGS);
  localparam int unsigned BR_MASK_WIDTH   = BR_TAGS;      // one bit per tag, not a log
  localparam int unsigned XLEN_WIDTH      = clog2_safe(XLEN);
  localparam int unsigned PHYS_ADDR_WIDTH = 34;           // Sv32





  /* verilator lint_on UNUSEDSIGNAL */
  /* verilator lint_on UNUSEDPARAM */

endpackage
