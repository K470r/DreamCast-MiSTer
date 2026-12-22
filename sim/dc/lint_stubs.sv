// Stand-ins for the Altera IP and the clock switch, only for sim/dc/lint.sh (Verilator lint of the whole core).
module pll(input refclk, input rst, output outclk_0, output locked); assign outclk_0 = refclk; assign locked = 1'b1; endmodule
module cpu_clk(input clk_50, input [1:0] sel, input hold, output clk_cpu, output busy, output [8:0] pclk_num);
 assign clk_cpu = clk_50; assign busy = 1'b0; assign pclk_num = 9'd275; endmodule
module altddio_out #(parameter extend_oe_disable="", intended_device_family="", invert_output="", lpm_hint="", lpm_type="", oe_reg="", power_up_high="", width=1)
 (input [width-1:0] datain_h, input [width-1:0] datain_l, input outclock, output [width-1:0] dataout, input aclr, input aset, input oe, input outclocken, input sclr, input sset);
 assign dataout = datain_h; endmodule
