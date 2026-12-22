# Project guidelines

> These guidelines are the context given to people and to AI agents. An agent does not know a rule that is not written here.

## 1. Language

| What | Language |
|---|---|
| Documentation (`doc/`, `openspec/`, README, changelog, commit messages) | **English** |
| Everything in `rtl/`, `tb/`, `model/`, `tests/`, `scripts/`, `pynq/` (names, comments, docstrings, messages, tests) | **English** |

Every concept has one English name, used in the documents and in the code (glossary in `design.md` §1). The project finds *where* the objects are, not *what* they are: never describe it as identifying or classifying them.

## 2. Principles for the code

1. **The FPGA does the work (FR1).** Python only reads the picture, sends the pixels, receives the results and draws them. A processing step that runs in Python is a bug, not a shortcut.
2. **Plain Verilog-2001, no vendor IP inside the detector (NFR1).** Xilinx IP is allowed only around it, in the PYNQ-Z1 block design (Zynq PS, AXI DMA, interconnect).
3. **One module per pipeline step**, joined by AXI4-Stream valid/ready handshakes. Every module accepts backpressure: no pixel is dropped or duplicated when the next stage pauses.
4. **Simple, readable code.** Only the logic the requirements ask for, no speculative features. Edge cases are handled only when a requirement or a spec names them.
5. **Comments say why**, and state invariants and limits; they do not repeat what the code says. Every Verilog module starts with a header comment (what it does, interface, algorithm, limits). Every Python module has a docstring; Python code has type hints.
6. **Bit-exact results (NFR4).** Every module gives exactly the result of the reference model in `model/reference.py`. The model is built on independent libraries (Pillow, SciPy), not on a copy of the hardware algorithm.
7. **Measured facts only (NFR7).** Frequencies, resources, cycle counts and board results are written only after a tool has measured them, with the tool named. Nothing is claimed about the board until it has run there.
8. **No hidden machine settings (NFR5).** No absolute path in the code: tools are found through `PATH`, environment variables or command-line arguments.

## 3. Architecture

The detector is a chain of streaming stages; Python sits only at the two ends.

```mermaid
flowchart LR
    HOST["host: scripts/run.py or pynq driver<br/>read picture, send pixels"] -->|"RGB pixels<br/>AXI4-Stream"| DET
    subgraph DET["detector (FPGA)"]
        G["rgb_to_gray"] --> D["box_downscale"] --> T["threshold"] --> M["majority3x3"] --> L["ccl_bbox"]
    end
    REG["AXI4-Lite registers"] -.settings, status.-> DET
    DET -->|"result words<br/>AXI4-Stream"| DRAW["host: draw the boxes"]
```

The test side mirrors it:

```mermaid
flowchart TD
    TESTS["tests/ (pytest)"] --> RUN["model/hwsim.py: simulator runner"]
    TESTS --> REF["model/reference.py: expected result"]
    RUN --> TB["tb/: one testbench per module"]
    TB --> RTL["rtl/: design"]
```

- **rtl/**: the design, one module per file. Only synthesisable Verilog-2001.
- **tb/**: one testbench per module, plus the system testbench and the stream drivers. Testbenches read and write text files; they do not decide whether a test passes.
- **model/**: reference model, synthetic pictures, simulator runner. It never imports from `rtl/` or `tb/` and never copies the hardware algorithm.
- **tests/**: pytest; every test compares a simulation with the reference model.
- **scripts/**: command-line tools for people (`run.py`, `generate_image.py`) and the Vivado scripts.
- **pynq/**: the driver that runs on the board.

The block diagram of the detector is `doc/diagrams/block_diagram.svg` (hand-written SVG). Mermaid is used only for small diagrams inside the markdown documents.

## 4. Repository layout

```
doc/                  documentation (requirements, design, guidelines, analyses, diagrams)
openspec/             specifications (OpenSpec)
rtl/                  Verilog design
tb/                   Verilog testbenches
model/                reference model, test pictures, simulator runner
tests/                pytest suite
scripts/              run.py, generate_image.py, vivado/
pynq/                 PYNQ-Z1 driver
images/               test photos
```

Generated files go to `build/` and `results/`, never next to the sources, and are not committed.

## 5. Tools and environment

- **Python 3.12** or later with NumPy, Pillow, SciPy and pytest (`requirements.txt`).
- **Icarus Verilog 12**: the default simulator, free, used by the tests and by GitHub Actions. Found on `PATH` or in `ICARUS_BIN`.
- **Vivado 2024.1** (optional, the free edition supports the Zynq-7020): second simulator, implementation, bitstream. Found in `XILINX_VIVADO`, `VIVADO_DIR` or `--vivado-dir`.
- **Node.js**, only for the OpenSpec command line (`npm install`, then `npx openspec ...`).
- Target: PYNQ-Z1 board, `xc7z020clg400-1`, 100 MHz clock.

## 6. Tests

- `pytest`. Every processing rule (PR1–PR10) and every invariant (I1–I6) is checked by at least one test.
- Every RTL test compares the simulator output with the reference model **word for word**, `tlast` included. The model tests (`test_model.py`) need no simulator.
- Streams are also tested with random pauses on the input and on the output.
- One test for every bug fixed, written before the fix.
- **A failing test is fixed at its cause.** Never loosen a comparison to make a test pass.
- Test names describe the behaviour: `test_<behaviour>` or `test_<behaviour>_when_<condition>`.

## 7. Workflow with OpenSpec and AI agents

- **Documentation first.** Use cases, rules and design choices are written in `doc/` before any spec. The agent reads `doc/` and does not invent what is not written there.
- **Brownfield start.** The project begins from the university version (`original-analysis.md`). Its behaviour is the baseline in `openspec/specs/`; every change to it is an OpenSpec change.
- Every change goes proposal → specs → design → tasks → apply → verify → archive. Archiving merges the change into `openspec/specs/`, which always describe the current behaviour.
- `npx openspec validate --all --strict` must pass before a commit that touches `openspec/`.
- Code written by an agent is **read and understood** before it is committed.
- One commit per logical step, in English, in *conventional commits* style (`feat:`, `fix:`, `docs:`, `test:`, `chore:`, `ci:`).
- **No remote repository, no push and no release without Marco's explicit approval.**
