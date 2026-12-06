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
  localparam int unsigned LQ_ENTRIES   = 16;
  localparam int unsigned SQ_ENTRIES   = 16;
  localparam int unsigned FETCH_WIDTH  = 1;   // instructions per fetch packet
  localparam int unsigned COMMIT_WIDTH = 1;   // instructions committed per cycle
  localparam int unsigned WB_PORTS     = 1;   // writeback/wakeup buses (decisions §4)
  localparam int unsigned LS_PIPES     = 1;   // load/store M1/M2 pipelines (one exception/replay port each)
  localparam int unsigned MSHR_ENTRIES = 4;
  localparam int unsigned LINE_BYTES   = 64;  // L1/L2 line size
  localparam int unsigned ASID_WIDTH   = 9;   // Sv32 satp.ASID
  localparam int unsigned TL_SRC_WIDTH = 4;   // TileLink source ids (I$, D$ MSHRs, PTW)
  localparam int unsigned TL_SINK_WIDTH = 2;  // TileLink sink ids (L2 grant trackers)
  localparam int unsigned TL_BEAT_BYTES = 8;  // TileLink data beat width

  // ---- Widths derived from them
  localparam int unsigned ROB_IDX_WIDTH   = clog2_safe(ROB_ENTRIES);
  localparam int unsigned PREG_WIDTH      = clog2_safe(PREGS);
  localparam int unsigned FTQ_WIDTH       = clog2_safe(FTQ_ENTRIES);
  localparam int unsigned FT_WIDTH        = clog2_safe(FT_INSTS);
  localparam int unsigned BR_TAG_WIDTH    = clog2_safe(BR_TAGS);
  localparam int unsigned BR_MASK_WIDTH   = BR_TAGS;      // one bit per tag, not a log
  localparam int unsigned XLEN_WIDTH      = clog2_safe(XLEN);
  localparam int unsigned PHYS_ADDR_WIDTH = 34;           // Sv32
  localparam int unsigned LQ_IDX_WIDTH    = clog2_safe(LQ_ENTRIES);
  localparam int unsigned SQ_IDX_WIDTH    = clog2_safe(SQ_ENTRIES);
  localparam int unsigned MSHR_WIDTH      = clog2_safe(MSHR_ENTRIES);
  localparam int unsigned LINE_OFF_WIDTH  = clog2_safe(LINE_BYTES);
  localparam int unsigned LINE_ADDR_WIDTH = PHYS_ADDR_WIDTH - LINE_OFF_WIDTH;





  /* verilator lint_on UNUSEDSIGNAL */
  /* verilator lint_on UNUSEDPARAM */

endpackage
