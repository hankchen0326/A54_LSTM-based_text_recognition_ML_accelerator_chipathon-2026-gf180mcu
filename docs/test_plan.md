# A54 post-silicon test plan

This plan tests the fabricated `A54_A` block, a 16-lane fixed-weight INT8 LSTM
accelerator with an 8-bit command/response interface. It covers electrical
bring-up, protocol checks, and bit-exact inference checks against the Python
reference model. The target operating point is 5.0 V and a 10 MHz clock, as
recorded in `PIN_MAP.csv` and `constraints/A54_A.sdc`.

Test owner: **Xuhe Qian**. On November 3, 2026, the team confirmed that an FPGA,
voltage translation, and test instruments are available for testing the chip.
RTL simulation is the current verification evidence; physical measurements
will be recorded after packaged chips or a suitable die test fixture arrive.

## Equipment and connections

Use the FPGA as a synchronous pattern generator and response collector, with a
host computer for vector generation, comparison, and logs. Use a regulated,
current-limited supply, multimeter, oscilloscope or logic analyzer, and a
socketed carrier or suitable probe fixture with local decoupling.

- Connect all assigned supply/return connections and use a common FPGA/tester
  ground. Map the final package or carrier pinout to the logical pad slots in
  [`PIN_MAP.csv`](../PIN_MAP.csv) before powering the part; these pad slots are
  not package pin numbers.
- Drive `clk`, active-low `rst_n`, `cmd_valid`, and `cmd_data[7:0]` from the FPGA.
  Capture `rsp_valid` and `rsp_data[7:0]` at the FPGA.
- Use direction-controlled level translation between the FPGA's I/O voltage
  and the ASIC's 5 V domain. The nine response signals are outputs from the
  ASIC despite their `bidirectional` pad type in `info.yaml`; do not drive them
  from the FPGA. The physical wrapper fixes their output enables high.
- Confirm the assembled board's approved supply, pad levels, current limit,
  and power sequence before first power-up. Avoid driving an unpowered ASIC.
  Begin at a slow clock, then test at 1 MHz and the 10 MHz target.

Record equipment models, FPGA board, carrier revision, level translators,
package-to-pad mapping, and supply/current-limit settings in the run log.

## Protocol and timing

The ASIC samples commands on the rising edge of `clk`. Hold each command byte
stable for one rising edge with `cmd_valid=1`, then insert at least one idle
cycle. Load commands require a second valid byte containing signed two's
complement INT8 data. Leave at least one idle cycle after that data byte before
starting computation or reading the loaded state, allowing the registered
load to reach the lanes. Hold reset low for at least four complete clocks;
release it away from a rising edge and wait two clocks before sending commands.

For initial bench operation, change commands on falling edges and capture
responses on the following falling edge, after checking the board's measured
propagation delay. `rsp_valid` can be only one clock wide, so capture every
cycle rather than polling from host software. At 10 MHz, verify that level
translation and board delay fit the capture window. An FPGA implementation
needs appropriate I/O and forwarded-clock constraints.

| Command | Second byte | Expected behavior |
| --- | --- | --- |
| `00` through `07` | Input value | Load one input, broadcast to all lanes |
| `10` through `1F` | State value | Load hidden state for lane 0 through 15 |
| `20` through `2F` | State value | Load cell state for lane 0 through 15 |
| `30` | None | Start computation when idle; later emit `D0` |
| `40` through `4F` | None | Return hidden state for the selected lane |
| `50` through `5F` | None | Return cell state for the selected lane |
| `60` | None | Return `{done,busy,6'b0}`; idle is `00` |
| `A8` | None | Return signature `A8` |
| `A9` | None | Return protocol version `16` |
| `FF` | None | Return invalid-command code `EE` |

The `done` status bit is transient. For normal inference, issue no other
commands between `30` and the `D0` response: another command can overwrite a
completion response in the same cycle. The host should enforce a 1000-clock
completion timeout (100 microseconds at 10 MHz). Missing or unexpected response
bytes are failures; record them before resetting for diagnosis.

## Test sequence and acceptance criteria

| Test | Procedure | Pass criterion |
| --- | --- | --- |
| T01 assembly and power | Inspect orientation and continuity with power off. Hold reset, apply the approved supply sequence, and measure rails and current. | Correct rail voltage, no shorts, no supply current-limit event, and stable operation. Record actual current; no measured-silicon current limit is claimed by this plan. |
| T02 reset and identity | Reset, query `A8`, `A9`, and `60`; read all 16 hidden and cell states before loading. | Responses are `A8`, `16`, `00`; all 32 state bytes are zero. Repeat after power cycling. |
| T03 digital connectivity | For each lane, load and read back `00`, `FF`, `55`, `AA`, walking-one and walking-zero patterns in both state registers while idle. Verify other lanes retain their values. | Exact readback on every state byte and no unintended cross-lane writes. |
| T04 known inference | Load initial states and the first input vector below; issue `30`, capture `D0`, then read all hidden/cell states. | Completion within timeout and all 32 bytes exactly match transaction 0 in the golden JSON. |
| T05 recurrent inference | Without reloading hidden/cell states, load the second input vector, run again, and read all lanes. | All 32 bytes exactly match transaction 1 in the golden JSON. |
| T06 arithmetic coverage | Use the Python model to generate all-zero, all-127, all-minus-128, alternating-sign, and 1000 seeded random input/state cases; run all 16 lanes. Include recurrent sequences and both freshly loaded and retained states. | Exact integer equality to the model for every output; no floating-point tolerance. Log the seed and every input/state vector. |
| T07 protocol recovery | Send `FF` while idle; reset after an incomplete two-byte load and during computation; repeat identity and known inference. | `FF` returns `EE`; reset clears protocol/state and the next valid test passes. |
| T08 clock and repeatability | Repeat T02 through T05 at the initial slow clock, 1 MHz, and 10 MHz at nominal supply; run at least 1000 inference transactions at 10 MHz. | No timeout or data mismatch. Record frequency, supply, current, and ambient temperature. |

Use an external tester watchdog for T04 through T08. Stop on a power or current
anomaly. Any voltage/temperature characterization beyond nominal conditions
requires the assembled part's approved limits and is additional to this plan.

## Golden model and FPGA assets

The arithmetic oracle is
[`layout/verification/functional/golden_model.py`](../layout/verification/functional/golden_model.py).
It models the actual fixed coefficients, lane offsets, activation lookup
tables, arithmetic shifts, and INT8 saturation. Signed state bytes are Q1.7;
comparison uses their exact integer representations.

The committed
[`golden_vectors.json`](../layout/verification/functional/golden_vectors.json)
contains initial state `h[lane] = lane - 8`, `c[lane] = 2*lane - 15`, followed by
these two recurrent transactions:

1. `[47, -45, 36, -42, 14, 25, -22, 38]`
2. `[-55, -26, -40, -10, -63, 46, 22, -13]`

For example, lane 0 must return `(h,c) = (-5,-4)` after transaction 0 and
`(-22,-41)` after transaction 1. Always compare all 16 lanes, not just lane 0.
For T06, call `step(inputs, h_prev, c_prev, lane)` from the same model and save
the generated expectations before running the hardware.

[`fpga/lstm16x_fpga_bist.sv`](../fpga/lstm16x_fpga_bist.sv) is the existing
synthesizable reference controller recovered from the team's local project.
It checks the signature and the first inference vector across all lanes;
`test_done=1` and `test_pass=1` indicate that this limited sequence passed.
It is not the full T01 through T08 suite. Its testbench verifies logical
interoperation with the ASIC RTL; board-specific pin assignments, clock phase,
timing constraints, voltage translation, and an external timeout must be
provided for the actual FPGA board. Its internal completion-wait state has no
watchdog. No board-tested bitstream is claimed here.

## Reproduce the RTL checks

From the repository root on a system with Python 3 and Icarus Verilog:

```sh
mkdir -p sim_build/tapeout_tests
python3 layout/verification/functional/golden_model.py \
  --write-vectors sim_build/tapeout_tests/golden_vectors.json
python3 -c 'import json; from pathlib import Path; assert json.loads(Path("sim_build/tapeout_tests/golden_vectors.json").read_text()) == json.loads(Path("layout/verification/functional/golden_vectors.json").read_text()); print("GOLDEN VECTORS PASS")'

iverilog -g2012 -s tb_A54_A -o sim_build/tapeout_tests/wrapper.vvp \
  tb/tb_A54_A.sv rtl/A54_A.v rtl/core/*.v
vvp sim_build/tapeout_tests/wrapper.vvp

iverilog -g2012 -s tb_lstm16x_top -o sim_build/tapeout_tests/core.vvp \
  tb/tb_lstm16x_top.sv rtl/core/*.v
vvp sim_build/tapeout_tests/core.vvp

iverilog -g2012 -s tb_fpga_bist -o sim_build/tapeout_tests/fpga.vvp \
  tb/tb_fpga_bist.sv fpga/lstm16x_fpga_bist.sv rtl/core/*.v
vvp sim_build/tapeout_tests/fpga.vvp
```

Expected messages are `GOLDEN VECTORS PASS`,
`WRAPPER PASS: signature=a8`,
`PASS: 22-pin lstm16x_top matches Python golden vectors`, and
`PASS: FPGA BIST verified the 22-pin ASIC protocol`.
These checks run the digital RTL at a 10 MHz simulated clock. They cover the
wrapper signature, two all-lane recurrent vectors, and the reference tester;
they do not establish physical board operation or timing signoff.

## Records and completion

For each chip, retain its identifier, repository commit and GDS checksum,
operator, date, equipment/board setup, supply and clock settings, measured
current, input vectors and seeds, expected/observed bytes, completion latency,
and pass/fail results. Save logic-analyzer traces for first bring-up and any
failure. Add a post-silicon results report to the repository after testing.

The functional acceptance target is T01 through T08 passing at nominal supply
through 10 MHz. Xuhe Qian will perform the physical tests using the available
equipment. The committed RTL logs provide simulation evidence only; silicon
results will be reported when measured.
