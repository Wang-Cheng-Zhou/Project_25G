set_global_assignment -entity "fft" -library "lib_fft" -name IP_TOOL_NAME "Qsys"
set_global_assignment -entity "fft" -library "lib_fft" -name IP_TOOL_VERSION "15.0"
set_global_assignment -entity "fft" -library "lib_fft" -name IP_TOOL_ENV "Qsys"
set_global_assignment -library "lib_fft" -name SPD_FILE [file join $::quartus(sip_path) "../fft.spd"]
set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "../../fft.qsys"]

set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "fft.v"]
set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "submodules/fft_fft_ii_0_1n1024cos.hex"]
set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "submodules/fft_fft_ii_0_1n1024sin.hex"]
set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "submodules/fft_fft_ii_0_2n1024cos.hex"]
set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "submodules/fft_fft_ii_0_2n1024sin.hex"]
set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "submodules/fft_fft_ii_0_3n1024cos.hex"]
set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "submodules/fft_fft_ii_0_3n1024sin.hex"]
set_global_assignment -library "lib_fft" -name MISC_FILE [file join $::quartus(sip_path) "submodules/fft_fft_ii_0.vo"]
