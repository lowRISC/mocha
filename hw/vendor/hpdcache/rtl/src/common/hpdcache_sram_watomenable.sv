/*
 *  Creation Date : December, 2025
 *  Description   : Wrapper for 1RW SRAM macros implementing a write atom enable
 */
module hpdcache_sram_watomenable
#(
    parameter int unsigned ADDR_SIZE = 0,
    parameter int unsigned DATA_SIZE = 0,
    parameter int unsigned DEPTH = 2**ADDR_SIZE,
    parameter int unsigned ATOM_SIZE = DATA_SIZE >= 8 ? 8 : DATA_SIZE
)
(
    input  logic                                         clk,
    input  logic                                         rst_n,
    input  logic                                         cs,
    input  logic                                         we,
    input  logic [ADDR_SIZE-1:0]                         addr,
    input  logic [DATA_SIZE-1:0]                         wdata,
    input  logic [(DATA_SIZE+ATOM_SIZE-1)/ATOM_SIZE-1:0] watomenable,
    output logic [DATA_SIZE-1:0]                         rdata,

    // RAM config ports
    input  prim_ram_1p_pkg::ram_1p_cfg_t     cfg_i,
    output prim_ram_1p_pkg::ram_1p_cfg_rsp_t cfg_rsp_o
);

    // Bit write mask
    // This may be wider than DATA_SIZE if it is not divisible by ATOM_SIZE
    logic [$bits(watomenable)*ATOM_SIZE-1:0] wmask;

    // Convert atom write enable to bit write enable
    always_comb begin
        for (int i = 0; i < $bits(watomenable); ++i) begin
            wmask[i*ATOM_SIZE +: ATOM_SIZE] = {ATOM_SIZE{watomenable[i]}};
        end
    end

    prim_ram_1p #(
        .Width           ( DATA_SIZE ),
        .Depth           ( DEPTH     ),
        .DataBitsPerMask ( ATOM_SIZE )
    ) ram_i (
        .clk_i     (clk),
        .rst_ni    (rst_n),
        .req_i     (cs),
        .write_i   (we),
        .wmask_i   (wmask),
        .wdata_i   (wdata),
        .addr_i    (addr),
        .rdata_o   (rdata),
        .cfg_i     (cfg_i),
        .cfg_rsp_o (cfg_rsp_o)
    );

endmodule : hpdcache_sram_watomenable
