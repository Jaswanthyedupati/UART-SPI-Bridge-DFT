# ==============================================================================
# Cadence Modus ATPG Script (Stage 9)
# Design: uart_spi_bridge (Team T02)
# ==============================================================================

if {[info exists env(BASE_DIR)]} {
    set BASE_DIR $env(BASE_DIR)
} else {
    set BASE_DIR [file normalize [file join [file dirname [info script]] "../../.."]]
}
set WORKDIR "$BASE_DIR/dft/atpg/modus_atpg"
set_db workdir $WORKDIR;
set WORKDIR [get_db workdir]

# Configure the database
set_option stdout summary;
set ::env(CDS_LIC_REPORT) yes
source $::env(Install_Dir)/bin/64bit/test_checks.tcl;
set STOP_ON_MSG_SEV ERROR;
set LOGDIR $WORKDIR/testresults/logs;

file delete -force $WORKDIR/tbdata;
file delete -force $WORKDIR/testresults;

#-------------------------------------------------------------------------------
# BUILD THE LOGIC MODEL
#-------------------------------------------------------------------------------
build_model \
    -cell uart_spi_bridge \
    -techlib $WORKDIR/techlib_combined.v \
    -designsource $WORKDIR/uart_spi_bridge.test_netlist.v \
    -allowmissingmodules yes

check_log log_build_model

#-------------------------------------------------------------------------------
# BUILD THE TEST MODEL
#-------------------------------------------------------------------------------
build_testmode \
    -testmode FULLSCAN \
    -assignfile $WORKDIR/uart_spi_bridge.FULLSCAN.pinassign \
    -modedef FULLSCAN \
    -allowflushedmeasures yes

check_log log_build_testmode_FULLSCAN

#-------------------------------------------------------------------------------
# REPORT THE TEST MODEL
#-------------------------------------------------------------------------------
report_test_structures \
    -testmode FULLSCAN \
    -reportscanchain all

check_log log_report_test_structures_FULLSCAN

#-------------------------------------------------------------------------------
# VERIFY THE TEST MODEL
#-------------------------------------------------------------------------------
verify_test_structures \
    -messagecount TSV-016=10,TSV-024=10,TSV-315=10,TSV-027=10 \
    -testmode FULLSCAN \
    -xclockanalysis yes

check_log log_verify_test_structures_FULLSCAN

#-------------------------------------------------------------------------------
# BUILD THE FAULT MODEL
#-------------------------------------------------------------------------------
build_faultmodel \
    -includedynamic no

check_log log_build_faultmodel

#-------------------------------------------------------------------------------
# ATPG - TEST GENERATION
#-------------------------------------------------------------------------------
create_logic_tests \
    -experiment uart_spi_bridge_atpg \
    -testmode FULLSCAN

check_log log_create_logic_tests_FULLSCAN_uart_spi_bridge_atpg

#-------------------------------------------------------------------------------
# VERILOG VECTORS - For PARALLEL Simulation
#-------------------------------------------------------------------------------
write_vectors \
    -inexperiment uart_spi_bridge_atpg \
    -testmode FULLSCAN \
    -language verilog \
    -scanformat parallel

check_log log_write_vectors_FULLSCAN_uart_spi_bridge_atpg

#-------------------------------------------------------------------------------
# ATPG - Save Experiment to the Master Database for the Testmode
#-------------------------------------------------------------------------------
commit_tests \
    -inexperiment uart_spi_bridge_atpg \
    -testmode FULLSCAN

check_log log_commit_tests_FULLSCAN_uart_spi_bridge_atpg

exit
