# FPGA Object Detection – context for the agent

A Verilog design for the PYNQ-Z1 board (Zynq-7020, `xc7z020clg400-1`) that finds, boxes and counts the bright objects in a photo. The whole processing runs in the FPGA; Python only reads the picture, sends the pixels and draws the boxes. The project started from a university assignment (brownfield) and is verified in simulation only: nothing has run on a board yet.

## Before doing anything, read

- `doc/requirements.md`: use cases (UC), processing rules (PR1–PR10), FR1 (division of work), non-functional requirements (NFR), open questions.
- `doc/design.md`: pipeline, glossary, invariants (I1–I6), stream formats, registers, board architecture, test strategy.
- `doc/guidelines.md`: language, rules for the code, layout, tools, tests, workflow.
- `doc/original-analysis.md`: the university version and its problems (K1–K8), the starting point of the specs.
- `doc/ccl-algorithm.md` before touching the labeller.

What is not written in `doc/` must not be invented: if information is missing or two documents disagree, **ask** instead of choosing.

## Essential rules (details in `doc/guidelines.md`)

- **Language:** everything in English: documents, specs, code, comments, commits.
- **FPGA does the work:** no processing step in Python (FR1). Plain Verilog-2001, no vendor IP inside the detector (NFR1).
- **Bit-exact:** every RTL result equals `model/reference.py`, which is built on Pillow and SciPy, not on a copy of the hardware.
- **Tests:** `pytest` (Icarus Verilog by default, `--sim vivado --vivado-dir=PATH` for xsim). A failing test is fixed at its cause, never by loosening the comparison.
- **Honest numbers:** never state frequencies, resources or board results that a tool has not measured.
- **No machine paths in the code:** simulators come from `PATH`, `ICARUS_BIN`, `XILINX_VIVADO`, `VIVADO_DIR` or arguments.
- No window opens unless asked (`--show`).

## Workflow

1. Documentation in `doc/` before any spec.
2. Specs with OpenSpec (`openspec/`): proposal → specs → design → tasks → apply → verify → archive. `openspec/specs/` always describe the current behaviour; check with `npx openspec validate --all --strict`.
3. Generated code is read and understood before it is committed.

## Commits

**Do not commit without the user's explicit go-ahead.** One commit per logical step, English message in conventional commits style. **Never create the remote repository, push or publish a release without Marco's explicit approval.** Generated files (`build/`, `results/`, Vivado logs, `node_modules/`) and the university zip files are never committed.
