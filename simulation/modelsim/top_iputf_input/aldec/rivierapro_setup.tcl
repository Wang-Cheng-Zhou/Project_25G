
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_1n1024cos.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_1n1024sin.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_2n1024cos.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_2n1024sin.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_3n1024cos.hex ./
file copy -force D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_3n1024sin.hex ./
file copy -force D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0_sin.hex ./
file copy -force D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0_cos.hex ./

vlog -v2k5 "D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0.vo" -work fft_ii_0
vlog -v2k5 "D:/altera/Project_25G/IP_core/FFT/fft/simulation/fft.v"                                    
vlog -v2k5 "D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0.vo" -work nco_ii_0
vlog -v2k5 "D:/altera/Project_25G/IP_core/NCO/nco/simulation/nco.v"                                    
