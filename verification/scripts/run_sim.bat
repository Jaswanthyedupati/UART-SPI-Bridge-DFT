@echo off
setlocal
REM One-Command Testbench Execution for Windows (run from repository root)

where iverilog >nul 2>&1
if %errorlevel% neq 0 (
    if exist "%LOCALAPPDATA%\Programs\iverilog\bin\iverilog.exe" (
        set "PATH=%LOCALAPPDATA%\Programs\iverilog\bin;%PATH%"
    ) else if exist "C:\iverilog\bin\iverilog.exe" (
        set "PATH=C:\iverilog\bin;%PATH%"
    )
)

where iverilog >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] 'iverilog' was not recognized on PATH.
    echo Install Icarus Verilog or run ./verification/scripts/run_sim.sh in Linux/WSL.
    exit /b 1
)

set "MEM_SRC=verification\testbench\ram_256x16A.v"
if exist "libraries\memories\ram_256x16A.v" set "MEM_SRC=libraries\memories\ram_256x16A.v"

if not exist "out\T02" mkdir "out\T02"
if not exist "verification\results" mkdir "verification\results"

echo Compiling UART-to-SPI Bridge with Icarus Verilog...
iverilog -o out\T02\tb.vvp %MEM_SRC% rtl/memory/mem_wrapper.v rtl/fifo/sync_fifo.v rtl/uart/uart_rx.v rtl/uart/uart_tx.v rtl/spi/spi_master.v rtl/top/uart_spi_bridge.v verification/testbench/tb_uart_spi_bridge.v
if %errorlevel% neq 0 exit /b %errorlevel%

echo Running verification testbench in vvp...
vvp out\T02\tb.vvp > verification\results\sim.log 2>&1
type verification\results\sim.log
