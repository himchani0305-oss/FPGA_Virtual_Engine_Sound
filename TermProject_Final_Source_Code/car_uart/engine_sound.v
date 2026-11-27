`timescale 1ns/1ps
// BMW M5 and the previous loud synthesized engine only.
module engine_sound #(
    parameter IDLE_FILE="C:/Users/user/EV_Engine_Sound7/car_modes2/assets/cars_idle.mem",
    parameter MID_FILE="C:/Users/user/EV_Engine_Sound7/car_modes2/assets/cars_mid.mem",
    parameter HIGH_FILE="C:/Users/user/EV_Engine_Sound7/car_modes2/assets/cars_high.mem"
) (
    input wire clk100, input wire rst, input wire [15:0] rpm_in,
    input wire [11:0] throttle_in,
    input wire [3:0] mode_select, input wire sound_enable,
    output wire [7:0] pcm_u8, output wire pcm_valid,
    output wire aud_pwm
);
    wire [15:0] rpm_safe;
    wire [10:0] coast_bias;
    reg [11:0] audio_div;
    wire audio_tick=(audio_div==3124);
    always @(posedge clk100 or posedge rst)
        if(rst)audio_div<=0;
        else if(audio_tick)audio_div<=0;
        else audio_div<=audio_div+1'b1;

    engine_audio_control u_audio_control(
        .clk100(clk100),.rst(rst),.sample_tick(audio_tick),
        .rpm_in(rpm_in),.throttle_in(throttle_in),
        .rpm_audio(rpm_safe),.coast_bias(coast_bias),.overrun()
    );

    reg [3:0] active_mode;
    reg active_enable;
    reg [8:0] startup_gain;
    wire mode_changed=(active_mode!=mode_select)||(active_enable!=sound_enable);
    wire mode_commit=mode_changed&&(startup_gain==0);
    always @(posedge clk100) begin
        if(rst)begin active_mode<=0;active_enable<=0;startup_gain<=0;end
        else if(audio_tick) begin
            if(mode_changed) begin
                if(startup_gain!=0)startup_gain<=startup_gain-9'd1;
                else begin active_mode<=mode_select;active_enable<=sound_enable;end
            end else if(active_enable && startup_gain<256)startup_gain<=startup_gain+9'd1;
            else if(!active_enable)startup_gain<=0;
        end
    end

    wire [16:0] idle_step=17'd26214+({1'b0,rpm_safe}<<3);
    wire [16:0] mid_step=17'd16384+({1'b0,rpm_safe}*17'd5);
    wire [16:0] high_step=17'd16384+({1'b0,rpm_safe}*17'd3);
    reg [30:0] idle_phase,mid_phase,high_phase;
    always @(posedge clk100) begin
        if(rst)begin idle_phase<=0;mid_phase<=0;high_phase<=0;end
        else if(audio_tick) begin
            if(mode_commit)begin idle_phase<=0;mid_phase<=0;high_phase<=0;end
            else begin idle_phase<=idle_phase+idle_step;mid_phase<=mid_phase+mid_step;high_phase<=high_phase+high_step;end
        end
    end
    (* rom_style="block" *) reg signed [7:0] idle_rom[0:32767];
    (* rom_style="block" *) reg signed [7:0] mid_rom[0:32767];
    (* rom_style="block" *) reg signed [7:0] high_rom[0:32767];
    initial begin $readmemh(IDLE_FILE,idle_rom);$readmemh(MID_FILE,mid_rom);$readmemh(HIGH_FILE,high_rom);end
    wire [14:0] idle_next=idle_phase[30:16]+15'd1;
    wire [14:0] mid_next=mid_phase[30:16]+15'd1;
    wire [14:0] high_next=high_phase[30:16]+15'd1;
    reg signed [7:0] idle_rom_q,mid_rom_q,high_rom_q,idle_rom_q2,mid_rom_q2,high_rom_q2;
    reg signed [7:0] idle_hold_a,mid_hold_a,high_hold_a;
    reg signed [7:0] idle_a,idle_b,mid_a,mid_b,high_a,high_b;
    reg [7:0] idle_frac_hold,mid_frac_hold,high_frac_hold;
    reg [7:0] idle_frac1,mid_frac1,high_frac1,idle_frac2,mid_frac2,high_frac2;
    reg [7:0] idle_frac,mid_frac,high_frac;
    reg read_neighbor,tap1,tap2;
    reg [14:0] idle_neighbor_addr,mid_neighbor_addr,high_neighbor_addr;
    wire [14:0] idle_addr=read_neighbor?idle_neighbor_addr:idle_phase[30:16];
    wire [14:0] mid_addr=read_neighbor?mid_neighbor_addr:mid_phase[30:16];
    wire [14:0] high_addr=read_neighbor?high_neighbor_addr:high_phase[30:16];
    // Time-share one physical ROM read port for the two interpolation taps.
    // A complete pair arrives every 20ns; the audio sample interval is 31.25us.
    // Snapshot the second address and fraction so an audio-tick or mode change
    // between the reads cannot combine samples from different phases/profiles.
    always @(posedge clk100) begin
        if(rst)read_neighbor<=0;
        else read_neighbor<=~read_neighbor;
        if(!read_neighbor)begin
            idle_neighbor_addr<=idle_next;
            mid_neighbor_addr<=mid_next;
            high_neighbor_addr<=high_next;
            idle_frac_hold<=idle_phase[15:8];mid_frac_hold<=mid_phase[15:8];high_frac_hold<=high_phase[15:8];
        end
    end
    always @(posedge clk100) begin
        idle_rom_q<=idle_rom[idle_addr];mid_rom_q<=mid_rom[mid_addr];high_rom_q<=high_rom[high_addr];
        idle_rom_q2<=idle_rom_q;mid_rom_q2<=mid_rom_q;high_rom_q2<=high_rom_q;
        tap1<=read_neighbor;tap2<=tap1;
        idle_frac1<=read_neighbor?idle_frac_hold:idle_phase[15:8];
        mid_frac1<=read_neighbor?mid_frac_hold:mid_phase[15:8];
        high_frac1<=read_neighbor?high_frac_hold:high_phase[15:8];
        idle_frac2<=idle_frac1;mid_frac2<=mid_frac1;high_frac2<=high_frac1;
        if(!tap2)begin idle_hold_a<=idle_rom_q2;mid_hold_a<=mid_rom_q2;high_hold_a<=high_rom_q2;end
        else begin
            idle_a<=idle_hold_a;idle_b<=idle_rom_q2;idle_frac<=idle_frac2;
            mid_a<=mid_hold_a;mid_b<=mid_rom_q2;mid_frac<=mid_frac2;
            high_a<=high_hold_a;high_b<=high_rom_q2;high_frac<=high_frac2;
        end
    end
    reg signed [8:0] idle_diff,mid_diff,high_diff,idle_fraction_s1,mid_fraction_s1,high_fraction_s1;
    reg signed [17:0] idle_base_s1,mid_base_s1,high_base_s1,idle_base_s2,mid_base_s2,high_base_s2;
    reg signed [17:0] idle_product,mid_product,high_product,idle_sample_q8,mid_sample_q8,high_sample_q8;
    always @(posedge clk100 or posedge rst) begin
        if(rst) begin
            idle_diff<=0;mid_diff<=0;high_diff<=0;idle_fraction_s1<=0;mid_fraction_s1<=0;high_fraction_s1<=0;
            idle_base_s1<=0;mid_base_s1<=0;high_base_s1<=0;idle_base_s2<=0;mid_base_s2<=0;high_base_s2<=0;
            idle_product<=0;mid_product<=0;high_product<=0;idle_sample_q8<=0;mid_sample_q8<=0;high_sample_q8<=0;
        end else begin
            idle_diff<=$signed({idle_b[7],idle_b})-$signed({idle_a[7],idle_a});
            mid_diff<=$signed({mid_b[7],mid_b})-$signed({mid_a[7],mid_a});
            high_diff<=$signed({high_b[7],high_b})-$signed({high_a[7],high_a});
            idle_fraction_s1<=$signed({1'b0,idle_frac});mid_fraction_s1<=$signed({1'b0,mid_frac});high_fraction_s1<=$signed({1'b0,high_frac});
            idle_base_s1<=$signed({{10{idle_a[7]}},idle_a})<<<8;
            mid_base_s1<=$signed({{10{mid_a[7]}},mid_a})<<<8;
            high_base_s1<=$signed({{10{high_a[7]}},high_a})<<<8;
            idle_product<=idle_diff*idle_fraction_s1;mid_product<=mid_diff*mid_fraction_s1;high_product<=high_diff*high_fraction_s1;
            idle_base_s2<=idle_base_s1;mid_base_s2<=mid_base_s1;high_base_s2<=high_base_s1;
            idle_sample_q8<=idle_base_s2+idle_product;mid_sample_q8<=mid_base_s2+mid_product;high_sample_q8<=high_base_s2+high_product;
        end
    end
    wire [15:0] mix_rpm=rpm_safe+{5'd0,coast_bias};
    wire [15:0] idle_delta=rpm_safe-16'd1600,high_delta=mix_rpm-16'd3648;
    wire [8:0] idle_target=(rpm_safe<=1600)?9'd256:(rpm_safe>=3648)?9'd0:9'd256-idle_delta[11:3];
    wire [8:0] high_target=(mix_rpm<=3648)?9'd0:(mix_rpm>=5696)?9'd256:high_delta[11:3];
    reg [8:0] idle_weight,high_weight;
    wire [8:0] mid_weight=9'd256-idle_weight-high_weight;
    always @(posedge clk100 or posedge rst) begin
        if(rst)begin idle_weight<=256;high_weight<=0;end
        else if(audio_tick)begin
            if(idle_weight<idle_target)idle_weight<=idle_weight+1'b1;else if(idle_weight>idle_target)idle_weight<=idle_weight-1'b1;
            if(high_weight<high_target)high_weight<=high_weight+1'b1;else if(high_weight>high_target)high_weight<=high_weight-1'b1;
        end
    end
    reg signed [27:0] idle_weighted,mid_weighted,high_weighted;
    wire signed [29:0] mixed_sum=$signed({{2{idle_weighted[27]}},idle_weighted})+
        $signed({{2{mid_weighted[27]}},mid_weighted})+$signed({{2{high_weighted[27]}},high_weighted});
    reg signed [19:0] mixed_q8;
    reg signed [8:0] audio_sample;
    reg signed [18:0] faded_sample;
    wire signed [10:0] legacy_body;
    // Keep the original large synthetic engine exactly on the vehicle RPM.
    engine_body u_legacy_body(.clk100(clk100),.rst(rst),.rpm_in(rpm_in),.body_sample(legacy_body));
    wire signed [12:0] legacy_drive=($signed({{2{legacy_body[10]}},legacy_body})<<<1)+
        $signed({{2{legacy_body[10]}},legacy_body});
    wire signed [8:0] legacy_sample=(legacy_drive>118)?9'sd118:
        (legacy_drive < -118)?-9'sd118:legacy_drive[8:0];
    wire signed [8:0] selected_sample=(active_mode==1)?legacy_sample:audio_sample;
    // Recorded PCM stays within +/-124. Convex interpolation and weights
    // summing to 256 preserve that bound, so no gain or limiter is needed.
    always @(posedge clk100 or posedge rst)begin
        if(rst)begin idle_weighted<=0;mid_weighted<=0;high_weighted<=0;mixed_q8<=0;audio_sample<=0;faded_sample<=0;end
        else begin
            idle_weighted<=idle_sample_q8*$signed({1'b0,idle_weight});
            mid_weighted<=mid_sample_q8*$signed({1'b0,mid_weight});
            high_weighted<=high_sample_q8*$signed({1'b0,high_weight});
            mixed_q8<=mixed_sum>>>8;audio_sample<=mixed_q8>>>8;
            faded_sample<=selected_sample*$signed({1'b0,startup_gain});
        end
    end
    wire signed [10:0] centered=11'sd128+(faded_sample>>>8);
    assign pcm_u8 = centered[7:0];
    assign pcm_valid = audio_tick;
    reg [7:0] pending_duty,duty,pwm_counter;
    always @(posedge clk100 or posedge rst)begin
        if(rst)begin pending_duty<=128;duty<=128;pwm_counter<=0;end
        else begin
            pwm_counter<=pwm_counter+1'b1;
            if(audio_tick)pending_duty<=centered[7:0];
            if(pwm_counter==255)duty<=pending_duty;
        end
    end
    OBUFT u_audio_out(.I(1'b0),.T(pwm_counter<duty),.O(aud_pwm));
endmodule

module engine_body (input wire clk100, input wire rst, input wire [15:0] rpm_in, output wire signed [10:0] body_sample);

    // ========================================================
    // 1. RPM limitation
    // ========================================================

    wire [15:0] rpm_safe;

    assign rpm_safe =
        (rpm_in < 16'd800)  ? 16'd800  :
        (rpm_in > 16'd6000) ? 16'd6000 :
                              rpm_in;

    // ========================================================
    // 2. Phase accumulator
    // ========================================================

    wire [31:0] phase_step;

    // Restore the original firing-pulse rate: 55.9 Hz idle, 419.1 Hz redline.
    // All presence harmonics below are locked to this engine phase; there
    // is no independent 700+ Hz carrier or constant frequency offset.
    assign phase_step = {16'd0, rpm_safe} * 32'd3;

    reg [31:0] phase_acc;

    always @(posedge clk100 or posedge rst) begin
        if (rst)
            phase_acc <= 32'd0;
        else
            phase_acc <= phase_acc + phase_step;
    end

    // ========================================================
    // 3. 64-point waveform LUT
    // ========================================================

    function signed [7:0] body_lut;
        input [5:0] index;

        begin
            case (index)

                6'd0:  body_lut = -8'sd49;
                6'd1:  body_lut =  8'sd3;
                6'd2:  body_lut =  8'sd53;
                6'd3:  body_lut =  8'sd85;
                6'd4:  body_lut =  8'sd102;
                6'd5:  body_lut =  8'sd110;
                6'd6:  body_lut =  8'sd114;
                6'd7:  body_lut =  8'sd116;
                6'd8:  body_lut =  8'sd117;
                6'd9:  body_lut =  8'sd117;
                6'd10: body_lut =  8'sd117;
                6'd11: body_lut =  8'sd117;
                6'd12: body_lut =  8'sd117;
                6'd13: body_lut =  8'sd117;
                6'd14: body_lut =  8'sd116;
                6'd15: body_lut =  8'sd115;
                6'd16: body_lut =  8'sd113;
                6'd17: body_lut =  8'sd111;
                6'd18: body_lut =  8'sd108;
                6'd19: body_lut =  8'sd103;
                6'd20: body_lut =  8'sd95;
                6'd21: body_lut =  8'sd83;
                6'd22: body_lut =  8'sd68;
                6'd23: body_lut =  8'sd46;
                6'd24: body_lut =  8'sd21;
                6'd25: body_lut = -8'sd8;
                6'd26: body_lut = -8'sd34;
                6'd27: body_lut = -8'sd58;
                6'd28: body_lut = -8'sd74;
                6'd29: body_lut = -8'sd84;
                6'd30: body_lut = -8'sd90;
                6'd31: body_lut = -8'sd94;
                6'd32: body_lut = -8'sd94;
                6'd33: body_lut = -8'sd92;
                6'd34: body_lut = -8'sd86;
                6'd35: body_lut = -8'sd78;
                6'd36: body_lut = -8'sd62;
                6'd37: body_lut = -8'sd41;
                6'd38: body_lut = -8'sd17;
                6'd39: body_lut =  8'sd10;
                6'd40: body_lut =  8'sd33;
                6'd41: body_lut =  8'sd49;
                6'd42: body_lut =  8'sd59;
                6'd43: body_lut =  8'sd63;
                6'd44: body_lut =  8'sd59;
                6'd45: body_lut =  8'sd50;
                6'd46: body_lut =  8'sd32;
                6'd47: body_lut =  8'sd3;
                6'd48: body_lut = -8'sd34;
                6'd49: body_lut = -8'sd68;
                6'd50: body_lut = -8'sd91;
                6'd51: body_lut = -8'sd106;
                6'd52: body_lut = -8'sd113;
                6'd53: body_lut = -8'sd116;
                6'd54: body_lut = -8'sd118;
                6'd55: body_lut = -8'sd118;
                6'd56: body_lut = -8'sd119;
                6'd57: body_lut = -8'sd119;
                6'd58: body_lut = -8'sd118;
                6'd59: body_lut = -8'sd118;
                6'd60: body_lut = -8'sd116;
                6'd61: body_lut = -8'sd112;
                6'd62: body_lut = -8'sd104;
                6'd63: body_lut = -8'sd85;

                default: body_lut = 8'sd0;

            endcase
        end
    endfunction

    // Retain the low engine body while adding a quieter phase-locked fourth
    // harmonic for small speakers. The convex mix stays within signed 8-bit
    // range; interpolation still uses the registered pipeline below.
    function signed [7:0] wave_lut;
        input [5:0] index;
        reg signed [9:0] body;
        reg signed [9:0] presence;
        reg signed [9:0] mixed;
        begin
            body = $signed(body_lut(index));
            presence = $signed(body_lut({index[3:0], 2'b00}));
            mixed = (body <<< 1) + body + presence;
            wave_lut = mixed >>> 2;
        end
    endfunction

    // ========================================================
    // 4. Pipeline Stage 1
    //    Register phase index and fraction
    // ========================================================

    reg [5:0] index_s1;
    reg [7:0] frac_s1;

    always @(posedge clk100 or posedge rst) begin
        if (rst) begin
            index_s1 <= 6'd0;
            frac_s1  <= 8'd0;
        end
        else begin
            index_s1 <= phase_acc[31:26];
            frac_s1  <= phase_acc[25:18];
        end
    end

    // ========================================================
    // 5. Pipeline Stage 2
    //    Waveform table lookup
    // ========================================================

    reg signed [7:0] wave_now_s2;
    reg signed [7:0] wave_next_s2;
    reg        [7:0] frac_s2;

    always @(posedge clk100 or posedge rst) begin
        if (rst) begin
            wave_now_s2  <= 8'sd0;
            wave_next_s2 <= 8'sd0;
            frac_s2      <= 8'd0;
        end
        else begin
            wave_now_s2  <= wave_lut(index_s1);
            wave_next_s2 <= wave_lut(index_s1 + 6'd1);
            frac_s2      <= frac_s1;
        end
    end

    // ========================================================
    // 6. Pipeline Stage 3
    //    Calculate waveform difference and base
    // ========================================================

    reg signed [9:0]  diff_s3;
    reg signed [18:0] base_s3;
    reg signed [8:0]  frac_s3;

    always @(posedge clk100 or posedge rst) begin
        if (rst) begin
            diff_s3 <= 10'sd0;
            base_s3 <= 19'sd0;
            frac_s3 <= 9'sd0;
        end
        else begin

            diff_s3 <=
                $signed({
                    {2{wave_next_s2[7]}},
                    wave_next_s2
                }) -
                $signed({
                    {2{wave_now_s2[7]}},
                    wave_now_s2
                });

            base_s3 <=
                $signed({
                    {11{wave_now_s2[7]}},
                    wave_now_s2
                }) <<< 8;

            frac_s3 <= $signed({1'b0, frac_s2});

        end
    end

    // ========================================================
    // 7. Pipeline Stage 4
    //    Interpolation multiplication
    // ========================================================

    reg signed [18:0] interp_s4;
    reg signed [18:0] base_s4;

    always @(posedge clk100 or posedge rst) begin
        if (rst) begin
            interp_s4 <= 19'sd0;
            base_s4   <= 19'sd0;
        end
        else begin
            interp_s4 <= diff_s3 * frac_s3;
            base_s4   <= base_s3;
        end
    end

    // ========================================================
    // 8. Pipeline Stage 5
    //    Final interpolated waveform
    // ========================================================

    reg signed [18:0] target_q8;

    always @(posedge clk100 or posedge rst) begin
        if (rst)
            target_q8 <= 19'sd0;
        else
            target_q8 <= base_s4 + interp_s4;
    end

    // ========================================================
    // 9. Audio sample tick - 32 kHz
    // ========================================================

    reg [11:0] audio_div;

    wire audio_tick;

    assign audio_tick = (audio_div == 12'd3124);

    always @(posedge clk100 or posedge rst) begin
        if (rst)
            audio_div <= 12'd0;
        else if (audio_tick)
            audio_div <= 12'd0;
        else
            audio_div <= audio_div + 1'b1;
    end

    // ========================================================
    // 10. Audio smoothing
    //
    // Original:
    // smooth + ((target - smooth) >>> 1)
    //
    // Equivalent:
    // (target + smooth) >>> 1
    //
    // Reduces arithmetic chain from two adders
    // to one adder.
    // ========================================================

    reg signed [18:0] smooth_q8;

    wire signed [19:0] smooth_sum;
    wire signed [19:0] smooth_next;

    assign smooth_sum =
        $signed({target_q8[18], target_q8}) +
        $signed({smooth_q8[18], smooth_q8});

    assign smooth_next = smooth_sum >>> 1;

    always @(posedge clk100 or posedge rst) begin
        if (rst)
            smooth_q8 <= 19'sd0;
        else if (audio_tick)
            smooth_q8 <= smooth_next[18:0];
    end

    // ========================================================

    assign body_sample = smooth_q8 >>> 8;
endmodule

