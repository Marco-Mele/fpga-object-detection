# Complete PYNQ-Z1 design: Zynq PS + AXI DMA + object_detector_axi,
# from block design to bitstream.
#
#   PS (DDR) --HP0--> AXI DMA MM2S --pixels--> object_detector_axi
#   PS (DDR) <--HP0-- AXI DMA S2MM <--results--
#   PS GP0 --AXI4-Lite--> DMA registers, detector registers
#
# Usage, from build/ (Vivado leaves its log folders in the current folder):
#   vivado -mode batch -nojournal -nolog -source ../scripts/vivado/build_pynq_z1.tcl \
#          -tclargs [output folder] [jobs]
# Defaults: <repo>/build/pynq_z1, 4 jobs.
#
# Outputs in the output folder:
#   object_detector.bit / object_detector.hwh   overlay files for PYNQ
#   utilization.rpt, timing_summary.rpt          reports of the routed design
#
# Everything runs inside a procedure, so no global Tcl variables are left
# for Vivado's own block design scripts to trip over.

proc build_pynq_z1 {argv script} {
  set here [file dirname [file normalize $script]]
  set repo [file normalize [file join $here .. ..]]
  set out  [expr {[llength $argv] > 0 ? [lindex $argv 0] : [file join $repo build pynq_z1]}]
  set out  [file normalize $out]
  set jobs [expr {[llength $argv] > 1 ? [lindex $argv 1] : 4}]
  set part xc7z020clg400-1

  file mkdir $out
  create_project -force object_detector [file join $out project] -part $part
  set_property target_language Verilog [current_project]

  # The block design is created before the RTL is added: on Windows, creating
  # it while Vivado is still parsing new sources made it fail at random while
  # reading its own scripts ("couldn't read file ...: No error").
  create_bd_design system

  foreach name {rgb_to_gray box_downscale threshold majority3x3 ccl_bbox object_detector object_detector_axi} {
    add_files -norecurse [file join $repo rtl $name.v]
  }
  update_compile_order -fileset sources_1

  # ---------------------------------------------------------------------------
  # Zynq processing system with the PYNQ-Z1 settings
  # ---------------------------------------------------------------------------
  set ps7 [create_bd_cell -type ip -vlnv xilinx.com:ip:processing_system7:5.5 ps7_0]
  source [file join $here pynq_z1_ps7.tcl]
  set_property -dict [list \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {100} \
    CONFIG.PCW_EN_CLK1_PORT {0} \
    CONFIG.PCW_EN_CLK2_PORT {0} \
    CONFIG.PCW_EN_CLK3_PORT {0} \
    CONFIG.PCW_USE_M_AXI_GP0 {1} \
    CONFIG.PCW_USE_M_AXI_GP1 {0} \
    CONFIG.PCW_USE_S_AXI_GP0 {0} \
    CONFIG.PCW_USE_S_AXI_HP0 {1} \
    CONFIG.PCW_S_AXI_HP0_DATA_WIDTH {64} \
    CONFIG.PCW_USE_S_AXI_HP2 {0} \
    CONFIG.PCW_USE_FABRIC_INTERRUPT {0} \
    CONFIG.PCW_IRQ_F2P_INTR {0} \
  ] $ps7

  create_bd_intf_port -mode Master -vlnv xilinx.com:interface:ddrx_rtl:1.0 DDR
  create_bd_intf_port -mode Master -vlnv xilinx.com:display_processing_system7:fixedio_rtl:1.0 FIXED_IO
  connect_bd_intf_net [get_bd_intf_ports DDR]      [get_bd_intf_pins ps7_0/DDR]
  connect_bd_intf_net [get_bd_intf_ports FIXED_IO] [get_bd_intf_pins ps7_0/FIXED_IO]

  # ---------------------------------------------------------------------------
  # AXI DMA, simple mode: one transfer per frame in each direction
  # ---------------------------------------------------------------------------
  set dma [create_bd_cell -type ip -vlnv xilinx.com:ip:axi_dma:7.1 axi_dma_0]
  set_property -dict [list \
    CONFIG.c_include_sg {0} \
    CONFIG.c_sg_length_width {26} \
    CONFIG.c_m_axi_mm2s_data_width {64} \
    CONFIG.c_m_axis_mm2s_tdata_width {32} \
    CONFIG.c_mm2s_burst_size {64} \
    CONFIG.c_m_axi_s2mm_data_width {64} \
    CONFIG.c_s_axis_s2mm_tdata_width {64} \
    CONFIG.c_s2mm_burst_size {16} \
  ] $dma

  # ---------------------------------------------------------------------------
  # The detector, straight from the RTL
  # ---------------------------------------------------------------------------
  create_bd_cell -type module -reference object_detector_axi detector_0

  connect_bd_intf_net [get_bd_intf_pins axi_dma_0/M_AXIS_MM2S] [get_bd_intf_pins detector_0/s_axis]
  connect_bd_intf_net [get_bd_intf_pins detector_0/m_axis]     [get_bd_intf_pins axi_dma_0/S_AXIS_S2MM]

  # Control path (GP0) and memory path (HP0); clocks and resets from FCLK0
  apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config [list \
    Master /ps7_0/M_AXI_GP0 Slave /axi_dma_0/S_AXI_LITE intc_ip Auto \
    Clk_master /ps7_0/FCLK_CLK0 Clk_slave /ps7_0/FCLK_CLK0 Clk_xbar /ps7_0/FCLK_CLK0] \
    [get_bd_intf_pins axi_dma_0/S_AXI_LITE]
  apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config [list \
    Master /ps7_0/M_AXI_GP0 Slave /detector_0/s_axi_ctrl intc_ip Auto \
    Clk_master /ps7_0/FCLK_CLK0 Clk_slave /ps7_0/FCLK_CLK0 Clk_xbar /ps7_0/FCLK_CLK0] \
    [get_bd_intf_pins detector_0/s_axi_ctrl]
  apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config [list \
    Master /axi_dma_0/M_AXI_MM2S Slave /ps7_0/S_AXI_HP0 intc_ip Auto \
    Clk_master /ps7_0/FCLK_CLK0 Clk_slave /ps7_0/FCLK_CLK0 Clk_xbar /ps7_0/FCLK_CLK0] \
    [get_bd_intf_pins ps7_0/S_AXI_HP0]
  apply_bd_automation -rule xilinx.com:bd_rule:axi4 -config [list \
    Master /axi_dma_0/M_AXI_S2MM Slave /ps7_0/S_AXI_HP0 intc_ip Auto \
    Clk_master /ps7_0/FCLK_CLK0 Clk_slave /ps7_0/FCLK_CLK0 Clk_xbar /ps7_0/FCLK_CLK0] \
    [get_bd_intf_pins axi_dma_0/M_AXI_S2MM]

  # The detector clock and reset follow the rest of the fabric
  set rst [get_bd_cells -filter {VLNV =~ "*proc_sys_reset*"}]
  if {[llength [get_bd_nets -of_objects [get_bd_pins detector_0/aclk]]] == 0} {
    connect_bd_net [get_bd_pins ps7_0/FCLK_CLK0] [get_bd_pins detector_0/aclk]
  }
  if {[llength [get_bd_nets -of_objects [get_bd_pins detector_0/aresetn]]] == 0} {
    connect_bd_net [get_bd_pins [lindex $rst 0]/peripheral_aresetn] [get_bd_pins detector_0/aresetn]
  }

  # The DMA interrupts are left unconnected: the PYNQ driver polls the DMA
  # status, and PYNQ handles interrupts only through an AXI interrupt controller.

  assign_bd_address
  validate_bd_design
  save_bd_design

  # Address map for the README / driver
  set fmap [open [file join $out address_map.txt] w]
  foreach seg [get_bd_addr_segs -of_objects [get_bd_addr_spaces ps7_0/Data]] {
    puts $fmap [format "%-50s 0x%08X  %s" [get_property NAME $seg] \
      [get_property OFFSET $seg] [get_property RANGE $seg]]
  }
  close $fmap

  # ---------------------------------------------------------------------------
  # Implementation
  # ---------------------------------------------------------------------------
  set bd_file [get_files system.bd]
  generate_target all $bd_file
  set wrapper [make_wrapper -files $bd_file -top]
  add_files -norecurse $wrapper
  set_property top system_wrapper [current_fileset]
  update_compile_order -fileset sources_1

  launch_runs impl_1 -to_step write_bitstream -jobs $jobs
  wait_on_run impl_1
  if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    error "implementation failed"
  }

  open_run impl_1
  report_utilization               -file [file join $out utilization.rpt]
  report_utilization -hierarchical -file [file join $out utilization_hierarchical.rpt]
  report_timing_summary -max_paths 10 -file [file join $out timing_summary.rpt]

  set run_dir [get_property DIRECTORY [get_runs impl_1]]
  file copy -force [file join $run_dir system_wrapper.bit] [file join $out object_detector.bit]
  set hwh [lindex [glob -nocomplain [file join $out project object_detector.gen sources_1 bd system hw_handoff system.hwh]] 0]
  if {$hwh ne ""} {
    file copy -force $hwh [file join $out object_detector.hwh]
  }

  set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
  puts "RESULT pynq_z1 WNS=$wns"
}

build_pynq_z1 $argv [info script]
