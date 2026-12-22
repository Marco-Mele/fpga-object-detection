# FPGA Object Detection

A Verilog design for the PYNQ-Z1 board (Zynq-7020) that finds the bright objects on a dark background in a photo, draws a box around each one and counts them, with the whole processing in the FPGA.

> **Work in progress.** The whole processing now runs in the detector and is verified in simulation against the reference model; the implementation for the PYNQ-Z1 board comes next.

## Run

```bash
pip install -r requirements.txt
python scripts/run.py images/lemons.png --check
```

Icarus Verilog must be on `PATH` or in `ICARUS_BIN`; `--sim vivado` uses the Vivado simulator, `--sim model` only the reference model. The pictures with the boxes go to `results/`.

## Where to find things

- `doc/`: requirements, design, labelling algorithm, guidelines and the analysis of the university version (**read before changing the code**)
- `model/`, `tests/`: reference model and pytest suite (`pytest`)
- `images/`: test photos
- `scripts/generate_image.py`: synthetic test pictures
- `rtl/`, `tb/`: the detector in Verilog and its testbenches
- `scripts/run.py`: reads the pictures, runs the detector in simulation and draws the boxes

## License

[MIT](LICENSE), Alessia Lodi and Marco Melegatti.
