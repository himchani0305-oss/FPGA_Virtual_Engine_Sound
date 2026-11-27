`timescale 1ns/1ps

// Digital-only end-to-end test. Analog XADC conversions are replaced below.
module tb_vehicle_top;
    reg clk100 = 0;
    always #5 clk100 = ~clk100;
    reg btn_brake=0;
    reg btn_reset = 0; // Also check the power-on reset with no button press.
    wire [3:0] red, green, blue;
    wire hsync, vsync, aud_pwm, uart_tx;
    wire [15:0] led;
    wire [6:0] seg;
    wire [7:0] an;
    wire dp;
    reg [15:0] sw=16'h8000;
    wire legacy_ref_pwm;
    engine_sound_reference legacy_reference(.clk100(clk100),.rst(dut.rst),.rpm_in(dut.rpm),.aud_pwm(legacy_ref_pwm));
    top_rpm_test2 #(.SW_DEBOUNCE_CYCLES(16),.BRAKE_DEBOUNCE_CYCLES(16)) dut (
        .clk100(clk100), .btn_reset(btn_reset), .btn_brake(btn_brake), .sw(sw), .vauxp3(1'b0), .vauxn3(1'b0),
        .vgaRed(red), .vgaGreen(green), .vgaBlue(blue),
        .hsync(hsync), .vsync(vsync), .led(led), .seg(seg), .an(an),
        .dp(dp), .aud_pwm(aud_pwm), .uart_tx(uart_tx)
    );

    integer uart_checked=0;
    reg [7:0] uart_expected;
    integer uart_bit;
    reg uart_aborted=0;
    always @(posedge dut.rst) uart_aborted=1;
    always @(posedge clk100)
        if(!dut.rst && dut.pcm_valid && dut.u_uart.remaining==0)
            uart_expected=dut.pcm_u8;
    always begin
        @(negedge uart_tx);
        if(!dut.rst) begin
            uart_aborted=0;
            #1085;
            if(!uart_aborted && uart_tx!==0)$fatal(1,"Integrated UART start");
            for(uart_bit=0;uart_bit<8;uart_bit=uart_bit+1)begin
                #2170;
                if(!uart_aborted && uart_tx!==uart_expected[uart_bit])$fatal(1,"PCM mismatch on UART");
            end
            #2170;
            if(!uart_aborted && uart_tx!==1)$fatal(1,"Integrated UART stop");
            if(!uart_aborted) uart_checked=uart_checked+1;
        end
    end
    reg [6:0] fast_count = 0;
    wire fast_tick = (fast_count == 127);
    always @(posedge clk100)
        if (dut.rst) fast_count <= 0;
        else fast_count <= fast_count + 1'b1;

    integer released_cycles = 0;
    reg [7:0] last_duty = 128;
    reg [7:0] last_counter = 0;
    integer complete_pwm_frames = 0;
    always @(negedge clk100) begin
        if (dut.rst) begin
            last_duty = 128;
            last_counter = 0;
            released_cycles = 0;
        end else begin
            if ($signed(dut.u_engine_sound.legacy_sample) !== $signed(legacy_reference.limited_sample))
                $fatal(1,"Second mode does not match the pre-recording loud engine waveform");
            if (dut.u_engine_sound.idle_weight > 256 ||
                dut.u_engine_sound.high_weight > 256 ||
                ({1'b0,dut.u_engine_sound.idle_weight} +
                 {1'b0,dut.u_engine_sound.high_weight}) > 256)
                $fatal(1, "Crossfade weights invalid");
            if (dut.u_engine_sound.centered < 4 || dut.u_engine_sound.centered > 252)
                $fatal(1, "Waveform exceeded PWM headroom before conversion");
            if (dut.u_engine_sound.duty < 4 || dut.u_engine_sound.duty > 252)
                $fatal(1, "PWM duty outside 4..252");
            if (dut.u_engine_sound.duty != last_duty && last_counter != 255)
                $fatal(1, "PWM duty changed mid-frame");
            if (aud_pwm !== 1'b0 && aud_pwm !== 1'bz)
                $fatal(1, "Audio pin is not open-drain");
            if (dut.u_engine_sound.pwm_counter == 0) released_cycles = 0;
            if (aud_pwm === 1'bz) released_cycles = released_cycles + 1;
            if (dut.u_engine_sound.pwm_counter == 255) begin
                if (released_cycles != dut.u_engine_sound.duty)
                    $fatal(1, "PWM pulse width does not match duty");
                complete_pwm_frames = complete_pwm_frames + 1;
            end
            last_duty = dut.u_engine_sound.duty;
            last_counter = dut.u_engine_sound.pwm_counter;
        end
    end

    integer pixels = 0, visible = 0, hlow = 0, vlow = 0, white = 0, speed_pixels=0, rpm_pixels=0;
    reg frame_started = 0;
    reg frame_checked = 0;
    always @(negedge clk100) begin
        if (dut.rst) begin
            frame_started = 0;
            frame_checked = 0;
            pixels = 0; visible = 0; hlow = 0; vlow = 0; white = 0;speed_pixels=0;rpm_pixels=0;
        end else if (dut.pixel_tick) begin
            if (dut.pixel_x == 0 && dut.pixel_y == 0) begin
                if (frame_started && !frame_checked) begin
                    if (pixels != 420000 || visible != 307200 ||
                        hlow != 50400 || vlow != 1600 || white == 0 || speed_pixels==0 || rpm_pixels==0)
                        $fatal(1, "VGA frame counts incorrect: %d %d %d %d %d",
                               pixels, visible, hlow, vlow, white);
                    frame_checked = 1;
                    $display("PASS: VGA 800x525 totals, 640x480 active, sync widths, left speed and right RPM pixels");
                end
                frame_started = 1;
            end
            if (frame_started && !frame_checked) begin
                pixels = pixels + 1;
                if (dut.video_on) visible = visible + 1;
                if (!hsync) hlow = hlow + 1;
                if (!vsync) vlow = vlow + 1;
                if ({red,green,blue} == 12'hfff) white = white + 1;
                if(dut.pixel_y>=223 && dut.pixel_y<265 && {red,green,blue}==12'hfff)begin
                    if(dut.pixel_x>=130 && dut.pixel_x<270)speed_pixels=speed_pixels+1;
                    if(dut.pixel_x>=365 && dut.pixel_x<515)rpm_pixels=rpm_pixels+1;
                end
            end
            if (!dut.video_on && {red,green,blue} !== 12'h000)
                $fatal(1, "RGB is not blank outside active video");
        end
    end

    reg [30:0] chosen_phase;
    integer expected_q8, sample_a, sample_b, address_a, address_b;
    task check_interpolation;
        input integer mode_number, bank, index, fraction;
        begin
            chosen_phase=(index<<16)|(fraction<<8);
            force dut.u_engine_sound.idle_phase=chosen_phase;
            force dut.u_engine_sound.mid_phase=chosen_phase;
            force dut.u_engine_sound.high_phase=chosen_phase;
            address_a=mode_number*32768+index;
            address_b=mode_number*32768+(index+1)%32768;
            case(bank)
                0: begin
                    force dut.u_engine_sound.idle_weight=256;
                    force dut.u_engine_sound.high_weight=0;
                    sample_a=$signed(dut.u_engine_sound.idle_rom[address_a]);
                    sample_b=$signed(dut.u_engine_sound.idle_rom[address_b]);
                end
                1: begin
                    force dut.u_engine_sound.idle_weight=0;
                    force dut.u_engine_sound.high_weight=0;
                    sample_a=$signed(dut.u_engine_sound.mid_rom[address_a]);
                    sample_b=$signed(dut.u_engine_sound.mid_rom[address_b]);
                end
                2: begin
                    force dut.u_engine_sound.idle_weight=0;
                    force dut.u_engine_sound.high_weight=256;
                    sample_a=$signed(dut.u_engine_sound.high_rom[address_a]);
                    sample_b=$signed(dut.u_engine_sound.high_rom[address_b]);
                end
            endcase
            expected_q8=sample_a*256+(sample_b-sample_a)*fraction;
            repeat(24) @(negedge clk100);
            if($isunknown(dut.u_engine_sound.mixed_q8) ||
                $signed(dut.u_engine_sound.mixed_q8)!=expected_q8)
                $fatal(1,"Real profile interpolation/wrap failed mode=%0d bank=%0d index=%0d got=%0d expected=%0d",
                    mode_number,bank,index,$signed(dut.u_engine_sound.mixed_q8),expected_q8);
            release dut.u_engine_sound.idle_phase;
            release dut.u_engine_sound.mid_phase;
            release dut.u_engine_sound.high_phase;
            release dut.u_engine_sound.idle_weight;
            release dut.u_engine_sound.high_weight;
        end
    endtask

    reg signed [19:0] forced_mix;
    task check_unclipped;
        input integer value;
        begin
            forced_mix=value*256;
            force dut.u_engine_sound.mixed_q8=forced_mix;
            force dut.u_engine_sound.startup_gain=256;
            repeat(16) @(negedge clk100);
            if($signed(dut.u_engine_sound.centered)!=128+value)
                $fatal(1,"PCM amplitude changed or clipped: %0d",value);
            release dut.u_engine_sound.mixed_q8;
            release dut.u_engine_sound.startup_gain;
        end
    endtask

    integer mode_number, bank_number, rom_index, max_pcm;
    integer last_hash, this_hash;
    task check_switches_and_profiles;
        begin
            // Audio ticks are accelerated only for the switch/fade unit checks.
            force dut.u_engine_sound.audio_tick=1;
            sw=16'h8000;
            repeat(800) @(negedge clk100);
            // A pulse shorter than the debounce interval must be rejected.
            sw=16'h4000;
            repeat(5) @(negedge clk100);
            sw=16'h8000;
            repeat(40) @(negedge clk100);
            if(dut.selected_mode!==0) $fatal(1,"Switch bounce was not rejected");
            last_hash=0;
            for(mode_number=0;mode_number<1;mode_number=mode_number+1) begin
                sw=16'h8000>>mode_number;
                repeat(800) @(negedge clk100);
                if(!dut.mode_enabled || dut.selected_mode!==mode_number ||
                    dut.u_engine_sound.active_mode!==mode_number ||
                    !dut.u_engine_sound.active_enable || dut.u_engine_sound.startup_gain!=256)
                    $fatal(1,"Switch mapping/fade failed mode=%0d",mode_number);
                this_hash=0;
                for(rom_index=0;rom_index<32768;rom_index=rom_index+1) begin
                    max_pcm=$signed(dut.u_engine_sound.idle_rom[mode_number*32768+rom_index]);
                    if(max_pcm < -124 || max_pcm > 124) $fatal(1,"Idle PCM overrange");
                    this_hash=this_hash+max_pcm*(rom_index%97+1);
                    max_pcm=$signed(dut.u_engine_sound.mid_rom[mode_number*32768+rom_index]);
                    if(max_pcm < -124 || max_pcm > 124) $fatal(1,"Mid PCM overrange");
                    max_pcm=$signed(dut.u_engine_sound.high_rom[mode_number*32768+rom_index]);
                    if(max_pcm < -124 || max_pcm > 124) $fatal(1,"High PCM overrange");
                end
                if(mode_number>0 && this_hash==last_hash) $fatal(1,"Duplicated adjacent profile");
                last_hash=this_hash;
                for(bank_number=0;bank_number<3;bank_number=bank_number+1) begin
                    check_interpolation(mode_number,bank_number,0,0);
                    check_interpolation(mode_number,bank_number,12345,73);
                    check_interpolation(mode_number,bank_number,32767,128);
                end
                $display("PASS: mode %0d SW%0d, three genuine ROM banks and loop wrap",mode_number,15-mode_number);
            end
            sw=16'h4000;
            repeat(800) @(negedge clk100);
            if(dut.selected_mode!==1 || dut.u_engine_sound.active_mode!==1 ||
                dut.u_engine_sound.startup_gain!=256 ||
                dut.u_mode_label.text_line!=="      SYNTH ENGINE      ")
                $fatal(1,"SW14/U11 synthesized engine mode failed");
            sw=16'hffff;
            repeat(800) @(negedge clk100);
            if(dut.selected_mode!==0 || dut.u_engine_sound.active_mode!==0)
                $fatal(1,"SW15/V10 priority failed");
            sw=0;
            repeat(1024) @(negedge clk100);
            if(dut.mode_enabled || dut.u_engine_sound.startup_gain!=0 || dut.u_engine_sound.duty!=128)
                $fatal(1,"All switches off did not mute");
            sw=16'h3fff;
            repeat(1024) @(negedge clk100);
            if(dut.mode_enabled || dut.u_engine_sound.duty!=128)
                $fatal(1,"Deleted SW0..SW13 modes still active");
            sw=16'h8000;
            repeat(800) @(negedge clk100);
            release dut.u_engine_sound.audio_tick;
            $display("PASS: switch debounce, priority, all-off mute and mode fade");
        end
    endtask

    reg [15:0] audio_rpm;
    reg [30:0] expected_phase;
    integer cycles, signal_samples, sum_square, v;
    task check_playback;
        input [15:0] rpm;
        input integer expected_idle_step, expected_mid_step, expected_high_step;
        begin
            audio_rpm=rpm;
            force dut.rpm=audio_rpm;
            #1;
            if(dut.u_engine_sound.idle_step!=expected_idle_step ||
                dut.u_engine_sound.mid_step!=expected_mid_step ||
                dut.u_engine_sound.high_step!=expected_high_step)
                $fatal(1,"Playback-rate/RPM clamp incorrect");
            while(dut.u_engine_sound.startup_gain!=256) @(negedge clk100);
            sum_square=0;signal_samples=0;
            for(cycles=0;cycles<1250000;cycles=cycles+1) begin
                @(negedge clk100);
                if(dut.u_engine_sound.audio_tick) begin
                    v=dut.u_engine_sound.pending_duty-128;
                    sum_square=sum_square+v*v;
                    signal_samples=signal_samples+1;
                end
            end
            if(signal_samples<100 || sum_square<signal_samples*25)
                $fatal(1,"Real audio missing or nearly silent");
            if(dut.u_engine_sound.active_mode==1 && sum_square<signal_samples*5625)
                $fatal(1,"Restored synthesized engine is not at its original loud level");
            if(dut.u_engine_sound.idle_weight!=dut.u_engine_sound.idle_target ||
                dut.u_engine_sound.high_weight!=dut.u_engine_sound.high_target)
                $fatal(1,"RPM crossfade did not settle");
            $display("PASS: RPM=%0d weights=%0d/%0d/%0d RMS=%0.2f counts, no overdrive",
                rpm,dut.u_engine_sound.idle_weight,dut.u_engine_sound.mid_weight,
                dut.u_engine_sound.high_weight,$sqrt(1.0*sum_square/signal_samples));
            release dut.rpm;
        end
    endtask

    task run_recorded_audio_tests;
        begin
            check_switches_and_profiles;
            check_unclipped(-124);check_unclipped(-64);check_unclipped(-1);
            check_unclipped(0);check_unclipped(1);check_unclipped(31);
            check_unclipped(64);check_unclipped(124);
            $display("PASS: linear unchanged amplitude -124..124, PWM 4..252, no limiter");
            btn_reset=1;
            repeat(8) @(negedge clk100);
            btn_reset=0;
            repeat(24) @(negedge clk100);
            while(dut.u_engine_sound.startup_gain!=256) @(negedge clk100);
            force dut.u_engine_sound.idle_phase=31'h7ffff000;
            @(negedge clk100);
            release dut.u_engine_sound.idle_phase;
            while(!dut.u_engine_sound.audio_tick) @(negedge clk100);
            expected_phase=dut.u_engine_sound.idle_phase+dut.u_engine_sound.idle_step;
            @(negedge clk100);
            if(dut.u_engine_sound.idle_phase!==expected_phase)
                $fatal(1,"PCM phase accumulator wrap failed");
            check_playback(0,32614,20384,18784);
            check_playback(3648,55398,34624,27328);
            check_playback(65535,74214,46384,34384);
            sw=16'h4000;
            while(dut.u_engine_sound.active_mode!=1 || dut.u_engine_sound.startup_gain!=256) @(negedge clk100);
            check_playback(800,32614,20384,18784);
            check_playback(6000,74214,46384,34384);
            $display("PASS: second mode matches original pre-recording synthesis, audible RMS at idle and redline");
        end
    endtask

    integer wait_cycles;
    initial begin
        repeat (32) @(negedge clk100);
        if (dut.rpm !== 800 || dut.gear !== 1)
            $fatal(1, "Power-up reset did not initialize RPM/gear");
        check_switches_and_profiles;
        check_unclipped(-124);check_unclipped(0);check_unclipped(124);
        // Exercise actual top-level throttle -> RPM -> gear wiring.
        force dut.tick_10ms = fast_tick;
        btn_reset = 1;
        repeat (8) @(negedge clk100);
        btn_reset = 0;
        dut.u_xadc_wrapper.u_xadc_wiz_0.adc_code = 3970;
        wait_cycles = 0;
        while (dut.gear != 6 && wait_cycles < 500000) begin
            @(negedge clk100);
            if (dut.rpm < 800 || dut.rpm > 6000 || dut.gear < 1 || dut.gear > 6)
                $fatal(1, "Powertrain values out of range");
            wait_cycles = wait_cycles + 1;
        end
        if (dut.gear != 6) $fatal(1, "Full throttle did not reach gear 6");
        $display("PASS: throttle -> RPM -> upshifts to gear 6");
        wait_cycles = 0;
        while (dut.rpm != 6000 && wait_cycles < 1000000) begin
            @(negedge clk100);
            if (dut.shift_pulse || dut.gear != 6)
                $fatal(1,"Unexpected shift after reaching gear 6");
            wait_cycles=wait_cycles+1;
        end
        if (dut.rpm != 6000) $fatal(1,"Gear 6 did not reach redline");
        repeat (50000) begin
            @(negedge clk100);
            if (dut.shift_pulse || dut.gear != 6 || dut.rpm != 6000)
                $fatal(1,"Repeated shift/RPM drop at gear 6 redline");
        end
        $display("PASS: sustained gear 6 / 6000 RPM, no further shift pulses or RPM drops");
        if(dut.speed_kmh!=180) $fatal(1,"Full throttle did not reach speed limit");
        dut.u_xadc_wrapper.u_xadc_wiz_0.adc_code = 0;
        wait_cycles=0;
        while(dut.throttle>128 && wait_cycles<500000)begin @(negedge clk100);wait_cycles=wait_cycles+1;end
        repeat(25600) @(negedge clk100);
        if(dut.speed_q8==0 || dut.speed_kmh>=180) $fatal(1,"Throttle release did not coast");
        btn_brake=1;
        wait_cycles = 0;
        while ((dut.gear != 1 || dut.rpm != 800 || dut.speed_q8 != 0) && wait_cycles < 500000) begin
            @(negedge clk100);
            wait_cycles = wait_cycles + 1;
        end
        if (dut.gear != 1 || dut.rpm != 800)
            $fatal(1, "Released throttle did not return to gear 1 / idle");
        if(!dut.brake_active || !led[15]) $fatal(1,"Brake button/LED not connected");
        $display("PASS: accelerator coasting then P18 brake -> speed zero, first gear, idle RPM 800");
        wait (frame_checked);
        if (complete_pwm_frames < 100) $fatal(1, "Too few PWM frames checked");
        if(uart_checked<100)$fatal(1,"Insufficient UART samples");
        $display("UART_AUDIO_PCM_TESTS_PASSED samples=%0d",uart_checked);
        $display("VEHICLE_TOP_TESTS_PASSED");
        $display("TWO_MODES_ALL_TESTS_PASSED frames=%0d", complete_pwm_frames);
        $finish;
    end
    initial begin
        #160000000;
        $fatal(1, "Simulation timeout");
    end
endmodule

// Test-only DRP stimulus; real builds use the existing generated XADC IP.
module xadc_wiz_0 (
    input dclk_in, reset_in, vauxp3, vauxn3, vp_in, vn_in,
    input [6:0] daddr_in,
    input den_in, dwe_in,
    input [15:0] di_in,
    output reg [15:0] do_out = 0,
    output reg drdy_out = 0,
    output reg eoc_out = 0,
    output [4:0] channel_out
);
    reg [11:0] adc_code = 0;
    assign channel_out = 5'h13;
    always @(posedge dclk_in) begin
        if (reset_in) begin
            do_out <= 0;
            drdy_out <= 0;
            eoc_out <= 0;
        end else begin
            eoc_out <= ~eoc_out;
            drdy_out <= den_in;
            if (den_in) do_out <= {adc_code, 4'b0};
        end
    end
endmodule



`timescale 1ns / 1ps

// ============================================================
// Project : FPGA EV Virtual Engine Sound
// Board   : Nexys A7-100T
// File    : engine_sound.v
//
// Features:
// - Low RPM-dependent engine pulses, without a fixed high-pitched carrier
// - 64-point waveform LUT
// - Linear interpolation
// - Pipelined audio processing
// - 32 kHz audio update
// - 390.625 kHz PWM
// - Open-drain audio output
// - Body/presence harmonic blend and 3x drive, saturated at +/-118
// - PWM duty limited to 10..246
// ============================================================

module engine_sound_reference (
    input  wire        clk100,
    input  wire        rst,
    input  wire [15:0] rpm_in,
    output wire        aud_pwm
);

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
    // 11. Convert audio sample to PWM duty
    // ========================================================

    wire signed [10:0] audio_sample;
    wire signed [12:0] gained_sample;
    reg  signed [10:0] limited_sample;
    wire signed [10:0] centered;

    assign audio_sample = smooth_q8 >>> 8;
    assign gained_sample =
        ($signed({{2{audio_sample[10]}}, audio_sample}) <<< 1) +
        $signed({{2{audio_sample[10]}}, audio_sample});

    // Saturate before narrowing: do not let amplified samples wrap modulo 256.
    always @(*) begin
        if (gained_sample > 13'sd118)
            limited_sample = 11'sd118;
        else if (gained_sample < -13'sd118)
            limited_sample = -11'sd118;
        else
            limited_sample = gained_sample[10:0];
    end
    assign centered = 11'sd128 + limited_sample;

    reg [7:0] duty;
    reg [7:0] pending_duty;

    always @(posedge clk100 or posedge rst) begin
        if (rst)
            pending_duty <= 8'd128;
        else if (audio_tick)
            pending_duty <= centered[7:0];
    end

    // ========================================================
    // 12. PWM carrier - 390.625 kHz
    // ========================================================

    reg [7:0] pwm_counter;

    // Commit a sample at the end of a PWM frame to avoid partial pulses.
    always @(posedge clk100 or posedge rst) begin
        if (rst)
            duty <= 8'd128;
        else if (pwm_counter == 8'd255)
            duty <= pending_duty;
    end

    always @(posedge clk100 or posedge rst) begin
        if (rst)
            pwm_counter <= 8'd0;
        else
            pwm_counter <= pwm_counter + 1'b1;
    end

    wire pwm_release;

    assign pwm_release = (pwm_counter < duty);

    // ========================================================
    // 13. Open-drain audio output
    // ========================================================

    OBUFT u_audio_out (
        .I (1'b0),
        .T (pwm_release),
        .O (aud_pwm)
    );

endmodule


