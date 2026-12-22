import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from model import hwsim  # noqa: E402


def pytest_addoption(parser):
    parser.addoption("--sim", default="icarus", choices=["icarus", "vivado"],
                     help="simulator for the RTL tests (default: icarus)")
    parser.addoption("--vivado-dir", default=None,
                     help="Vivado install folder (default: $XILINX_VIVADO)")
    parser.addoption("--netlist", default=None,
                     help="post-implementation netlist of object_detector_axi "
                          "(write_verilog -mode funcsim) used by the system tests "
                          "instead of the RTL; needs --sim vivado")


@pytest.fixture(scope="session")
def run_sim(request):
    """Returns hwsim.simulate bound to the simulator chosen on the command line."""
    simulator = request.config.getoption("--sim")
    vivado_dir = request.config.getoption("--vivado-dir")
    netlist = request.config.getoption("--netlist")
    if netlist and simulator != "vivado":
        pytest.exit("--netlist needs --sim vivado", returncode=4)
    try:
        if simulator == "icarus":
            hwsim.icarus_tools()
        else:
            hwsim.vivado_bin(vivado_dir)
    except hwsim.SimulationError as exc:
        pytest.skip(str(exc))

    def run(tb, words, **kwargs):
        if netlist and tb == "tb_object_detector":
            kwargs["netlist"] = Path(netlist).resolve()
        return hwsim.simulate(tb, words, simulator=simulator, vivado_dir=vivado_dir, **kwargs)

    return run


# Photos in images/ and the number of objects a person counts in them
EXPECTED_COUNTS = {
    "banana_and_squares.png": 3,
    "circles.png": 3,
    "eggs.png": 3,
    "fifteen_circles.png": 15,
    "garlic_and_banana.png": 4,
    "lemons.png": 3,
    "mixed_shapes.png": 4,
    "toys.png": 3,
}


@pytest.fixture(scope="session")
def photos():
    import numpy as np
    from PIL import Image

    folder = Path(__file__).resolve().parents[1] / "images"
    return {name: np.asarray(Image.open(folder / name).convert("RGB"))
            for name in sorted(EXPECTED_COUNTS)}
