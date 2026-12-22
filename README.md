# FPGA Object Detection

A Verilog design for the PYNQ-Z1 board (Zynq-7020) that finds the bright objects on a dark background in a photo, draws a box around each one and counts them, with the whole processing in the FPGA.

> **Work in progress.** The repository still holds the university version, where the FPGA only labels the pixels and Python does the rest. It is being rewritten from there: the requirements and the design come first, then the specs (OpenSpec), then the code.

## Where to find things

- `doc/`: requirements, design, labelling algorithm, guidelines and the analysis of the university version (**read before changing the code**)
- `model/`, `tests/`: reference model and pytest suite (`pytest`)
- `images/`: test photos
- `scripts/generate_image.py`: synthetic test pictures
- `rtl/`, `tb/`, `run_pipeline.py`: the university version, as delivered

## License

[MIT](LICENSE), Alessia Lodi and Marco Melegatti.
