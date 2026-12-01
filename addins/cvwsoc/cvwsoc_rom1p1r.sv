// Synchronous ROM initialized from the build-local SPL image.
module cvwsoc_rom1p1r #(parameter ADDR_WIDTH=8, DATA_WIDTH=32,
                 PRELOAD_ENABLED=0, PRELOAD_START=0) (
  input logic clk, ce,
  input logic [ADDR_WIDTH-1:0] addr,
  output logic [DATA_WIDTH-1:0] dout
);
  bit [DATA_WIDTH-1:0] ROM [0:(1<<ADDR_WIDTH)-1];
  initial if (PRELOAD_ENABLED) begin
    for (int i=0; i<PRELOAD_START; i++) ROM[i] = '0;
    $readmemh("boot.mem", ROM, PRELOAD_START);
  end
  always_ff @(posedge clk) if (ce) dout <= ROM[addr];
endmodule
