// 飽和加/減（複數同時處理）— 
module SatAddSub #(
    parameter integer W_IN        = 24,      // 輸入位寬
    parameter integer W_OUT       = W_IN+1,  // 輸出位寬（通常 W_IN+1）
    parameter integer DO_SATURATE = 1        // 1=飽和, 0=截斷
)(
    input  signed [W_IN-1:0] a_r, a_i,
    input  signed [W_IN-1:0] b_r, b_i,
    input        add_not_sub,            // 1: a+b; 0: a-b
    output signed [W_OUT-1:0] o_r, o_i
);
    // 擴一位避免加/減自身溢位
    wire signed [W_IN:0] r_ext = add_not_sub ? ($signed(a_r) + $signed(b_r))
                                             : ($signed(a_r) - $signed(b_r));
    wire signed [W_IN:0] i_ext = add_not_sub ? ($signed(a_i) + $signed(b_i))
                                             : ($signed(a_i) - $signed(b_i));

    localparam signed [W_OUT-1:0] MAX_P = {1'b0, {W_OUT-1{1'b1}}};
    localparam signed [W_OUT-1:0] MIN_N = {1'b1, {W_OUT-1{1'b0}}};

    localparam integer EXTRA = (W_IN+1) - W_OUT;  // 被截掉的高位數

    wire signed [W_OUT-1:0] r_cut = r_ext[W_OUT-1:0];
    wire signed [W_OUT-1:0] i_cut = i_ext[W_OUT-1:0];

    wire sat_pos_r, sat_neg_r, sat_pos_i, sat_neg_i;
    generate
      if (EXTRA > 0) begin : g_ovf
        wire sign_r = r_ext[W_IN];
        wire sign_i = i_ext[W_IN];
        wire [EXTRA-1:0] r_hi = r_ext[W_IN:W_OUT];
        wire [EXTRA-1:0] i_hi = i_ext[W_IN:W_OUT];
        assign sat_pos_r = (sign_r==1'b0) && (|r_hi);
        assign sat_neg_r = (sign_r==1'b1) && (~&r_hi);
        assign sat_pos_i = (sign_i==1'b0) && (|i_hi);
        assign sat_neg_i = (sign_i==1'b1) && (~&i_hi);
      end else begin : g_noovf
        assign sat_pos_r = 1'b0;
        assign sat_neg_r = 1'b0;
        assign sat_pos_i = 1'b0;
        assign sat_neg_i = 1'b0;
      end
    endgenerate

    assign o_r = (DO_SATURATE && sat_pos_r) ? MAX_P :
                 (DO_SATURATE && sat_neg_r) ? MIN_N : r_cut;
    assign o_i = (DO_SATURATE && sat_pos_i) ? MAX_P :
                 (DO_SATURATE && sat_neg_i) ? MIN_N : i_cut;
endmodule
