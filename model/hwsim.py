"""Run the Verilog testbenches with Icarus Verilog (default) or Vivado xsim.

Each testbench reads its input stream from a text file ("<hex> <tlast>" per
line) and writes the output stream in the same format; see tb/axis_source.v
and tb/axis_sink.v.

Simulator location
    Icarus: ``iverilog``/``vvp`` on PATH, or the folder in $ICARUS_BIN.
    Vivado: the folder in $XILINX_VIVADO (set by Vivado's settings64 script)
            or $VIVADO_DIR, or the ``vivado_dir`` argument.
"""

from __future__ import annotations

import os
import re
import shutil
import subprocess
import tempfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterable, Sequence

REPO = Path(__file__).resolve().parents[1]
RTL = REPO / "rtl"
TB = REPO / "tb"

RTL_FILES = ["rgb_to_gray.v", "box_downscale.v", "threshold.v", "majority3x3.v",
             "ccl_bbox.v", "object_detector.v", "object_detector_axi.v"]
TB_COMMON = ["axis_source.v", "axis_sink.v"]

# testbench top -> RTL files it needs
TESTBENCHES = {
    "tb_rgb_to_gray": ["rgb_to_gray.v"],
    "tb_box_downscale": ["box_downscale.v"],
    "tb_threshold": ["threshold.v"],
    "tb_majority3x3": ["majority3x3.v"],
    "tb_ccl_bbox": ["ccl_bbox.v"],
    "tb_object_detector": RTL_FILES,
}


class SimulationError(RuntimeError):
    pass


@dataclass
class SimResult:
    words: list[tuple[int, int]]          # (data, tlast) in arrival order
    stdout: str
    frame_end_cycles: list[int] = field(default_factory=list)
    regs: list[dict[str, int]] = field(default_factory=list)
    status_after_clear: int | None = None


# ---------------------------------------------------------------------------
# Tool discovery
# ---------------------------------------------------------------------------

def _which(name: str, folder: str | None) -> str | None:
    if folder:
        for candidate in (Path(folder) / name, Path(folder) / f"{name}.exe",
                          Path(folder) / f"{name}.bat"):
            if candidate.exists():
                return str(candidate)
    return shutil.which(name)


def icarus_tools() -> tuple[str, str]:
    folder = os.environ.get("ICARUS_BIN")
    iverilog, vvp = _which("iverilog", folder), _which("vvp", folder)
    if not iverilog or not vvp:
        raise SimulationError("Icarus Verilog not found: put iverilog/vvp on PATH "
                              "or set ICARUS_BIN to their folder")
    return iverilog, vvp


def icarus_available() -> bool:
    try:
        icarus_tools()
        return True
    except SimulationError:
        return False


def vivado_bin(vivado_dir: str | None = None) -> Path:
    root = vivado_dir or os.environ.get("XILINX_VIVADO") or os.environ.get("VIVADO_DIR")
    if not root:
        raise SimulationError("Vivado not found: set XILINX_VIVADO (or VIVADO_DIR) "
                              "to the Vivado install folder, e.g. C:/Xilinx/Vivado/2024.1")
    path = Path(root)
    if path.name.lower() != "bin":
        path = path / "bin"
    if not (path / "xvlog.bat").exists() and not (path / "xvlog").exists():
        raise SimulationError(f"xvlog not found in {path}")
    return path


# ---------------------------------------------------------------------------
# File formats
# ---------------------------------------------------------------------------

def write_stream(path: Path, words: Iterable[int], frame_len: int | None = None,
                 tlast: Sequence[int] | None = None) -> int:
    """Write words as "<hex> <tlast>" lines and return how many. tlast comes
    from ``tlast`` if given, else it is set on every ``frame_len``-th word."""
    lines = []
    for i, w in enumerate(words):
        if tlast is not None:
            last = tlast[i]
        else:
            last = 1 if frame_len and (i + 1) % frame_len == 0 else 0
        lines.append(f"{int(w):x} {int(last)}")
    path.write_text("\n".join(lines) + "\n", encoding="ascii")
    return len(lines)


def read_stream(path: Path) -> list[tuple[int, int]]:
    out = []
    for line in path.read_text(encoding="ascii").split("\n"):
        line = line.strip()
        if not line:
            continue
        data, last = line.split()
        if any(c in data.lower() for c in "xz"):
            raise SimulationError(f"undefined value in output stream: {line}")
        out.append((int(data, 16), int(last)))
    return out


_REGS = re.compile(r"REGS frame=(\d+) status=([0-9a-fA-F]+) frames=(\d+) "
                   r"cycles=(\d+) labels=(\d+)")


def _parse_stdout(text: str) -> tuple[list[int], list[dict[str, int]], int | None]:
    cycles = [int(m.group(2)) for m in re.finditer(r"FRAME_END (\d+) (\d+)", text)]
    regs = [dict(frame=int(m.group(1)), status=int(m.group(2), 16),
                 frames=int(m.group(3)), cycles=int(m.group(4)),
                 labels=int(m.group(5))) for m in _REGS.finditer(text)]
    m = re.search(r"STATUS_AFTER_CLEAR ([0-9a-fA-F]+)", text)
    return cycles, regs, (int(m.group(1), 16) if m else None)


# ---------------------------------------------------------------------------
# Simulation
# ---------------------------------------------------------------------------

def _sources(tb: str, netlist: Path | None = None) -> list[Path]:
    design = [Path(netlist).resolve()] if netlist else [RTL / f for f in TESTBENCHES[tb]]
    return [TB / f"{tb}.v"] + [TB / f for f in TB_COMMON] + design


def _run(cmd: list[str], cwd: Path, timeout: float) -> str:
    run_cmd: list[str] | str = cmd
    if os.name == "nt" and cmd[0].lower().endswith(".bat"):
        # Batch files split arguments at '=', ',' and ';' unless quoted
        run_cmd = " ".join(f'"{a}"' if any(c in a for c in " =,;") else a for a in cmd)
    proc = subprocess.run(run_cmd, cwd=cwd, capture_output=True, text=True,
                          timeout=timeout, shell=False)
    output = proc.stdout + proc.stderr
    if proc.returncode != 0:
        raise SimulationError(f"command failed ({proc.returncode}): {' '.join(cmd)}\n{output}")
    return output


def _compile_icarus(tb: str, build: Path) -> Path:
    iverilog, _ = icarus_tools()
    out = build / f"{tb}.vvp"
    srcs = _sources(tb)
    if not out.exists() or out.stat().st_mtime < max(s.stat().st_mtime for s in srcs):
        _run([iverilog, "-g2005", "-Wall", "-o", str(out), "-s", tb]
             + [str(s) for s in srcs], build, 300)
    return out


def _compile_xsim(tb: str, build: Path, vivado_dir: str | None,
                  netlist: Path | None = None) -> str:
    """Compile for xsim. With ``netlist`` (a ``write_verilog -mode funcsim``
    file) the design under test is the implemented netlist instead of the RTL."""
    bin_dir = vivado_bin(vivado_dir)
    ext = ".bat" if os.name == "nt" else ""
    snapshot = f"{tb}_{'netlist' if netlist else 'rtl'}"
    stamp = build / f"{snapshot}.stamp"
    srcs = _sources(tb, netlist)
    tops = [tb]
    libs: list[str] = []
    if netlist:
        srcs.append(bin_dir.parent / "data" / "verilog" / "src" / "glbl.v")
        tops.append("glbl")
        libs = ["-L", "unisims_ver", "-L", "secureip"]
    if not stamp.exists() or stamp.stat().st_mtime < max(s.stat().st_mtime for s in srcs):
        _run([str(bin_dir / f"xvlog{ext}"), "--nolog"] + [s.as_posix() for s in srcs],
             build, 900)
        _run([str(bin_dir / f"xelab{ext}"), "--nolog", "-debug", "off", *libs,
              "-s", snapshot, *tops], build, 1800)
        stamp.write_text("ok")
    return snapshot


def simulate(tb: str, words: Iterable[int], *, frame_len: int | None = None,
             tlast: Sequence[int] | None = None, frames: int = 1,
             plusargs: dict[str, object] | None = None,
             cfg_lines: Sequence[str] | None = None,
             simulator: str = "icarus", vivado_dir: str | None = None,
             netlist: Path | None = None,
             build_dir: Path | None = None, timeout: float = 3600) -> SimResult:
    """Run testbench ``tb`` on the input stream and return its output.

    ``netlist`` (Vivado only): simulate this post-implementation netlist of
    object_detector_axi instead of the RTL."""
    if tb not in TESTBENCHES:
        raise ValueError(f"unknown testbench {tb}")
    if netlist and simulator != "vivado":
        raise ValueError("netlist simulation needs simulator='vivado'")
    # The netlist redefines object_detector_axi: keep it in its own xsim library
    build = Path(build_dir) if build_dir else \
        REPO / "build" / (simulator + ("_netlist" if netlist else ""))
    build.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(dir=build) as tmp:
        work = Path(tmp)
        in_file, out_file = work / "in.txt", work / "out.txt"
        n_words = write_stream(in_file, words, frame_len, tlast)
        args = {"in": in_file.as_posix(), "out": out_file.as_posix(), "frames": frames,
                # generous, but a hang is reported in seconds rather than hours
                "timeout": 10 * n_words + 200_000 * frames}
        if cfg_lines is not None:
            cfg_file = work / "cfg.txt"
            cfg_file.write_text("\n".join(cfg_lines) + "\n", encoding="ascii")
            args["cfg"] = cfg_file.as_posix()
        args.update(plusargs or {})

        if simulator == "icarus":
            vvp_file = _compile_icarus(tb, build)
            _, vvp = icarus_tools()
            cmd = [vvp, "-n", str(vvp_file)] + [f"+{k}={v}" for k, v in args.items()]
            stdout = _run(cmd, work, timeout)
        elif simulator == "vivado":
            snapshot = _compile_xsim(tb, build, vivado_dir, netlist)
            ext = ".bat" if os.name == "nt" else ""
            cmd = [str(vivado_bin(vivado_dir) / f"xsim{ext}"), snapshot, "-R", "--nolog"]
            for k, v in args.items():
                cmd += ["-testplusarg", f"{k}={v}"]
            stdout = _run(cmd, build, timeout)
        else:
            raise ValueError(f"unknown simulator {simulator}")

        if "TIMEOUT" in stdout or "SIM_DONE" not in stdout:
            raise SimulationError(f"simulation did not finish:\n{stdout[-3000:]}")
        if "ERROR" in stdout:
            raise SimulationError(f"testbench reported an error:\n{stdout[-3000:]}")
        words_out = read_stream(out_file)

    cycles, regs, after_clear = _parse_stdout(stdout)
    return SimResult(words_out, stdout, cycles, regs, after_clear)
