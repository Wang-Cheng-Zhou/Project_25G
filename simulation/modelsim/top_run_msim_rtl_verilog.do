transcript on
if ![file isdirectory top_iputf_libs] {
	file mkdir top_iputf_libs
}

if {[file exists rtl_work]} {
	vdel -lib rtl_work -all
}
vlib rtl_work
vmap work rtl_work

###### Libraries for IPUTF cores 
vlib top_iputf_libs/fft_ii_0
vmap fft_ii_0 ./top_iputf_libs/fft_ii_0
vlib top_iputf_libs/nco_ii_0
vmap nco_ii_0 ./top_iputf_libs/nco_ii_0
###### End libraries for IPUTF cores 
###### MIF file copy and HDL compilation commands for IPUTF cores 

file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_1n1024cos.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_1n1024sin.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_2n1024cos.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_2n1024sin.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_3n1024cos.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_3n1024sin.hex ./
file copy -force D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0_sin.hex ./
file copy -force D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0_cos.hex ./

vlog "D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0.vo" -work fft_ii_0
vlog "D:/altera/Project_25G/IP_core/FFT/fft/simulation/fft.v"                                    
vlog "D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0.vo" -work nco_ii_0
vlog "D:/altera/Project_25G/IP_core/NCO/nco/simulation/nco.v"                                    

vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/IP_core/PLL {D:/altera/Project_25G/IP_core/PLL/pll.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/IP_core/RAM_FFT {D:/altera/Project_25G/IP_core/RAM_FFT/ram_fft.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/RTL_FFT {D:/altera/Project_25G/RTL_FFT/fft_ram_ctrl.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/IP_core/MULT {D:/altera/Project_25G/IP_core/MULT/mult.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/RTL_FFT {D:/altera/Project_25G/RTL_FFT/freq_domain_gain.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/RTL_FFT {D:/altera/Project_25G/RTL_FFT/ifft_reader.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/IP_core/RAM_IFFT {D:/altera/Project_25G/IP_core/RAM_IFFT/ram_ifft.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/RTL_FFT {D:/altera/Project_25G/RTL_FFT/ifft_ram_loop.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/IP_core/FFT_MULT {D:/altera/Project_25G/IP_core/FFT_MULT/mult_fft.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/RTL_FFT/top {D:/altera/Project_25G/RTL_FFT/top/dsp_top.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/IP_core/ROM {D:/altera/Project_25G/IP_core/ROM/rom.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G {D:/altera/Project_25G/dsp_fpga_top.v}
vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/db {D:/altera/Project_25G/db/pll_altpll.v}

vlog -vlog01compat -work work +incdir+D:/altera/Project_25G/RTL_FFT/modelsim {D:/altera/Project_25G/RTL_FFT/modelsim/dsp_top_tb.v}

vsim -t 1ps -L altera_ver -L lpm_ver -L sgate_ver -L altera_mf_ver -L altera_lnsim_ver -L cycloneive_ver -L rtl_work -L work -L fft_ii_0 -L nco_ii_0 -voptargs="+acc"  dsp_top_tb

add wave *
view structure
view signals
run -all
