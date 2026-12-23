# UART / Ethernet (RGMII) bridge

VHDL design for the Intel **Cyclone 10 LP evaluation kit** (10CL025YU256I7G), built with
**Quartus Prime Lite 23.1std.1**.

## What's in the design

```
RGMII PHY -> rgmii_rx -> uart_sync_fifo -> uart_tx -> PC        (Ethernet to UART: in the design)
PC -> uart_rx -> uart_to_rgmii_bridge -> RGMII PHY              (UART to Ethernet: written, not connected)
```

- Raw bytes received from Ethernet are sent to the PC over UART at 921600 baud.
- The UART-to-Ethernet instance in `rtl/top.vhd` is commented out, so the RGMII TX pins are held at 0.
- `rtl/eth_crc32.vhd` is not used by `top` yet.
- `led` blinks at 1 Hz (design is running). Sending ASCII `2` / `3` over UART turns
  `uart_led_xor` on / off.

## Folders

| Folder | Contents |
|---|---|
| `rtl/` | Design source. `top.vhd` is the top level |
| `ip/` | Quartus-generated IP, one folder per core |
| `constraints/` | `SDC1.sdc` timing constraints |
| `quartus/` | Quartus project. Everything else in here is build output |
| `verification/` | Testbenches |
| `layouts/`, `project.toml` | NVC Studio waveform layouts and project file |
| `python_scripts/` | PC-side tools (need `pyserial` and `scapy`) |
| `scripts/` | Command-line build and simulation |
| `docs/` | Board schematic (not in git) |
| `archive/ledtest/` | The old `C:\fpga` project, for reference only (see below) |

## Build

Open `quartus/uart_ethernet_bridge.qpf` in Quartus and compile, or from this folder run:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build.ps1
```

Add `-Program` to load the result onto the board over JTAG. The bitstream is
`quartus/output_files/uart_ethernet_bridge.sof`.

## Simulate

Open this folder in NVC Studio, or run every testbench from the command line:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\simulate.ps1
```

Add a testbench name, such as `uart_rx_tb`, to run just one. Waveforms go to `build/waves/`.
The testbenches don't check their own results: a clean run only means nothing crashed.
Testbenches that use the IP need Intel's `altera_mf` library, installed once with `nvc --install quartus`.

## IP

| Core | Used by | Purpose |
|---|---|---|
| `pll_test` | `top` | 50 MHz in, 100 MHz and 125 MHz out |
| `rgmii_rx_clk` | `rgmii_rx` | Shifts the 125 MHz receive clock by -2 ns |
| `ddr_rxd`, `ddr_ctl` | `rgmii_rx` | DDR input for data and control |
| `uart_sync_fifo` | `top`, `uart_to_rgmii_bridge` | Dual-clock FIFO |
| `rgmii_ddrio`, `tx_ctl_ddrio` | `uart_to_rgmii_bridge` | DDR output for data and control |

To change a core, open its `.vhd` in the Quartus IP wizard and keep it in the same folder.

## Known issues

1. **`eth_crc32` gives the wrong CRC.** For `01..09` it returns `3A5E7591`; Ethernet CRC-32 is
   `40EFAB9E`. `next_crc` reverses the input byte, but its equations already assume that, so the
   two cancel out. Fix this before using it for transmit.
2. **`SDC1.sdc` has the wrong board clock period.** It says 10 ns (100 MHz), but the PLL is set up for
   50 MHz (20 ns). Timing is checked against a clock twice as fast as the real one: safe, but too strict.
3. **`SDC1.sdc` has a rule that does nothing.** The `uart_rx_pin_d1` / `_d2` false path names registers
   that are now called `uart_rx_sync`, so Quartus ignores it.
4. **Two Python scripts don't match the current design.** `serial_test.py` and `pyserial_test.py` expect
   UART loopback, but UART TX now carries Ethernet data. `serial_test.py` also defaults to 9600 baud.
   Use `read_uart.py` and `send_custom_packet.py`.

## Picking it up again

1. Fix `eth_crc32`, and make its testbench compare against the expected value.
2. Correct the SDC clock period.
3. Reconnect `uart_to_rgmii_bridge` in `top.vhd`, then add preamble/SFD and the CRC to the transmitted frame.

## `archive/ledtest`

The previous project, last built on 13 April 2026. `ledtest.sof` is the bitstream from that
build. `ledtest.qpf` won't compile from here, because its source and IP paths point to the old locations.

- `rtl_as_built/`: the RTL as it was before the clean-up that renamed signals. `eth_crc32.vhd` there is
  newer than that build, which didn't use it.
- `signaltap/`: SignalTap captures (30 MB, not in git). They use the old signal names.
- `ledtest.vhd`: an early top level, replaced by `rtl/top.vhd`.
