# Out-of-context constraints for object_detector_axi.
# 100 MHz is the default fabric clock (FCLK_CLK0) of a PYNQ-Z1 overlay.
create_clock -period 10.000 -name aclk [get_ports aclk]

# The AXI masters and slaves around the core are registered; leave them a
# third of the period on each side.
set_input_delay  -clock aclk 3.000 [get_ports -filter {DIRECTION == IN && NAME != aclk}]
set_output_delay -clock aclk 3.000 [get_ports -filter {DIRECTION == OUT}]
