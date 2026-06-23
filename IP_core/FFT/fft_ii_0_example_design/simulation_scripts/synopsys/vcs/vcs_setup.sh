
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

# ACDS 15.0 145 win32 2026.05.25.14:02:32

# ----------------------------------------
# vcs - auto-generated simulation script

# ----------------------------------------
# initialize variables
TOP_LEVEL_NAME="test_program"
QSYS_SIMDIR="./../../"
QUARTUS_INSTALL_DIR="D:/altera/15.0/quartus/"
SKIP_FILE_COPY=0
SKIP_ELAB=0
SKIP_SIM=0
USER_DEFINED_ELAB_OPTIONS=""
USER_DEFINED_SIM_OPTIONS="+vcs+finish+100"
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
if [[ `vcs -platform` != *"amd64"* ]]; then
  :
else
  :
fi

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

vcs -lca -timescale=1ps/1ps -sverilog +verilog2001ext+.v -ntb_opts dtm $ELAB_OPTIONS $USER_DEFINED_ELAB_OPTIONS \
  -v $QUARTUS_INSTALL_DIR/eda/sim_lib/altera_primitives.v \
  -v $QUARTUS_INSTALL_DIR/eda/sim_lib/220model.v \
  -v $QUARTUS_INSTALL_DIR/eda/sim_lib/sgate.v \
  -v $QUARTUS_INSTALL_DIR/eda/sim_lib/altera_mf.v \
  $QUARTUS_INSTALL_DIR/eda/sim_lib/altera_lnsim.sv \
  -v $QUARTUS_INSTALL_DIR/eda/sim_lib/cycloneive_atoms.v \
  $QSYS_SIMDIR/../src/verbosity_pkg.sv \
  $QSYS_SIMDIR/../src/fft_ii_0_example_design_core.vo \
  $QSYS_SIMDIR/../src/avalon_utilities_pkg.sv \
  $QSYS_SIMDIR/../src/altera_avalon_clock_source.sv \
  $QSYS_SIMDIR/../src/altera_avalon_reset_source.sv \
  $QSYS_SIMDIR/../src/altera_avalon_st_sink_bfm.sv \
  $QSYS_SIMDIR/../src/altera_avalon_st_source_bfm.sv \
  $QSYS_SIMDIR/../src/fft_ii_0_example_design.v \
  $QSYS_SIMDIR/../src/fft_ii_0_example_design_tb.v \
  $QSYS_SIMDIR/../src/fft_ii_0_example_design_test_program.sv \
  -top $TOP_LEVEL_NAME
# ----------------------------------------
# simulate
if [ $SKIP_SIM -eq 0 ]; then
  ./simv $SIM_OPTIONS $USER_DEFINED_SIM_OPTIONS
fi
