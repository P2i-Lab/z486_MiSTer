# P2i Lab's two 486 cores for MiSTer

This is P2i Lab's fork of [nand2mario's z486_MiSTer](https://github.com/nand2mario/z486_MiSTer), a 486 PC for the MiSTer. The branch `p2i` holds the sources of two cores:

- **the 486 core, z486dx2**, behaves like a real 486DX2 at 66 MHz, slowness included. It is made for programs and games that are sensitive to the speed of the processor.
- **the Fast core, z486fast**, goes as fast as it can, at 110 MHz. Quake is perfectly playable on it.

**New since December 18, 2026:**

- a network card in both cores: James Gill's NE2000, which makes the PC a machine of its own on your network. It works on a real MiSTer, by cable and over Wi-Fi: Windows 95 opens web pages and plays radio stations through it. It is off until you turn it on in the menu. [Our guide in pictures](https://p2i-lab.com/486/lan.html) shows how to set it up, and how to play DOOM, Duke Nukem 3D or Quake with another machine;
- since the versions of December 26, the network card takes an address of its own, different on each MiSTer;
- the Fast core at 110 MHz instead of 100: Quake at 24.7 frames per second instead of 21.2;
- more than a hundred faults corrected, nearly all of them rare.

Both cores are test versions, not official releases. They start from nand2mario's release `20261025`. Since then, nand2mario has rewritten the processor (releases `20261207`, `20261211` and `20261222`): the new processor is not in here, and none of our work is in there. That core is worth a try too. If you find a fault in our cores, please tell us (P2i Lab, on the MiSTer FPGA Discord), not nand2mario.

| | 486 core | Fast core |
| --- | ---: | ---: |
| Version | z486dx2q, December 26, 2026 | z486fast29, December 26, 2026 |
| Exact sources | [`z486dx2q-20261226`](https://github.com/P2i-Lab/z486_MiSTer/tree/z486dx2q-20261226) | [`z486fast29-20261226`](https://github.com/P2i-Lab/z486_MiSTer/tree/z486fast29-20261226) |
| Quake 1.06, demo3, with sound | 7.0 fps (a real 486DX2-66: 7.8) | 24.7 fps (a Pentium 90: 24.3) |
| 3DBench 1.0c | not tried | 103.9 fps (a Pentium 133: 101, the middle of the list) |
| TOPBENCH 0.40b | 181 (a real 486DX2-66: 185) | 600 (a 486DX4-120: 332) |
| SpeedSys 4.78 | 24.64 | 72.75 |
| MP3s with WinPlay3 | mono | stereo, full quality |
| Network card (NE2000) | yes, by cable and over Wi-Fi | yes, by cable and over Wi-Fi |

These figures were measured on our MiSTer on December 25, with z486dx2p and z486fast28. The versions of December 26 differ from them in the network card's address and in circuits made shorter, which change neither a result nor a duration. On December 27 they ran Quake again on our MiSTer: 44.2 seconds on the Fast core, as before, and 154.7 on the 486 core, which took 155.0 before. The MP3s were tried with earlier versions: z486dx2e, of December 10, and z486fast23, of December 18. Every figure, with its source and its history, is in [RESULTS.md](RESULTS.md).

## What we changed

The complete lists, with each commit: [the PC](CHANGES.md) and [the processor](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md). In short:

| | Checked |
| --- | --- |
| A complete x87 with 64-bit significands, instead of a partial one with 53 bits | on a MiSTer, and against a real x86 in simulation |
| 486 core: the instruction times of Intel's manual, the 486's cache and the memory and video of a 1993-94 motherboard | on a MiSTer: TOPBENCH gives 181 (Turbo on) and 130 (off), like real ones |
| Fast core: 16 KB + 16 KB of cache, branch targets kept decoded, multiplications, shifts, string copies and x87 calculations in fewer clocks, 110 MHz instead of 85 | on a MiSTer: Quake went from 7.4 to 24.7 fps since November 30 |
| COM1, from the ao486 core: Internet under Windows 3.11 and Windows 95 | on a MiSTer |
| A network card (NE2000), by James Gill, with an address of its own on each MiSTer: off until you turn it on in the menu | on a MiSTer, by cable and over Wi-Fi; games over Wi-Fi in simulation only |
| A new SDRAM controller, which leaves its rows open | on a MiSTer |
| Faults corrected: page faults in x87 instructions, programs that rewrite themselves, segment limits, descriptor tables, `ARPL`, and since December 18 more than a hundred others, nearly all of them rare, some of them our own | in simulation, next to a real Intel processor |
| Corrections to the picture and the sound, by janisc, vanfanel and gtaylormb | in simulation |
| MiSTerFS, the folder shared with the MiSTer: long names, folders, copies from Windows | on a MiSTer |

The change to MiSTerFS is in the MiSTer's program, not in the cores. The MiSTer project accepted it on December 21, 2026: [short names for DOS](https://github.com/MiSTer-devel/Main_MiSTer/pull/1478), [long names](https://github.com/MiSTer-devel/Main_MiSTer/pull/1479), [hard disk writes gathered into larger ones](https://github.com/MiSTer-devel/Main_MiSTer/pull/1480), and [the Windows 95 driver](https://github.com/MiSTer-devel/ao486_MiSTer/pull/261). Until the next official version of the MiSTer's program, [p2i-lab.com/486](https://p2i-lab.com/486/#misterfs) gives our build and explains how to install it.

## Known faults

- The Fast core runs the SDRAM module at 110 MHz, and we have tried it on one MiSTer only. If it freezes or shows faults on yours, the module may not follow. Copy your disk images before you start it for the first time. The 486 core asks less of the module: 85 MHz.
- If you used an older version of ours, choose these menu settings again once: 16/24bit mode, 16bit format, Border and FM mode under Audio & Video, CPU Speed (Fast core) and Turbo (486 core) under Hardware. They have moved, so that the settings file agrees with the official z486 and ao486 cores.
- A few faults remain in the processor. As far as we know, only programs in error or unusual systems meet them: [the list](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md#9-known-limits).
- To make room, both cores go without the HDMI picture filters, the sound of MidiLink's software synthesizers and the low-latency video mode.

## Download

The RBF files are not on GitHub. They are on our page: [p2i-lab.com/486](https://p2i-lab.com/486/), with the installation. Disk images and BIOS files go where nand2mario's core has them (see the README below). Our [boot0.rom](verilator/boot0.rom) has [one correction](CHANGES.md#bios-and-start).

## Build

```
git clone --recursive --branch z486fast29-20261226 https://github.com/P2i-Lab/z486_MiSTer.git
cd z486_MiSTer
quartus_sh --flow compile z486_mister
```

With Quartus Prime Lite 17.0.2, as for every MiSTer core. `z486dx2q-20261226` gives the 486 core. The branch `p2i` itself follows the Fast core.

## How it is made

P2i Lab is one retro fan working with Claude, an AI by Anthropic. Claude writes most of the code and of the analysis. No change goes in without a test: programs that run on the simulated processor, many of them also on a real Intel processor (every difference has to be explained), then a whole PC in simulation. The last test is a real MiSTer: both cores and the network card have passed it.

## Thanks

To nand2mario, whose z486 and z486_MiSTer are the base of everything here; to the MiSTer project; to the ao486 core, from which our serial port comes; to James Gill for [MiSTer NetBridge](https://github.com/jnngill/MiSTer_NetBridge) and its network card; to janisc, vanfanel and gtaylormb for their corrections to the picture and the sound; to the SingleStepTests project for its instruction tests.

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
