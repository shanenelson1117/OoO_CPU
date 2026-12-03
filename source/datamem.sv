// Authors: CSE 469 teaching staff (UW Seattle)
// Data memory.  Supports reads and writes.  Data initialized to "X".  Note that this memory is little-endian:
// The value of the first double-word is Mem[0]+Mem[1]*256+Mem[2]*256*256+ ... + Mem[7]*256^7
//
// Size is the number of bytes to transfer, and memory supports any power of 2 access size up to double-word.
// However, all accesses must be aligned.  So, the address of any access of size S must be a multiple of S.


// How many bytes are in our memory?  Must be a power of two.
// Data memory covers the same range as instruction memory: DATA_MEM_BASE up to
// DATA_MEM_BASE + DATA_MEM_SIZE, matching where riscv-tests are linked.
`define DATA_MEM_SIZE	262144
`define DATA_MEM_BASE	32'h8000_0000
	
module datamem (
	input logic		[31:0]	address,
	input logic					write_enable,
	input logic					read_enable,
	input logic		[31:0]	write_data,
	input logic					clk,
	input logic		[3:0]		xfer_size,
	output logic	[31:0]	read_data
	);


	// Make sure size is a power of two and reasonable.
	initial assert((`DATA_MEM_SIZE & (`DATA_MEM_SIZE-1)) == 0 && `DATA_MEM_SIZE > 8);
	
	// Make sure accesses are reasonable.
	always_ff @(posedge clk) begin
		if (address !== 'x && (write_enable || read_enable)) begin // address or size could be all X's at startup, so ignore this case.
			assert((address & (xfer_size - 1)) == 0);	// Makes sure address is aligned.
			assert((xfer_size & (xfer_size-1)) == 0);	// Make sure size is a power of 2.
			assert(address >= `DATA_MEM_BASE && address - `DATA_MEM_BASE + xfer_size <= `DATA_MEM_SIZE);	// Make sure in bounds.
		end
	end
	
	// The data storage itself.
	logic [7:0] mem [`DATA_MEM_SIZE-1:0];
	
	// Compute a properly aligned offset into the memory array
	logic [31:0] offset, aligned_address;
	assign offset = address - `DATA_MEM_BASE;
	always_comb begin
		case (xfer_size)
		1: aligned_address = offset;
		2: aligned_address = {offset[31:1], 1'b0};
		4: aligned_address = {offset[31:2], 2'b00};
		default: aligned_address = {offset[31:2], 2'b00}; // Bad addresses forced to double-word aligned.
		endcase
	end
	
	// Handle the reads.
	integer i;
	always_comb begin
		read_data = 'x;
		if (read_enable == 1)
			for(i=0; i<xfer_size; i++)
				read_data[8*i+7 -: 8] = mem[aligned_address + i]; // 8*i+7 -: 8 means "start at 8*i+7, for 8 bits total"
	end
	
	// Handle the writes.
`ifdef VERILATOR
	// Testbench backdoor: the C++ ELF loader writes whole words (word index
	// relative to DATA_MEM_BASE) before reset is released.
	logic [31:0] mem_wr_addr;
	logic [31:0] mem_wr_data;
	logic        mem_wr_en;
`endif
	// Byte writes are unrolled: older Verilator versions reject non-blocking
	// array writes inside for loops (BLKLOOPINIT).
`ifdef VERILATOR
	logic [31:0] backdoor_address;
	assign backdoor_address = {mem_wr_addr[29:0], 2'b00};
`endif
	always_ff @(posedge clk) begin
		if (write_enable) begin
			mem[aligned_address] <= write_data[7:0];
			if (xfer_size >= 2)
				mem[aligned_address + 1] <= write_data[15:8];
			if (xfer_size >= 4) begin
				mem[aligned_address + 2] <= write_data[23:16];
				mem[aligned_address + 3] <= write_data[31:24];
			end
		end
`ifdef VERILATOR
		if (mem_wr_en) begin
			mem[backdoor_address]     <= mem_wr_data[7:0];
			mem[backdoor_address + 1] <= mem_wr_data[15:8];
			mem[backdoor_address + 2] <= mem_wr_data[23:16];
			mem[backdoor_address + 3] <= mem_wr_data[31:24];
		end
`endif
	end
endmodule
