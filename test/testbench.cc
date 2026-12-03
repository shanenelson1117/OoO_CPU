// Verilator testbench for the OoO core.
//
// Loads an RV32 ELF into instruction and data memory, runs the core, and
// optionally writes a commit trace. For riscv-tests ELFs it also decides
// pass/fail by itself: it finds the RVTEST_PASS / RVTEST_FAIL instruction
// sequences in the loaded image and watches for their PCs to commit. That
// works without CSR or ecall support in the core.
//
// Usage: Vcore <elf> [--trace FILE] [--max-cycles N] [--verbose]
// Exit status: 0 PASS, 1 FAIL, 2 TIMEOUT (or no pass/fail signature), 3 error.

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iostream>
#include <map>
#include <string>
#include <vector>

#include "Vcore.h"
#include "verilated.h"

namespace {

constexpr uint32_t kMemBase = 0x80000000u;
constexpr uint32_t kMemSize = 262144u;  // must match instructmem.sv / datamem.sv
constexpr uint64_t kDefaultMaxCycles = 100000;

constexpr int kExitPass = 0;
constexpr int kExitFail = 1;
constexpr int kExitTimeout = 2;
constexpr int kExitError = 3;

// Instruction encodings used by riscv-tests' env/p/riscv_test.h.
constexpr uint32_t kLiGp1 = 0x00100193;     // li   gp, 1
constexpr uint32_t kOriGpGp1 = 0x0011e193;  // ori  gp, gp, 1
constexpr uint32_t kLiA7_93 = 0x05d00893;   // li   a7, 93
constexpr uint32_t kLiA0_0 = 0x00000513;    // li   a0, 0
constexpr uint32_t kMvA0Gp = 0x00018513;    // addi a0, gp, 0
constexpr uint32_t kEcall = 0x00000073;

struct Elf32_Ehdr {
  uint8_t e_ident[16];
  uint16_t e_type, e_machine;
  uint32_t e_version, e_entry, e_phoff, e_shoff, e_flags;
  uint16_t e_ehsize, e_phentsize, e_phnum, e_shentsize, e_shnum, e_shstrndx;
};

struct Elf32_Phdr {
  uint32_t p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz, p_flags, p_align;
};

constexpr uint32_t kPtLoad = 1;

void tick(Vcore* top) {
  top->clk = 0;
  top->eval();
  top->clk = 1;
  top->eval();
}

// Reads every PT_LOAD segment of an RV32 little-endian ELF into `image`
// (word address -> word). Returns false on error.
bool read_elf(const char* path, std::map<uint32_t, uint32_t>& image) {
  std::ifstream elf(path, std::ios::binary);
  if (!elf) {
    std::cerr << "error: cannot open ELF " << path << "\n";
    return false;
  }
  Elf32_Ehdr ehdr;
  elf.read(reinterpret_cast<char*>(&ehdr), sizeof(ehdr));
  if (!elf || std::memcmp(ehdr.e_ident, "\x7f" "ELF", 4) != 0 || ehdr.e_ident[4] != 1 ||
      ehdr.e_ident[5] != 1) {
    std::cerr << "error: " << path << " is not a 32-bit little-endian ELF\n";
    return false;
  }
  std::vector<Elf32_Phdr> phdrs(ehdr.e_phnum);
  elf.seekg(ehdr.e_phoff);
  elf.read(reinterpret_cast<char*>(phdrs.data()), ehdr.e_phnum * sizeof(Elf32_Phdr));

  for (const auto& ph : phdrs) {
    if (ph.p_type != kPtLoad || ph.p_filesz == 0) continue;
    if (ph.p_paddr < kMemBase || ph.p_paddr + ph.p_filesz > kMemBase + kMemSize) {
      std::cerr << "error: segment at 0x" << std::hex << ph.p_paddr
                << " is outside simulated memory\n";
      return false;
    }
    std::vector<uint8_t> seg(ph.p_filesz);
    elf.seekg(ph.p_offset);
    elf.read(reinterpret_cast<char*>(seg.data()), ph.p_filesz);
    for (uint32_t i = 0; i < ph.p_filesz; i += 4) {
      uint32_t word = 0;
      for (uint32_t b = 0; b < 4 && i + b < ph.p_filesz; b++) word |= uint32_t(seg[i + b]) << (8 * b);
      image[ph.p_paddr + i] = word;
    }
  }
  return true;
}

// Finds the last (highest) address where `seq` appears as consecutive words.
// The last one is wanted: the env startup code (CHECK_XLEN) also contains an
// RVTEST_PASS, while the test's own pass/fail block comes at the end.
bool find_sequence(const std::map<uint32_t, uint32_t>& image, const std::vector<uint32_t>& seq,
                   uint32_t& addr_out) {
  for (auto it = image.rbegin(); it != image.rend(); ++it) {
    const auto& [addr, word] = *it;
    if (word != seq[0]) continue;
    bool match = true;
    for (size_t k = 1; k < seq.size() && match; k++) {
      auto it = image.find(addr + 4 * k);
      match = it != image.end() && it->second == seq[k];
    }
    if (match) {
      addr_out = addr;
      return true;
    }
  }
  return false;
}

// Writes the image into the core's memories through the backdoor port.
void load_image(Vcore* top, const std::map<uint32_t, uint32_t>& image) {
  for (const auto& [addr, word] : image) {
    top->mem_wr_addr = (addr - kMemBase) >> 2;
    top->mem_wr_data = word;
    top->mem_wr_en = 1;
    tick(top);
  }
  top->mem_wr_en = 0;
}

void usage(const char* prog) {
  std::cerr << "usage: " << prog << " <elf> [--trace FILE] [--max-cycles N] [--verbose]\n";
}

}  // namespace

int main(int argc, char** argv) {
  const char* elf_path = nullptr;
  const char* trace_path = nullptr;
  uint64_t max_cycles = kDefaultMaxCycles;
  bool verbose = false;
  for (int i = 1; i < argc; i++) {
    std::string arg = argv[i];
    if (arg == "--trace" && i + 1 < argc) {
      trace_path = argv[++i];
    } else if (arg == "--max-cycles" && i + 1 < argc) {
      max_cycles = std::strtoull(argv[++i], nullptr, 0);
    } else if (arg == "--verbose") {
      verbose = true;
    } else if (arg[0] == '+') {
      // Verilator plusargs, handled by commandArgs below.
    } else if (!elf_path) {
      elf_path = argv[i];
    } else {
      usage(argv[0]);
      return kExitError;
    }
  }
  if (!elf_path) {
    usage(argv[0]);
    return kExitError;
  }

  std::map<uint32_t, uint32_t> image;
  if (!read_elf(elf_path, image)) return kExitError;

  uint32_t pass_pc = 0, fail_pc = 0;
  bool have_pass = find_sequence(image, {kLiGp1, kLiA7_93, kLiA0_0, kEcall}, pass_pc);
  bool have_fail = find_sequence(image, {kOriGpGp1, kLiA7_93, kMvA0Gp, kEcall}, fail_pc);
  if (verbose) {
    std::cout << "pass signature: " << (have_pass ? "" : "not found ") << std::hex << pass_pc
              << ", fail signature: " << (have_fail ? "" : "not found ") << fail_pc << std::dec
              << "\n";
  }

  Verilated::commandArgs(argc, argv);
  Vcore* top = new Vcore;
  load_image(top, image);

  top->reset = 1;
  for (int i = 0; i < 5; i++) tick(top);
  top->reset = 0;

  FILE* trace = trace_path ? std::fopen(trace_path, "w") : nullptr;
  if (trace_path && !trace) {
    std::cerr << "error: cannot open trace file " << trace_path << "\n";
    return kExitError;
  }

  int status = kExitTimeout;
  uint64_t cycle = 0;
  uint32_t fail_testnum = 0;
  for (; cycle < max_cycles; cycle++) {
    tick(top);
    if (!top->valid_commit_out) continue;

    const uint32_t pc = top->head_pc;
    const bool writes = top->RegWrite_out && top->rd_out != 0;
    if (trace) {
      if (writes)
        std::fprintf(trace, "core   0: 0x%08x x%-2d 0x%08x\n", pc, top->rd_out, top->WriteData_out);
      else
        std::fprintf(trace, "core   0: 0x%08x\n", pc);
    }
    if (have_pass && pc == pass_pc) {
      status = kExitPass;
      break;
    }
    if (have_fail && pc == fail_pc) {
      // ori gp, gp, 1 writes (testnum << 1) | 1
      fail_testnum = top->WriteData_out >> 1;
      status = kExitFail;
      break;
    }
  }

  if (trace) std::fclose(trace);
  top->final();
  delete top;

  switch (status) {
    case kExitPass:
      std::cout << "PASS after " << cycle << " cycles\n";
      break;
    case kExitFail:
      std::cout << "FAIL in test " << fail_testnum << " after " << cycle << " cycles\n";
      break;
    default:
      std::cout << "TIMEOUT after " << max_cycles << " cycles"
                << (have_pass ? "" : " (no RVTEST_PASS signature in this ELF)") << "\n";
  }
  return status;
}
