# RTL regression results

The tests below passed on November 3, 2026, using Icarus Verilog 14.0 devel
`s20251012-145-g9b0d46b4-dirty` in the local
`hpretl/iic-osic-tools:chipathon26` container image. Each testbench uses a
100 ns clock period (10 MHz). The silicon RTL is unchanged from project
commit `6c4c8fc0b5fe6c2a7b2a5cdbe2b1ea6674a5e48a`.

| Check | Result | Evidence |
| --- | --- | --- |
| Physical wrapper signature | PASS, response `A8` | [wrapper_rtl.log](wrapper_rtl.log) |
| All 16 lanes, two recurrent input vectors | PASS, exact hidden/cell state matches | [core_rtl.log](core_rtl.log) |
| FPGA reference controller against ASIC RTL | PASS, signature and first all-lane inference | [fpga_rtl.log](fpga_rtl.log) |
| Regenerated Python golden vectors | PASS, parsed JSON equals the committed vector file | `layout/verification/functional/golden_model.py` and `golden_vectors.json` |
| Submission configuration | PASS, 22 unique pads, GDS/netlist present, top `A54_A` | `scripts/validate_submission.py` |
| Export control reference and file integrity | PASS, referenced DOCX equals the supplied original byte for byte | [documents/README.md](../../documents/README.md) |

The testbenches restore the missing top-level `tb/` assets from the team's
existing verification files. Reset/start stimulus is driven away from rising
clock edges to avoid testbench races. The FPGA reference controller is also
included under `fpga/` so its test can be reproduced without external sources.

See the [test plan](../../docs/test_plan.md#reproduce-the-rtl-checks) for exact
compile/run commands and the separate physical test sequence. These are RTL
simulation results; no silicon measurements or board-tested FPGA bitstream
are asserted.
