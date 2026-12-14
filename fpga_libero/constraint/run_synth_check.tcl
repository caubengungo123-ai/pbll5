set_device -family {PolarFireSoC} -die {MPFS095T} -speed {-1}
set_editor_type {SYNTHESIS}
set_proj_path {D:\du-an\PBL5_main\PBL5_main.prjx}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\CORERESET_PF_C0\CORERESET_PF_C0_0\core\corereset_pf.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\CORERESET_PF_C0\CORERESET_PF_C0.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PBL5_MSS\PBL5_MSS.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PFSOC_INIT_MONITOR_C0\PFSOC_INIT_MONITOR_C0_0\PFSOC_INIT_MONITOR_C0_PFSOC_INIT_MONITOR_C0_0_PFSOC_INIT_MONITOR.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PFSOC_INIT_MONITOR_C0\PFSOC_INIT_MONITOR_C0.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PF_CCC_C0\PF_CCC_C0_0\PF_CCC_C0_PF_CCC_C0_0_PF_CCC.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PF_CCC_C0\PF_CCC_C0.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PF_OSC_C0\PF_OSC_C0_0\PF_OSC_C0_PF_OSC_C0_0_PF_OSC.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PF_OSC_C0\PF_OSC_C0.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\DesignTop\DesignTop.v}
set_top_level {DesignTop}
map_netlist
read_sdc {D:\du-an\PBL5_main\constraint\DesignTop_derived_constraints.sdc}
set_output_sdc {D:\du-an\PBL5_main\constraint\user.sdc}
