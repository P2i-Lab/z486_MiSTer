# P2i Lab's two 486 cores for MiSTer

This is P2i Lab's fork of [nand2mario's z486_MiSTer](https://github.com/nand2mario/z486_MiSTer), a 486 PC for the MiSTer. The branch `p2i` holds the sources of two cores:

- **the 486 core, z486dx2**, behaves like a real 486DX2 at 66 MHz, slowness included. It is made for programs and games that are sensitive to the speed of the processor.
- **the Fast core, z486fast**, goes as fast as it can, at 100 MHz. Quake is perfectly playable on it.

They are test versions, not official releases. They start from nand2mario's release `20261025`. Since then, nand2mario has rewritten the processor (releases `20261207` and `20261211`): none of that is in here, and none of our work is in there. If you find a fault in our cores, please tell us (P2i Lab, on the MiSTer FPGA Discord), not nand2mario.

| | 486 core | Fast core |
| --- | ---: | ---: |
| Version | z486dx2k, December 18, 2026 | z486fast23, December 18, 2026 |
| Exact sources | [`z486dx2k-20261218`](https://github.com/P2i-Lab/z486_MiSTer/tree/z486dx2k-20261218) | [`z486fast23-20261218`](https://github.com/P2i-Lab/z486_MiSTer/tree/z486fast23-20261218) |
| Quake 1.06, demo3, with sound | 7.0 fps (a real 486DX2-66: 7.8) | 21.2 fps (a Pentium 75: 20.0) |
| 3DBench 1.0c | not tried | 96.6 fps (a Pentium 100: 91, the middle of the list) |
| TOPBENCH 0.40b | 181 (a real 486DX2-66: 185) | 546 (a 486DX4-120: 332) |
| SpeedSys 4.78 | 24.65 | 65.78 |
| MP3s with WinPlay3 | mono | stereo, full quality |

The Fast core was measured on our MiSTer. So was the 486 core, but in an earlier version (z486dx2e, December 10): z486dx2k has only run in simulation so far. Every figure, with its source and its history, is in [RESULTS.md](RESULTS.md).

## What we changed

The complete lists, with each commit: [the PC](CHANGES.md) and [the processor](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md). In short:

| | Checked |
| --- | --- |
| A complete x87 with 64-bit significands, instead of a partial one with 53 bits | on a MiSTer, and against a real x86 in simulation |
| 486 core: the instruction times of Intel's manual, the 486's cache and the memory and video of a 1993-94 motherboard | on a MiSTer: TOPBENCH gives 181 (Turbo on) and 130 (off), like real ones |
| Fast core: 16 KB + 16 KB of cache, branch targets kept decoded, multiplications, shifts, string copies and x87 calculations in fewer clocks, 100 MHz instead of 85 | on a MiSTer: Quake went from 7.4 to 21.2 fps since November 30 |
| COM1, from the ao486 core: Internet under Windows 3.11 and Windows 95 | on a MiSTer |
| A new SDRAM controller, which leaves its rows open | on a MiSTer |
| Faults corrected: page faults in x87 instructions, programs that rewrite themselves, segment limits, descriptor tables, `ARPL` and others | in simulation |
| MiSTerFS, the folder shared with the MiSTer: long names, folders, copies from Windows | on a MiSTer |

The change to MiSTerFS is in the MiSTer's program, not in the cores. The MiSTer project accepted it on December 21, 2026: [short names for DOS](https://github.com/MiSTer-devel/Main_MiSTer/pull/1478), [long names](https://github.com/MiSTer-devel/Main_MiSTer/pull/1479), [hard disk writes gathered into larger ones](https://github.com/MiSTer-devel/Main_MiSTer/pull/1480), and [the Windows 95 driver](https://github.com/MiSTer-devel/ao486_MiSTer/pull/261). Until the next official version of the MiSTer's program, [p2i-lab.com/486](https://p2i-lab.com/486/#misterfs) gives our build and explains how to install it.

## Known faults

- In both versions, a value read from memory can be lost when the very next instruction breaks one of its segment's limits. We have only seen it in our own test programs. The next version of the Fast core corrects it.
- The Fast core runs the SDRAM module at 100 MHz, and we have tried it on one MiSTer only. If it freezes or shows faults on yours, the module may not follow.
- To make room, both cores go without the HDMI picture filters, the sound of MidiLink's software synthesizers and the low-latency video mode.

## Download

The RBF files are not on GitHub. They are on our page: [p2i-lab.com/486](https://p2i-lab.com/486/), with the installation. Disk images and BIOS files go where nand2mario's core has them (see the README below).

## Build

```
git clone --recursive --branch z486fast23-20261218 https://github.com/P2i-Lab/z486_MiSTer.git
cd z486_MiSTer
quartus_sh --flow compile z486_mister
```

With Quartus Prime Lite 17.0.2, as for every MiSTer core. `z486dx2k-20261218` gives the 486 core. The branch `p2i` itself follows the Fast core.

## How it is made

P2i Lab is one retro fan working with Claude, an AI by Anthropic. Claude writes most of the code and of the analysis. No change goes in without a test: programs that run on the simulated processor, then the whole PC in simulation (DOS, Windows 3.11), then a real MiSTer.

## Thanks

To nand2mario, whose z486 and z486_MiSTer are the base of everything here; to the MiSTer project; to the ao486 core, from which our serial port comes; to the SingleStepTests project for its instruction tests.

---

*What follows is nand2mario's own README, as it was in release `20261025`. Its figures are those of that core.*

# z486 MiSTer core

z486_MiSTer is an experimental PC core for MiSTer built around the
[z486 CPU](https://github.com/nand2mario/z486), an 80486-class pipelined FPGA
CPU written in SystemVerilog. The processor combines a fast frontend and
hardwired implementations of common instructions with microcoded control for
complex x86 operations. It also includes experimental, incomplete x87 support
sufficient to run TurboQuake.

The core delivers roughly 486DX2-66-class performance. It runs the Doom
timedemo at 29.1 FPS at maximum detail, compared with 21.0 FPS on ao486 using
the same MiSTer setup.

The core uses MiSTer SDRAM for system memory and supports 16, 32, 64, or 128 MB
configurations. Video hardware provides VGA and ET4000-compatible SVGA modes.

## Trying It

z486_MiSTer requires an SDRAM module. The SDRAM XS-D v2.5 module has been
verified to work. It also requires MiSTer main `MiSTer_20260823` or newer;
run `Scripts` → `update` before installing the core.

Download the latest build from the
[releases page](https://github.com/nand2mario/z486_MiSTer/releases), then place
the files as follows:

- `z486_*.rbf` in `/media/fat/_Computer`
- [boot0.rom](verilator/boot0.rom), [boot1.rom](verilator/boot1.rom), and disk
  images (`.vhd`) in `/media/fat/games/Z486`

Development and compatibility discussion is available in the
[MiSTer FPGA forum thread](https://misterfpga.org/viewtopic.php?t=10667).

## Shared folders and CPU speed

[MISTERFS](doc/misterfs.md) shares `/media/fat/games/Z486/shared` with DOS using the current ao486 driver. If using EMM386, reserve `CE00-CFFF` before loading the driver.

The OSD offers Full, 56, 30, 15, 6, 5, 4 and 3 MHz-equivalent execution rates. Existing four-speed SYSCTL commands remain compatible; use the OSD for the four new rates. The [SYSCTL interface](doc/sysctl.md) documents core/version detection for future utility updates.
