if {![info exists BASE_DIR]} {
    set BASE_DIR [file normalize [file join [file dirname [info script]] "../.."]]
}

set_db hdl_language v2001
set_db hdl_use_current_dir_before_hdl_search_path true

# From file ./tsdb_outdir/dft_inserted_designs/uart_spi_bridge_rtl1.dft_inserted_design/uart_spi_bridge.design_source_dictionary

read_hdl -language v2001 -library work { \
      "$BASE_DIR/dft/mbist/tsdb_outdir/dft_inserted_designs/uart_spi_bridge_rtl1.dft_inserted_design/modified_rtl_files/mem_wrapper.v" \
   } 

read_hdl -language v2001 -library work { \
      "$BASE_DIR/dft/mbist/tsdb_outdir/dft_inserted_designs/uart_spi_bridge_rtl1.dft_inserted_design/modified_rtl_files/sync_fifo.v" \
   } 

read_hdl -language v2001 -library work { \
      "$BASE_DIR/rtl/uart/uart_rx.v" \
   } 

read_hdl -language v2001 -library work { \
      "$BASE_DIR/rtl/uart/uart_tx.v" \
   } 

read_hdl -language v2001 -library work { \
      "$BASE_DIR/rtl/spi/spi_master.v" \
   } 

read_hdl -language v2001 -library work { \
      "$BASE_DIR/dft/mbist/tsdb_outdir/dft_inserted_designs/uart_spi_bridge_rtl1.dft_inserted_design/modified_rtl_files/uart_spi_bridge.v" \
   } 

read_hdl -language v2001 -library work { \
      "$BASE_DIR/dft/mbist/tsdb_outdir/instruments/uart_spi_bridge_rtl1_ijtag.instrument/uart_spi_bridge_rtl1_tessent_sib_1.v" \
      "$BASE_DIR/dft/mbist/tsdb_outdir/instruments/uart_spi_bridge_rtl1_ijtag.instrument/uart_spi_bridge_rtl1_tessent_sib_2.v" \
   } 

read_hdl -language v2001 -library work { \
      "$BASE_DIR/dft/mbist/tsdb_outdir/instruments/uart_spi_bridge_rtl1_mbist.instrument/uart_spi_bridge_rtl1_tessent_mbist_bap.v" \
      "$BASE_DIR/dft/mbist/tsdb_outdir/instruments/uart_spi_bridge_rtl1_mbist.instrument/uart_spi_bridge_rtl1_tessent_mbist_c1_controller.v" \
      "$BASE_DIR/dft/mbist/tsdb_outdir/instruments/uart_spi_bridge_rtl1_mbist.instrument/uart_spi_bridge_rtl1_tessent_mbist_c1_interface_m1.v" \
   } 

 
