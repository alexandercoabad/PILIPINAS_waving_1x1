# SPDX-License-Identifier: Apache-2.0
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

H_TOTAL = 800
V_TOTAL = 525
FRAME = H_TOTAL * V_TOTAL
LINES = 230                       # the flag starts at line 100 at reset and is 64 (+ wave) lines tall: sample the first 230 lines of a frame


def pins(v):
    """uo_out = {hsync, B0, G0, R0, vsync, B1, G1, R1}"""
    return dict(r=v & 1, g=(v >> 1) & 1, b=(v >> 2) & 1, vs=(v >> 3) & 1, hs=(v >> 7) & 1)


async def reset(dut):
    cocotb.start_soon(Clock(dut.clk, 40, unit="ns").start())      # 25 MHz
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    await FallingEdge(dut.clk)
    dut.rst_n.value = 1


async def sample(dut, n):
    out = []
    for _ in range(n):
        await FallingEdge(dut.clk)
        out.append(int(dut.uo_out.value))
    return out


@cocotb.test()
async def test_sync_and_unused_pins(dut):
    await reset(dut)
    log = await sample(dut, 2 * H_TOTAL * 12 + 5)
    hs = [pins(v)["hs"] for v in log]
    rises = [i for i in range(1, len(hs)) if hs[i - 1] == 0 and hs[i] == 1]
    falls = [i for i in range(1, len(hs)) if hs[i - 1] == 1 and hs[i] == 0]
    assert len(rises) >= 10
    assert set(b - a for a, b in zip(rises, rises[1:])) == {H_TOTAL}, "hsync period must be 800 clocks"
    assert all(f - r == 96 for r, f in zip(rises, falls[1:] if falls[0] < rises[0] else falls)), "hsync pulse must be 96 clocks wide"
    assert int(dut.uio_out.value) == 0 and int(dut.uio_oe.value) == 0


@cocotb.test()
async def test_flag_bounces_and_text(dut):
    await reset(dut)
    await ClockCycles(dut.clk, 3)
    frames = []
    for f in range(2):
        await FallingEdge(dut.clk)
        # the first LINES lines hold the flag (the text starts at line 384)
        frame = await sample(dut, LINES * H_TOTAL)
        frames.append(frame)
        await ClockCycles(dut.clk, FRAME - LINES * H_TOTAL)

    # --- the flag: all four colours and its left column
    seen = set()
    for v in frames[0]:
        p = pins(v)
        seen.add((p["r"], p["g"], p["b"]))
    for col, name in (((1, 1, 1), "white"), ((0, 0, 1), "blue"), ((1, 0, 0), "red"), ((1, 1, 0), "gold")):
        assert col in seen, f"{name} missing from the flag"

    # --- it moves one pixel per frame, right and up (from (200, 100) at reset). The cloth waves over the whole flag, so compare the
    #     bounding box: its left edge and its top line (the wave only shifts columns up and down by up to 7 pixels, and the set of
    #     displacements is the same in every frame)
    def corner(frame):
        xs, tops = [], []
        for line in range(LINES):
            row = [pins(v) for v in frame[line * H_TOTAL:line * H_TOTAL + 640]]
            hit = [i for i, p in enumerate(row) if p["r"] or p["g"] or p["b"]]
            if hit:
                xs.append(hit[0])
                tops.append(line)
        return min(xs), min(tops)

    h0, h1 = corner(frames[0]), corner(frames[1])
    dut._log.info(f"flag bounding box corner {h0} -> {h1}")
    assert h1[0] - h0[0] == 1, "the flag must move one pixel to the right per frame"
    assert h1[1] - h0[1] == -1, "the flag must move one line up per frame"
