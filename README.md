# A54 A-block wrapper

## January tapeout documentation

- [Export control form](documents/Export_Control_GF_Rev8.2.docx), referenced by
  `project.export_control` in [info.yaml](info.yaml).
- [Post-silicon test plan](docs/test_plan.md), including equipment, FPGA
  interface, test sequences, acceptance criteria, and reproducible RTL checks.
- Test owner: **Xuhe Qian**. The team has confirmed access to an FPGA, voltage
  translation, and test instruments for chip testing.

The export control form is the team-provided original, including its existing
signature image. Questions 10, 12, and 16 are retained as supplied, per the
team's instruction that no further entries are needed for this submission.

## Design

This directory contains a separate physical-design wrapper for the existing
`lstm16x_top` RTL.  The LSTM implementation is unchanged.  The new top-level
module, `A54_A`, exposes exactly the internal pad-cell terminals specified by
the organizer's latest `A54_A.def` template.

Physical requirements:

- origin: `(0, 0)`
- die/PR boundary: `1110 um x 1110 um`
- DEF template: `organizer_def/A54/project_defs/A/A54_A.def`
- final top cell: `A54_A`
- external pad assignments: 22 entries in `info.yaml`
- internal pad-cell interface terminals: 125, exactly matching the DEF template

The response pads are configured as outputs (`OE=1`, `IE=0`) with weak pulls
disabled.  Clock, reset, command-valid, and command-data pads are configured as
inputs with weak pulls disabled.

This package contains the final closed-ring implementation. It uses separate
30 um Metal5 rings for VDD and VSS. All six VDD and six VSS access shapes have
independent stacked-via entry paths. The generated Via2, Via3, and Via4 arrays
use a 0.66 um center pitch. With 0.26 um cuts, this gives 0.40 um cut-to-cut
spacing, above the 0.36 um requirement for arrays of 4x4 or larger. Each supply
ring is connected to the vertical Metal4 PDN through 10,080 Via4 cuts.

The final GDS has 0.001 um DBU and one exact 1110 um x 1110 um boundary on
layer 0/0. The organizer DEF comparison reports no changed, missing, or extra
terminals.

Run the wrapper RTL test from this directory:

```sh
iverilog -g2012 -s tb_A54_A -o tb_A54_A.vvp tb/tb_A54_A.sv rtl/A54_A.v rtl/core/*.v
vvp tb_A54_A.vvp
```

The expected final line is `WRAPPER PASS: signature=a8`.
The [test plan](docs/test_plan.md#reproduce-the-rtl-checks) also provides
commands for the full 16-lane arithmetic regression and FPGA tester simulation.

## Final signoff results

- Magic DRC: 0
- GF180 KLayout Via2 rules: 0 markers, including V2.2b
- GF180 KLayout Via3 rules: 0 markers, including V3.2b
- GF180 KLayout Via4 rules: 0 markers, including V4.2b
- Netgen LVS: circuits match uniquely; all reported mismatch counts are 0
- KLayout-versus-Magic stream-out XOR: 0 differences
- illegal overlap: 0
- VDD/VSS same-layer contacts: 0 on Metal1 through Metal5
- VDD worst IR drop: 0.00598 V (0.12% of 5 V)
- VSS worst ground rise: 0.0192 V (0.38% of 5 V)
- OpenROAD EM maximum reported current: 0.00373 A on VDD and 0.0106 A on VSS
- OpenROAD power-grid connectivity: all shapes connected on both VDD and VSS
- GDS DBU: 0.001 um
- boundary on layer 0/0: exactly 1110 um x 1110 um

Raw reports are included under `verification/`. The standard LibreLane GF180
configuration does not automatically run a KLayout deck, so the GF180 Via2,
Via3, and Via4 rule tables were also run directly against the final GDS. Their
original `.lyrdb` databases and logs are under
`verification/drc/klayout_via_rules/`.
