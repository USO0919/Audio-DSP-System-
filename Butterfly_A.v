// ===============================================================
// Butterfly.v — Add/Sub (SatAddSub) + 可選 /2(捨入) + 飽和到 WIDTH
//   RH=0: TRUNC, RH=1: NEAREST-EVEN
//   DIV2_EN=1 → 做「對稱捨入 + >>>1」；DIV2_EN=0 → 直通(不縮位)
// ===============================================================
module Butterfly_A #(
    parameter WIDTH        = 24,
    parameter RH           = 0,  // 0:TRUNC, 1:NEAREST-EVEN
    parameter DO_SATURATE  = 1,  // 1=飽和
    parameter DIV2_EN      = 1   // 1=做 /2；0=不縮位
)(
    input  signed [WIDTH-1:0] x0_re, x0_im,
    input  signed [WIDTH-1:0] x1_re, x1_im,
    output signed [WIDTH-1:0] y0_re, y0_im,
    output signed [WIDTH-1:0] y1_re, y1_im
);
    // 1) 和/差以 WIDTH+1 承接（避免加/減端 wrap）
    wire signed [WIDTH:0] sum_re_ext, sum_im_ext, dif_re_ext, dif_im_ext;

    SatAddSub #(.W_IN(WIDTH), .W_OUT(WIDTH+1), .DO_SATURATE(1)) U_SUM (
        .a_r(x0_re), .a_i(x0_im),
        .b_r(x1_re), .b_i(x1_im),
        .add_not_sub(1'b1),
        .o_r(sum_re_ext), .o_i(sum_im_ext)
    );

    SatAddSub #(.W_IN(WIDTH), .W_OUT(WIDTH+1), .DO_SATURATE(1)) U_DIF (
        .a_r(x0_re), .a_i(x0_im),
        .b_r(x1_re), .b_i(x1_im),
        .add_not_sub(1'b0),
        .o_r(dif_re_ext), .o_i(dif_im_ext)
    );

    // 2) DIV2_EN=1 → 對稱捨入 + >>>1；DIV2_EN=0 → 直通
    function automatic signed [WIDTH:0] maybe_div2_round;
        input signed [WIDTH:0] v;
        reg        sgn;
        reg signed [WIDTH:0] mag, mag_add, mag_shr;
        reg        inc;
    begin
        if (DIV2_EN == 0) begin
            maybe_div2_round = v;  // 不縮位
        end else begin
            sgn = v[WIDTH];
            // 絕對值（對稱處理）
            mag = sgn ? (~v + {{WIDTH{1'b0}},1'b1}) : v;

            // RH=0:TRUNC；RH=1:NEAREST-EVEN (guard=1 & keepLSB=1 才進位)
            inc = (RH==1) ? (mag[0] & mag[1]) : 1'b0;

            mag_add = mag + {{WIDTH{1'b0}}, inc};
            mag_shr = mag_add >>> 1;                // 算術右移一位
            maybe_div2_round = sgn ? -mag_shr : mag_shr; // 還原符號
        end
    end
    endfunction

    wire signed [WIDTH:0] y0_re_ext = maybe_div2_round(sum_re_ext);
    wire signed [WIDTH:0] y0_im_ext = maybe_div2_round(sum_im_ext);
    wire signed [WIDTH:0] y1_re_ext = maybe_div2_round(dif_re_ext);
    wire signed [WIDTH:0] y1_im_ext = maybe_div2_round(dif_im_ext);

    // 3) 壓回 WIDTH（含飽和）
    localparam signed [WIDTH-1:0] MAX_P = {1'b0, {WIDTH-1{1'b1}}};
    localparam signed [WIDTH-1:0] MIN_N = {1'b1, {WIDTH-1{1'b0}}};

    function automatic signed [WIDTH-1:0] sat_to_width;
        input signed [WIDTH:0] v; // WIDTH+1
    begin
        if (!DO_SATURATE) begin
            sat_to_width = v[WIDTH-1:0];
        end else begin
            // 檢查最高兩位是否一致（代表未超界）
            if (v[WIDTH] == v[WIDTH-1]) begin
                sat_to_width = v[WIDTH-1:0];
            end else begin
                sat_to_width = (v[WIDTH-1]==1'b0) ? MAX_P : MIN_N;
            end
        end
    end
    endfunction

    assign y0_re = sat_to_width(y0_re_ext);
    assign y0_im = sat_to_width(y0_im_ext);
    assign y1_re = sat_to_width(y1_re_ext);
    assign y1_im = sat_to_width(y1_im_ext);
endmodule
