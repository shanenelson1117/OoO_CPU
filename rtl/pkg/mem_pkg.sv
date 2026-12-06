// mem_pkg: buses between the core and the memory system: L1D ports, TLBs, the
// page-table walker, and the TileLink-C-shaped L1 <-> L2 channels (decisions §8).
// Stubs only: the fields are specified in A25 and A31.

package mem_pkg;

  import core_cfg_pkg::*;
  import isa_pkg::*;
  import uarch_pkg::*;

  /* verilator lint_off UNUSEDPARAM */
  /* verilator lint_off UNUSEDSIGNAL */

  // ---- L1D ports ----

  // LSU M1 -> L1D: start a load
  typedef struct packed {
    logic todo;  // TODO: fields
  } dc_ld_req_t;

  // L1D M2 -> LSU: hit, miss with an MSHR, or nack
  typedef struct packed {
    logic todo;  // TODO: fields
  } dc_ld_resp_t;

  // store-buffer head -> L1D: drain one committed store
  typedef struct packed {
    logic todo;  // TODO: fields
  } dc_st_req_t;

  // ---- Translation ----

  // fetch / LSU M1 -> TLB
  typedef struct packed {
    logic todo;  // TODO: fields
  } tlb_req_t;

  // TLB -> fetch / LSU M2
  typedef struct packed {
    logic todo;  // TODO: fields
  } tlb_resp_t;

  // TLB -> PTW
  typedef struct packed {
    logic todo;  // TODO: fields
  } ptw_req_t;

  // PTW -> TLB
  typedef struct packed {
    logic todo;  // TODO: fields
  } ptw_resp_t;

  // ---- TileLink-C channels (L1D <-> L2; the L1I and I/O use the A/D subset) ----

  // A: requests (Acquire, Get, Put)
  typedef struct packed {
    logic todo;  // TODO: fields
  } tl_a_t;

  // B: probes from the L2 (tied off on one core; the probe injector drives it)
  typedef struct packed {
    logic todo;  // TODO: fields
  } tl_b_t;

  // C: probe acks and releases
  typedef struct packed {
    logic todo;  // TODO: fields
  } tl_c_t;

  // D: responses and grants
  typedef struct packed {
    logic todo;  // TODO: fields
  } tl_d_t;

  // E: GrantAck
  typedef struct packed {
    logic todo;  // TODO: fields
  } tl_e_t;

  /* verilator lint_on UNUSEDSIGNAL */
  /* verilator lint_on UNUSEDPARAM */

endpackage
