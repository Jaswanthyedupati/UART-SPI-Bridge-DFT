#!/usr/bin/env python3
"""
golden_ref.py  --  Golden Reference Model for Synchronous UART-to-SPI Bridge
Capstone Edition 4, Rule 4 Compliance.

WHAT THIS FILE IS
    The definitive functional definition of "correct" for the UART-to-SPI
    Bridge design with hardware TX and RX FIFO buffers. Your Verilog testbench
    feeds the raw UART input stream from stim.hex and compares the bridge's
    UART TX output against exp.hex.

THE "DIFFERENT ROUTE" PRINCIPLE (RULE 4)
    Hardware route:
        - 16x oversampled synchronous UART RX receiver
        - 8-state Bridge Packet Controller FSM (bridge_ctrl_fsm.v)
        - Synchronous SRAM-based RX FIFO (128x8) and TX FIFO (128x8)
        - Serial SPI Master Engine (Mode 0, MSB first) with SCLK edge-enables
        - UART TX shift register with stop/start bit framing
    Golden Reference route (this file):
        - High-level packet queue and transaction stream processor
        - Python dictionary/object packet decoding and verification
        - Simulated SPI slave device responding to SPI transactions
        - Byte-level stream comparison, completely independent of clock ticks!

PACKET PROTOCOL SPECIFICATION
    Host-to-Bridge Request Frame (over UART RX):
        [SYNC: 0xA5] [CMD: 1 byte] [LEN: 1 byte (1-16)] [DATA_0 ... DATA_N-1] [CHKSUM: 1 byte]
        - SYNC   : 0xA5 (frame synchronization)
        - CMD    : 0x01 = SPI_WRITE (send MOSI, discard MISO)
                   0x02 = SPI_READ  (send dummy 0x00 on MOSI, capture MISO)
                   0x03 = SPI_TRANSCEIVE (send MOSI, capture MISO full-duplex)
                   0x04 = BRIDGE_STATUS (query bridge status)
        - LEN    : Payload length N (1 to 16 bytes)
        - CHKSUM : 8-bit sum (CMD + LEN + sum(DATA)) & 0xFF

    Bridge-to-Host Response Frame (over UART TX):
        [RESP_SYNC: 0x5A] [STATUS: 1 byte] [LEN: 1 byte] [DATA_0 ... DATA_M-1] [CHKSUM: 1 byte]
        - RESP_SYNC : 0x5A
        - STATUS    : 0x00 = STATUS_OK
                      0xEE = STATUS_CHECKSUM_ERROR
                      0xFE = STATUS_INVALID_CMD
        - LEN       : Number of return data bytes M
        - DATA      : Captured MISO bytes (for READ / TRANSCEIVE) or status payload
        - CHKSUM    : 8-bit sum (STATUS + LEN + sum(DATA)) & 0xFF
"""

import random

# -----------------------------------------------------------------------------
# Protocol Constants
# -----------------------------------------------------------------------------
SYNC_REQ = 0xA5
SYNC_RESP = 0x5A

CMD_WRITE      = 0x01
CMD_READ       = 0x02
CMD_TRANSCEIVE = 0x03
CMD_STATUS     = 0x04

STATUS_OK             = 0x00
STATUS_CHECKSUM_ERROR = 0xEE
STATUS_INVALID_CMD    = 0xFE


def to_hex_byte(val):
    """Formats 8-bit integer into 2-digit hex."""
    return f"{val & 0xFF:02x}"


def compute_chksum(cmd, length, data):
    """Computes 8-bit modular checksum."""
    return (cmd + length + sum(data)) & 0xFF


class MockSpiSlave:
    """Simulates an external SPI peripheral (e.g. SPI EEPROM/Sensor) attached to MISO."""
    def __init__(self):
        # 256-byte internal register map for simulation
        self.regs = [((i * 7 + 0x33) & 0xFF) for i in range(256)]
        self.addr_ptr = 0

    def transfer(self, mosi_byte):
        """Full-duplex byte transfer: returns MISO byte while accepting MOSI byte."""
        miso_byte = self.regs[self.addr_ptr & 0xFF]
        # Increments address pointer on every access
        self.addr_ptr = (self.addr_ptr + 1) & 0xFF
        return miso_byte


def design_model(rx_packets):
    """
    High-level transaction model that simulates the entire Bridge + SPI Slave.
    Takes a list of high-level request packets, outputs the expected TX byte stream.
    """
    spi_slave = MockSpiSlave()
    expected_tx_stream = []

    for pkt in rx_packets:
        cmd = pkt["cmd"]
        data = pkt["data"]
        length = len(data) if cmd != CMD_READ else pkt["read_len"]
        corrupt_chksum = pkt.get("corrupt_chksum", False)

        # 1. Packet validation
        calc_chksum = compute_chksum(cmd, length, data)
        actual_chksum = (calc_chksum ^ 0xFF) if corrupt_chksum else calc_chksum

        if corrupt_chksum:
            # Bridge detects checksum error, returns error response
            resp_status = STATUS_CHECKSUM_ERROR
            resp_data = []
        elif cmd not in [CMD_WRITE, CMD_READ, CMD_TRANSCEIVE, CMD_STATUS]:
            resp_status = STATUS_INVALID_CMD
            resp_data = []
        elif cmd == CMD_WRITE:
            # SPI Write: send data over MOSI, discard MISO
            for b in data:
                spi_slave.transfer(b)
            resp_status = STATUS_OK
            resp_data = []
        elif cmd == CMD_READ:
            # SPI Read: send dummy 0x00, capture MISO
            resp_data = [spi_slave.transfer(0x00) for _ in range(length)]
            resp_status = STATUS_OK
        elif cmd == CMD_TRANSCEIVE:
            # Full-duplex: send MOSI, capture MISO
            resp_data = [spi_slave.transfer(b) for b in data]
            resp_status = STATUS_OK
        elif cmd == CMD_STATUS:
            # Status check: returns bridge ready status (0x01)
            resp_status = STATUS_OK
            resp_data = [0x01]

        # 2. Build Response Packet
        resp_len = len(resp_data)
        resp_chksum = compute_chksum(resp_status, resp_len, resp_data)
        resp_frame = [SYNC_RESP, resp_status, resp_len] + resp_data + [resp_chksum]
        expected_tx_stream.extend(resp_frame)

    return expected_tx_stream


def make_directed_packets():
    """Generates directed test scenarios for protocol corner cases."""
    packets = []

    # 1. Ping / Status Query
    packets.append({
        "desc": "Bridge Status Query",
        "cmd": CMD_STATUS,
        "data": [0x00]
    })

    # 2. Single Byte SPI Write
    packets.append({
        "desc": "Single-byte SPI Write",
        "cmd": CMD_WRITE,
        "data": [0x55]
    })

    # 3. Multi-byte SPI Read (4 bytes)
    packets.append({
        "desc": "4-byte SPI Read",
        "cmd": CMD_READ,
        "read_len": 4,
        "data": [0x00] * 4
    })

    # 4. Maximum Burst Transceive (16 bytes boundary check)
    burst_data = [(0x10 + i) for i in range(16)]
    packets.append({
        "desc": "16-byte Burst Transceive (Boundary test)",
        "cmd": CMD_TRANSCEIVE,
        "data": burst_data
    })

    # 5. Checksum Error Injection (Must be cleanly rejected)
    packets.append({
        "desc": "Intentional Checksum Error Injection",
        "cmd": CMD_WRITE,
        "data": [0xDE, 0xAD, 0xBE, 0xEF],
        "corrupt_chksum": True
    })

    # 6. Invalid Command Injection (Must return STATUS_INVALID_CMD)
    packets.append({
        "desc": "Invalid Command Code (0x99)",
        "cmd": 0x99,
        "data": [0x12, 0x34]
    })

    return packets


def make_random_packets(count=15):
    """Generates pseudo-random valid packets."""
    random.seed(123)  # Fixed seed for reproducibility
    packets = []
    for idx in range(count):
        cmd = random.choice([CMD_WRITE, CMD_READ, CMD_TRANSCEIVE])
        pkt_len = random.randint(1, 8)
        data = [random.randint(0, 255) for _ in range(pkt_len)]
        packets.append({
            "desc": f"Random Transaction #{idx+1} (CMD: {cmd:02x}, LEN: {pkt_len})",
            "cmd": cmd,
            "read_len": pkt_len,
            "data": data
        })
    return packets


def packet_to_raw_bytes(pkt):
    """Converts a packet dictionary into raw serialized byte stream."""
    cmd = pkt["cmd"]
    data = pkt["data"]
    length = len(data) if cmd != CMD_READ else pkt["read_len"]
    corrupt = pkt.get("corrupt_chksum", False)
    chksum = compute_chksum(cmd, length, data)
    if corrupt:
        chksum = chksum ^ 0xFF
    return [SYNC_REQ, cmd, length] + data + [chksum]


def main():
    directed = make_directed_packets()
    random_pkts = make_random_packets(20)
    all_packets = directed + random_pkts

    raw_rx_stream = []
    for pkt in all_packets:
        raw_rx_stream.extend(packet_to_raw_bytes(pkt))

    expected_tx_stream = design_model(all_packets)

    import os
    out_dir = os.path.join("verification", "test_vectors")
    if not os.path.isdir(out_dir):
        out_dir = "."
    with open(os.path.join(out_dir, "stim.hex"), "w", newline="\n") as fs, open(os.path.join(out_dir, "exp.hex"), "w", newline="\n") as fe:
        fs.write("// UART RX Input Byte Stream (stim.hex)\n")
        for b in raw_rx_stream:
            fs.write(to_hex_byte(b) + "\n")

        fe.write("// UART TX Expected Response Byte Stream (exp.hex)\n")
        for b in expected_tx_stream:
            fe.write(to_hex_byte(b) + "\n")

    print("=================================================================")
    print(" UART-TO-SPI BRIDGE: GOLDEN REFERENCE MODEL COMPLETE")
    print("=================================================================")
    print(f"Total Transactions       : {len(all_packets)} ({len(directed)} directed, {len(random_pkts)} random)")
    print(f"Wrote stim.hex (UART RX) : {len(raw_rx_stream)} bytes")
    print(f"Wrote exp.hex  (UART TX) : {len(expected_tx_stream)} bytes")
    print(f"Sample Stimulus Bytes    : {[f'0x{b:02x}' for b in raw_rx_stream[:8]]}")
    print(f"Sample Response Bytes    : {[f'0x{b:02x}' for b in expected_tx_stream[:8]]}")
    print("Corner Cases Covered     : Burst size 16, Checksum Error, Invalid Opcode, Read/Write/Full-duplex")
    print("=================================================================")


if __name__ == "__main__":
    main()
