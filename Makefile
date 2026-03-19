IVERILOG ?= iverilog
VVP      ?= vvp
GTKWAVE  ?= gtkwave

IVFLAGS  = -g2012

# Source files
CNN_SRCS    = xae_cnn_unit.sv
TITAN_SRCS  = xae_microcontroller_isuku_titan_bridge.sv

.PHONY: all clean test test-cnn test-unified test-torture waves

all: test

# CNN unit standalone test
test-cnn: xae_cnn_test
	$(VVP) $<

xae_cnn_test: xae_cnn_unit_tb.sv $(CNN_SRCS)
	$(IVERILOG) $(IVFLAGS) -o $@ $^

# Unified CNN + Titan test
test-unified: xae_unified_test
	$(VVP) $<

xae_unified_test: xae_unified_tb.sv $(CNN_SRCS) $(TITAN_SRCS)
	$(IVERILOG) $(IVFLAGS) -o $@ $^

# Torture suite
test-torture: xae_torture_test
	$(VVP) $<

xae_torture_test: xae_torture_suite_tb.sv $(CNN_SRCS) $(TITAN_SRCS)
	$(IVERILOG) $(IVFLAGS) -o $@ $^

# Run all tests
test: test-cnn test-unified test-torture

# Waveform viewer
waves: xae_cnn_waves.gtkw
	$(GTKWAVE) $<

clean:
	rm -f xae_cnn_test xae_unified_test xae_torture_test
	rm -f *.vcd *.log
