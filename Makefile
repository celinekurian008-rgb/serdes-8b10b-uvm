UVM_HOME = $(HOME)/uvm-1.2
UVM_SRC  = $(UVM_HOME)/src

RTL = rtl/enc_8b10b.v rtl/dec_8b10b.v
TB  = uvm/codec_if.sv uvm/codec_pkg.sv uvm/tb_top.sv
SIM = sim/sim_uvm

all: compile run

compile: compile_enc

compile_enc:
	iverilog -g2005 rtl/enc_8b10b.v tb/tb_enc_8b10b.v -o sim/sim_enc && echo "COMPILE OK"

compile_cdr:
	iverilog -g2009 -o sim/sim_cdr cdr-model.v tb-cdr.v && echo "COMPILE OK"

compile_roundtrip:
	iverilog -g2005 rtl/enc_8b10b.v rtl/dec_8b10b.v tb/tb_roundtrip.v -o sim/sim_roundtrip && echo "COMPILE OK"

compile_uvm:
	iverilog -g2012 \
		-I./uvm_dpi_override \
		-I$(UVM_SRC) \
		-I$(UVM_SRC)/dap \
		-I$(UVM_SRC)/base \
		-I$(UVM_SRC)/comps \
		-I$(UVM_SRC)/macros \
		-I$(UVM_SRC)/seq \
		-I$(UVM_SRC)/tlm1 \
		-I$(UVM_SRC)/tlm2 \
		-I$(UVM_SRC)/reg \
		-D UVM_NO_DPI \
		$(UVM_SRC)/uvm_pkg.sv \
		$(RTL) $(TB) \
		-o $(SIM) && echo "UVM COMPILE OK"

run: run_cdr

run_cdr:
	vvp sim/sim_cdr

run_enc:
	vvp sim/sim_enc

run_roundtrip:
	vvp sim/sim_roundtrip

run_uvm:
	vvp $(SIM) +UVM_TESTNAME=codec_test +UVM_VERBOSITY=UVM_NONE

clean:
	rm -f sim/sim_enc sim/sim_roundtrip $(SIM) sim/*.vcd sim/*.log

.PHONY: all compile compile_cdr compile_enc compile_roundtrip compile_uvm run run_cdr run_enc run_roundtrip run_uvm clean
