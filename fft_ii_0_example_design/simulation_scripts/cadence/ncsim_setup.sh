
# (C) 2001-2026 Altera Corporation. All rights reserved.
# Your use of Altera Corporation's design tools, logic functions and 
# other software and tools, and its AMPP partner logic functions, and 
# any output files any of the foregoing (including device programming 
# or simulation files), and any associated documentation or information 
# are expressly subject to the terms and conditions of the Altera 
# Program License Subscription Agreement, Altera MegaCore Function 
# License Agreement, or other applicable license agreement, including, 
# without limitation, that your use is for the sole purpose of 
# programming logic devices manufactured by Altera and sold by Altera 
# or its authorized distributors. Please refer to the applicable 
# agreement for further details.

# ACDS 15.0 145 win32 2026.05.21.15:46:24

# ----------------------------------------
# ncsim - auto-generated simulation script

# ----------------------------------------
# initialize variables
TOP_LEVEL_NAME="test_program"
QSYS_SIMDIR="./../"
QUARTUS_INSTALL_DIR="D:/altera/15.0/quartus/"
SKIP_FILE_COPY=0
SKIP_DEV_COM=0
SKIP_COM=0
SKIP_ELAB=0
SKIP_SIM=0
USER_DEFINED_ELAB_OPTIONS=""
USER_DEFINED_SIM_OPTIONS="-input \"@run 100; exit\""

# ----------------------------------------
# overwrite variables - DO NOT MODIFY!
# This block evaluates each command line argument, typically used for 
# overwriting variables. An example usage:
#   sh <simulator>_setup.sh SKIP_ELAB=1 SKIP_SIM=1
for expression in "$@"; do
  eval $expression
  if [ $? -ne 0 ]; then
    echo "Error: This command line argument, \"$expression\", is/has an invalid expression." >&2
    exit $?
  fi
done

# ----------------------------------------
# initialize simulation properties - DO NOT MODIFY!
ELAB_OPTIONS=""
SIM_OPTIONS=""
if [[ `ncsim -version` != *"ncsim(64)"* ]]; then
  :
else
  :
fi

# ----------------------------------------
# create compilation libraries
mkdir -p ./libraries/work/
mkdir -p ./libraries/altera_ver/
mkdir -p ./libraries/lpm_ver/
mkdir -p ./libraries/sgate_ver/
mkdir -p ./libraries/altera_mf_ver/
mkdir -p ./libraries/altera_lnsim_ver/
mkdir -p ./libraries/cycloneive_ver/

# ----------------------------------------
# copy RAM/ROM files to simulation directory
if [ $SKIP_FILE_COPY -eq 0 ]; then
  cp -f $QSYS_SIMDIR/../src/fft_ii_0_example_design_core_1n1024cos.hex ./
  cp -f $QSYS_SIMDIR/../src/fft_ii_0_example_design_core_1n1024sin.hex ./
  cp -f $QSYS_SIMDIR/../src/fft_ii_0_example_design_core_2n1024cos.hex ./
  cp -f $QSYS_SIMDIR/../src/fft_ii_0_example_design_core_2n1024sin.hex ./
  cp -f $QSYS_SIMDIR/../src/fft_ii_0_example_design_core_3n1024cos.hex ./
  cp -f $QSYS_SIMDIR/../src/fft_ii_0_example_design_core_3n1024sin.hex ./
  cp -f $QSYS_SIMDIR/../test_data/fft_ii_0_example_design_imag_input.txt ./
  cp -f $QSYS_SIMDIR/../test_data/fft_ii_0_example_design_inverse_report.txt ./
  cp -f $QSYS_SIMDIR/../test_data/fft_ii_0_example_design_real_input.txt ./
fi

# ----------------------------------------
# compile device library files
if [ $SKIP_DEV_COM -eq 0 ]; then
  ncvlog     "$QUARTUS_INSTALL_DIR/eda/sim_lib/altera_primitives.v" -work altera_ver      
  ncvlog     "$QUARTUS_INSTALL_DIR/eda/sim_lib/220model.v"          -work lpm_ver         
  ncvlog     "$QUARTUS_INSTALL_DIR/eda/sim_lib/sgate.v"             -work sgate_ver       
  ncvlog     "$QUARTUS_INSTALL_DIR/eda/sim_lib/altera_mf.v"         -work altera_mf_ver   
  ncvlog -sv "$QUARTUS_INSTALL_DIR/eda/sim_lib/altera_lnsim.sv"     -work altera_lnsim_ver
  ncvlog     "$QUARTUS_INSTALL_DIR/eda/sim_lib/cycloneive_atoms.v"  -work cycloneive_ver  
fi

# ----------------------------------------
# compile design files in correct order
if [ $SKIP_COM -eq 0 ]; then
  ncvlog -sv "$QSYS_SIMDIR/../src/verbosity_pkg.sv"                        -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog     "$QSYS_SIMDIR/../src/fft_ii_0_example_design_core.vo"         -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog -sv "$QSYS_SIMDIR/../src/avalon_utilities_pkg.sv"                 -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog -sv "$QSYS_SIMDIR/../src/altera_avalon_clock_source.sv"           -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog -sv "$QSYS_SIMDIR/../src/altera_avalon_reset_source.sv"           -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog -sv "$QSYS_SIMDIR/../src/altera_avalon_st_sink_bfm.sv"            -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog -sv "$QSYS_SIMDIR/../src/altera_avalon_st_source_bfm.sv"          -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog     "$QSYS_SIMDIR/../src/fft_ii_0_example_design.v"               -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog     "$QSYS_SIMDIR/../src/fft_ii_0_example_design_tb.v"            -work work -cdslib ./cds_libs/work.cds.lib
  ncvlog -sv "$QSYS_SIMDIR/../src/fft_ii_0_example_design_test_program.sv" -work work -cdslib ./cds_libs/work.cds.lib
fi

# ----------------------------------------
# elaborate top level design
if [ $SKIP_ELAB -eq 0 ]; then
  ncelab -access +w+r+c -namemap_mixgen -relax $ELAB_OPTIONS $USER_DEFINED_ELAB_OPTIONS $TOP_LEVEL_NAME
fi

# ----------------------------------------
# simulate
if [ $SKIP_SIM -eq 0 ]; then
  eval ncsim -licqueue $SIM_OPTIONS $USER_DEFINED_SIM_OPTIONS $TOP_LEVEL_NAME
fi
