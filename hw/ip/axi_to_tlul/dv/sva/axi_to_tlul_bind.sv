// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

// Bind the TL-UL protocol checker to the TL-UL port of the DUT, which is the host on that port
module axi_to_tlul_bind;
  bind axi_to_tlul tlul_assert #(
    .EndpointType ("Host")
  ) u_tlul_assert (
    .clk_i  (clk_i ),
    .rst_ni (rst_ni),
    .h2d    (tl_o  ),
    .d2h    (tl_i  )
  );
endmodule : axi_to_tlul_bind
