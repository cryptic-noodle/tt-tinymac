![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg) ![](../../workflows/fpga/badge.svg)

# Flexible 8-bit Streaming MAC

A weight-stationary multiply-accumulate unit for [Tiny Tapeout](https://tinytapeout.com) (sky130, 1x1 tile, 50 MHz). Nine 8-bit weights are loaded once and kept on chip. Unsigned 8-bit activations then stream in at one per clock, and the unit produces a 24-bit dot product for each 1x1, 2x2 or 3x3 window (1, 4 or 9 MACs). Windows follow each other with no idle cycles, and a shadow register lets the previous result be read out while the next one accumulates.

Full description, pin usage and test procedure: [docs/info.md](docs/info.md).

## Interface

| Pin | Function |
|---|---|
| `ui_in[7:0]` | Weight (load mode) or activation (compute mode) |
| `uo_out[7:0]` | One byte of the latched 24-bit result |
| `uio_in[0]` | MODE: 1 = load weights, 0 = compute |
| `uio_in[1]` | VALID_IN: activation is valid this clock |
| `uio_in[2]` | LATCH_AND_CLEAR: latch the sum and start a new window |
| `uio_in[4:3]` | WINDOW_SIZE: `00` 1x1, `01` 2x2, `1x` 3x3 |
| `uio_in[6:5]` | READ_SEL: result byte 0, 1 or 2 |

## Repository layout

- `src/tt_um_flex_mac.v`: the design
- `test/`: cocotb testbench (`cd test && make`)
- `info.yaml`: Tiny Tapeout project metadata and pinout
- `docs/info.md`: datasheet text

## Build

The GitHub Actions in `.github/workflows` harden the design with [LibreLane](https://www.zerotoasiccourse.com/terminology/librelane/) and run the tests. To build locally, see the [local hardening guide](https://www.tinytapeout.com/guides/local-hardening/).
