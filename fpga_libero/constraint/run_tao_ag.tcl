set_device -family {PolarFireSoC} -die {MPFS095T} -speed {-1} -range {EXT}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\CORERESET_PF_C0\CORERESET_PF_C0_0\core\corereset_pf.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\CORERESET_PF_C0\CORERESET_PF_C0.v}
read_verilog -mode system_verilog -lib COREAPB3_LIB {D:\du-an\PBL5_main\component\Actel\DirectCore\CoreAPB3\4.2.100\rtl\vlog\core\coreapb3_muxptob3.v}
read_verilog -mode system_verilog -lib COREAPB3_LIB {D:\du-an\PBL5_main\component\Actel\DirectCore\CoreAPB3\4.2.100\rtl\vlog\core\coreapb3_iaddr_reg.v}
read_verilog -mode system_verilog -lib COREAPB3_LIB {D:\du-an\PBL5_main\component\Actel\DirectCore\CoreAPB3\4.2.100\rtl\vlog\core\coreapb3.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\CoreAPB3_C0\CoreAPB3_C0.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PBL5_MSS\PBL5_MSS.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PFSOC_INIT_MONITOR_C0\PFSOC_INIT_MONITOR_C0_0\PFSOC_INIT_MONITOR_C0_PFSOC_INIT_MONITOR_C0_0_PFSOC_INIT_MONITOR.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PFSOC_INIT_MONITOR_C0\PFSOC_INIT_MONITOR_C0.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PF_CCC_C0\PF_CCC_C0_0\PF_CCC_C0_PF_CCC_C0_0_PF_CCC.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PF_CCC_C0\PF_CCC_C0.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PF_OSC_C0\PF_OSC_C0_0\PF_OSC_C0_PF_OSC_C0_0_PF_OSC.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\PF_OSC_C0\PF_OSC_C0.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\hdl\chaos_encrypt.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\hdl\chaos_keystream_gen.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\hdl\hash_shuffing.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\hdl\pbl5_crypto_accel.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\hdl\pbl5_apb_regs.v}
read_verilog -mode system_verilog {D:\du-an\PBL5_main\component\work\DesignTop\DesignTop.v}
set_top_level {DesignTop}
read_sdc -component {D:\du-an\PBL5_main\component\work\PBL5_MSS\PBL5_MSS.sdc}
read_sdc -component {D:\du-an\PBL5_main\component\work\PF_CCC_C0\PF_CCC_C0_0\PF_CCC_C0_PF_CCC_C0_0_PF_CCC.sdc}
derive_constraints
write_sdc {D:\du-an\PBL5_main\constraint\DesignTop_derived_constraints.sdc}
write_ndc {D:\du-an\PBL5_main\constraint\DesignTop_derived_constraints.ndc}
write_pdc {D:\du-an\PBL5_main\constraint\fp\DesignTop_derived_constraints.pdc}
