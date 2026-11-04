`timescale 1ns/1ps

// Synthesizable FPGA-side tester for the ASIC's 22-pin byte protocol.
module lstm16x_fpga_bist (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       begin_test,
    output wire       asic_clk,
    output reg        asic_rst_n,
    output reg        asic_cmd_valid,
    output reg  [7:0] asic_cmd_data,
    input  wire       asic_rsp_valid,
    input  wire [7:0] asic_rsp_data,
    output reg        test_done,
    output reg        test_pass
);
    localparam [4:0]
        ST_IDLE       = 5'd0,
        ST_RESET      = 5'd1,
        ST_SIG_SEND   = 5'd2,
        ST_SIG_CHECK  = 5'd3,
        ST_H_CMD      = 5'd4,
        ST_H_DATA     = 5'd5,
        ST_C_CMD      = 5'd6,
        ST_C_DATA     = 5'd7,
        ST_Y_CMD      = 5'd8,
        ST_Y_DATA     = 5'd9,
        ST_START      = 5'd10,
        ST_WAIT_DONE  = 5'd11,
        ST_READ_H     = 5'd12,
        ST_CHECK_H    = 5'd13,
        ST_READ_C     = 5'd14,
        ST_CHECK_C    = 5'd15,
        ST_FINISH     = 5'd16;

    reg [4:0] state;
    reg [2:0] reset_count;
    reg [3:0] lane;
    reg [2:0] input_index;

    assign asic_clk = clk;

    function signed [7:0] input_value;
        input [2:0] index;
        begin
            case (index)
                0: input_value =  8'sd47;
                1: input_value = -8'sd45;
                2: input_value =  8'sd36;
                3: input_value = -8'sd42;
                4: input_value =  8'sd14;
                5: input_value =  8'sd25;
                6: input_value = -8'sd22;
                default: input_value = 8'sd38;
            endcase
        end
    endfunction

    function signed [7:0] expected_h;
        input [3:0] index;
        begin
            case (index)
                0,1,2,3,4,6,10,12: expected_h = -8'sd5;
                15: expected_h = 8'sd4;
                default: expected_h = 8'sd0;
            endcase
        end
    endfunction

    function signed [7:0] expected_c;
        input [3:0] index;
        begin
            case (index)
                0,4: expected_c = -8'sd4;
                1: expected_c = -8'sd3;
                2,6,10: expected_c = -8'sd2;
                3,12: expected_c = -8'sd1;
                5,8: expected_c = 8'sd0;
                7: expected_c = 8'sd2;
                9: expected_c = 8'sd4;
                11: expected_c = 8'sd6;
                13: expected_c = 8'sd7;
                14: expected_c = 8'sd1;
                default: expected_c = 8'sd14;
            endcase
        end
    endfunction

    always @(*) begin
        asic_cmd_valid = 1'b0;
        asic_cmd_data = 8'd0;
        case (state)
            ST_SIG_SEND: begin asic_cmd_valid = 1'b1; asic_cmd_data = 8'hA8; end
            ST_H_CMD: begin asic_cmd_valid = 1'b1; asic_cmd_data = 8'h10 | lane; end
            ST_H_DATA: begin asic_cmd_valid = 1'b1; asic_cmd_data = lane - 8; end
            ST_C_CMD: begin asic_cmd_valid = 1'b1; asic_cmd_data = 8'h20 | lane; end
            ST_C_DATA: begin asic_cmd_valid = 1'b1; asic_cmd_data = (lane << 1) - 15; end
            ST_Y_CMD: begin asic_cmd_valid = 1'b1; asic_cmd_data = input_index; end
            ST_Y_DATA: begin asic_cmd_valid = 1'b1; asic_cmd_data = input_value(input_index); end
            ST_START: begin asic_cmd_valid = 1'b1; asic_cmd_data = 8'h30; end
            ST_READ_H: begin asic_cmd_valid = 1'b1; asic_cmd_data = 8'h40 | lane; end
            ST_READ_C: begin asic_cmd_valid = 1'b1; asic_cmd_data = 8'h50 | lane; end
            default: begin end
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE;
            reset_count <= 0;
            lane <= 0;
            input_index <= 0;
            asic_rst_n <= 1'b0;
            test_done <= 1'b0;
            test_pass <= 1'b0;
        end else begin
            case (state)
                ST_IDLE: if (begin_test) begin
                    asic_rst_n <= 1'b0;
                    reset_count <= 0;
                    test_done <= 1'b0;
                    test_pass <= 1'b1;
                    state <= ST_RESET;
                end
                ST_RESET: if (reset_count == 3) begin
                    asic_rst_n <= 1'b1;
                    state <= ST_SIG_SEND;
                end else reset_count <= reset_count + 1'b1;
                ST_SIG_SEND: state <= ST_SIG_CHECK;
                ST_SIG_CHECK: begin
                    if (!asic_rsp_valid || asic_rsp_data != 8'hA8)
                        test_pass <= 1'b0;
                    lane <= 0;
                    state <= ST_H_CMD;
                end
                ST_H_CMD: state <= ST_H_DATA;
                ST_H_DATA: state <= ST_C_CMD;
                ST_C_CMD: state <= ST_C_DATA;
                ST_C_DATA: if (lane == 15) begin
                    lane <= 0;
                    input_index <= 0;
                    state <= ST_Y_CMD;
                end else begin
                    lane <= lane + 1'b1;
                    state <= ST_H_CMD;
                end
                ST_Y_CMD: state <= ST_Y_DATA;
                ST_Y_DATA: if (input_index == 7) state <= ST_START;
                           else begin
                               input_index <= input_index + 1'b1;
                               state <= ST_Y_CMD;
                           end
                ST_START: state <= ST_WAIT_DONE;
                ST_WAIT_DONE: if (asic_rsp_valid) begin
                    if (asic_rsp_data != 8'hD0) test_pass <= 1'b0;
                    lane <= 0;
                    state <= ST_READ_H;
                end
                ST_READ_H: state <= ST_CHECK_H;
                ST_CHECK_H: begin
                    if (!asic_rsp_valid || $signed(asic_rsp_data) != expected_h(lane))
                        test_pass <= 1'b0;
                    state <= ST_READ_C;
                end
                ST_READ_C: state <= ST_CHECK_C;
                ST_CHECK_C: begin
                    if (!asic_rsp_valid || $signed(asic_rsp_data) != expected_c(lane))
                        test_pass <= 1'b0;
                    if (lane == 15) state <= ST_FINISH;
                    else begin
                        lane <= lane + 1'b1;
                        state <= ST_READ_H;
                    end
                end
                ST_FINISH: begin
                    test_done <= 1'b1;
                    state <= ST_IDLE;
                end
                default: state <= ST_IDLE;
            endcase
        end
    end
endmodule
