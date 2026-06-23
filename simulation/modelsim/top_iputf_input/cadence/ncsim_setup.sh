
cp -f D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_1n1024cos.hex ./
cp -f D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_1n1024sin.hex ./
cp -f D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_2n1024cos.hex ./
cp -f D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_2n1024sin.hex ./
cp -f D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_3n1024cos.hex ./
cp -f D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0_3n1024sin.hex ./
cp -f D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0_sin.hex ./
cp -f D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0_cos.hex ./

ncvlog "D:/altera/Project_25G/IP_core/FFT/fft/simulation/submodules/fft_fft_ii_0.vo" -work fft_ii_0 -cdslib <<fft_ii_0>>
ncvlog "D:/altera/Project_25G/IP_core/FFT/fft/simulation/fft.v"                                                         
ncvlog "D:/altera/Project_25G/IP_core/NCO/nco/simulation/submodules/nco_nco_ii_0.vo" -work nco_ii_0 -cdslib <<nco_ii_0>>
ncvlog "D:/altera/Project_25G/IP_core/NCO/nco/simulation/nco.v"                                                         
