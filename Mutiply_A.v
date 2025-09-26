// ===============================================================
// Multiply.v — Twiddle 複數乘法（先累加 → 最近偶數捨入 → 飽和）
//   m_re = a_re*b_re - a_im*b_im
//   m_im = a_re*b_im + a_im*b_re
// 假設：a_* 與 b_* 皆為 Q1.(WIDTH-1)（twiddle 為 Q1.(WIDTH-1)）
// 對齊：乘積需右移 SHIFT = WIDTH-1 才回到管線 Q 格式
// ===============================================================
module Multiply_A #(
    parameter  WIDTH        = 24,
    parameter  DO_SATURATE  = 1  // 1=開啟飽和夾限；0=直接截斷
)(
    input  signed [WIDTH-1:0] a_re,
    input  signed [WIDTH-1:0] a_im,
    input  signed [WIDTH-1:0] b_re,
    input  signed [WIDTH-1:0] b_im,
    output signed [WIDTH-1:0] m_re,
    output signed [WIDTH-1:0] m_im
);
    // ---------- 1) 全精度乘法 ----------
    localparam  PROD_W = 2*WIDTH;     // 單次乘法位寬
    localparam  ACC_W  = PROD_W + 1;  // 帶號相加/相減再多留 1 位
    localparam  SHIFT  = WIDTH - 1;   // Q1.(WIDTH-1) 對齊位數

    wire signed [PROD_W-1:0] p_re0 = $signed(a_re) * $signed(b_re);
    wire signed [PROD_W-1:0] p_re1 = $signed(a_im) * $signed(b_im);
    wire signed [PROD_W-1:0] p_im0 = $signed(a_re) * $signed(b_im);
    wire signed [PROD_W-1:0] p_im1 = $signed(a_im) * $signed(b_re);

    // 先相加/相減，再統一捨入（避免「先各自截斷」的噪聲累積）
    wire signed [ACC_W-1:0] acc_re =
        $signed({p_re0[PROD_W-1], p_re0}) - $signed({p_re1[PROD_W-1], p_re1});
    wire signed [ACC_W-1:0] acc_im =
        $signed({p_im0[PROD_W-1], p_im0}) + $signed({p_im1[PROD_W-1], p_im1});

    // ---------- 2) 對稱最近偶數捨入（右移 SHIFT 位） ----------
    function automatic signed [ACC_W-1:0] round_shift_evenN;
        input signed [ACC_W-1:0] v;
        reg sgn;
        reg [ACC_W-1:0] mag, mag_shr;
        reg guard, sticky, lsb_keep, round_up;
    begin
        if (SHIFT == 0) begin
            round_shift_evenN = v;
        end else begin
            sgn = v[ACC_W-1];
            // 絕對值（對稱處理，避免正負偏置）
            mag = sgn ? (~v + {{ACC_W-1{1'b0}},1'b1}) : v;

            // 右移前的保留位與捨棄位
            mag_shr  = mag >> SHIFT;
            lsb_keep = mag_shr[0];                      // 右移後的 LSB（決定 even）
            guard    = mag[SHIFT-1];                    // guard bit
            sticky   = (SHIFT>1) ? (|mag[SHIFT-2:0]) : 1'b0; // sticky = 其餘捨棄位是否非零

            // 最近偶數：guard=1 且 (sticky=1 或 keepLSB=1) 才進位
            round_up = guard & (sticky | lsb_keep);

            mag_shr  = mag_shr + {{ACC_W-1{1'b0}}, round_up};

            // 還原符號
            round_shift_evenN = sgn ? -$signed(mag_shr) : $signed(mag_shr);
        end
    end
    endfunction

    wire signed [ACC_W-1:0] aln_re = round_shift_evenN(acc_re);
    wire signed [ACC_W-1:0] aln_im = round_shift_evenN(acc_im);

    // ---------- 3) 飽和壓回 WIDTH ----------
    localparam signed [WIDTH-1:0] MAX_P = {1'b0, {WIDTH-1{1'b1}}}; // 011..1
    localparam signed [WIDTH-1:0] MIN_N = {1'b1, {WIDTH-1{1'b0}}}; // 100..0

    function automatic signed [WIDTH-1:0] sat_to_width;
        input signed [ACC_W-1:0] v;
        reg sign_tgt;
        reg overflow;
        reg [ACC_W-WIDTH:0] hi; // 含真正符號位在內的高位群
    begin
        sign_tgt = v[WIDTH-1];
        hi       = v[ACC_W-1:WIDTH];

        // 若高位群不全等於 sign_tgt，表示超出 WIDTH 能表示的範圍
        overflow = sign_tgt ? (~&hi) : (|hi);

        if (!DO_SATURATE || !overflow) begin
            sat_to_width = v[WIDTH-1:0];
        end else begin
            sat_to_width = sign_tgt ? MIN_N : MAX_P;
        end
    end
    endfunction

    assign m_re = sat_to_width(aln_re);
    assign m_im = sat_to_width(aln_im);
endmodule
