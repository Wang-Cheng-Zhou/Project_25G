set_global_assignment -entity "nco" -library "lib_nco" -name IP_TOOL_NAME "Qsys"
set_global_assignment -entity "nco" -library "lib_nco" -name IP_TOOL_VERSION "15.0"
set_global_assignment -entity "nco" -library "lib_nco" -name IP_TOOL_ENV "Qsys"
set_global_assignment -library "lib_nco" -name SPD_FILE [file join $::quartus(sip_path) "../nco.spd"]
set_global_assignment -library "lib_nco" -name MISC_FILE [file join $::quartus(sip_path) "../../nco.qsys"]

set_global_assignment -library "lib_nco" -name MISC_FILE [file join $::quartus(sip_path) "nco.v"]
set_global_assignment -library "lib_nco" -name MISC_FILE [file join $::quartus(sip_path) "submodules/nco_nco_ii_0_sin.hex"]
set_global_assignment -library "lib_nco" -name MISC_FILE [file join $::quartus(sip_path) "submodules/nco_nco_ii_0_cos.hex"]
set_global_assignment -library "lib_nco" -name MISC_FILE [file join $::quartus(sip_path) "submodules/nco_nco_ii_0_tb.vhd"]
set_global_assignment -library "lib_nco" -name MISC_FILE [file join $::quartus(sip_path) "submodules/nco_nco_ii_0.vo"]
