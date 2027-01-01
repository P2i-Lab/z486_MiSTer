# P2i Lab's two PC cores for MiSTer: z486dx2 and z586

This is P2i Lab's fork of [nand2mario's z486_MiSTer](https://github.com/nand2mario/z486_MiSTer), a 486 PC for the MiSTer. The branch `p2i` holds the sources of two cores:

- **z486dx2** behaves like a real 486DX2 at 66 MHz, slowness included. It is made for programs and games that are sensitive to the speed of the processor.
- **z586** goes as fast as it can, at 105 MHz. It is Pentium-compatible: a program that looks for a Pentium finds one, with the instructions that came with it. Inside, it is still an accelerated 486, and it has no MMX. Quake is perfectly playable on it.

**New since December 26, 2026:**

- z486fast becomes **z586**. Besides the Pentium's instructions, many common ones take fewer clocks: 3DBench 1.0c went from 103.9 to 148.2 frames per second;
- **it runs at 105 MHz, no longer at 110.** We chose reliability over megahertz: at 110 MHz, this processor makes mistakes within seconds on our MiSTer; at 105 MHz, it made none in half an hour;
- **a memory fault is gone. Please replace z486fast29:** now and then it writes a wrong word in memory, and that word can end up on a disk. In a test made to provoke it, 620 words out of 370 million were wrong. The z586 has checked more than two billion without one mistake;
- **no interrupt is lost any more.** When two signals from the hardware arrived at the same instant, both cores could lose one of them, and Windows 95 then lost its mouse and its keyboard;
- **the floppy drive works as it should.** Windows could take more than an hour to write a floppy, and leave the drive stuck;
- **the MiSTer's HDMI picture filters work again** in both cores, and the menu says which core is running;
- [our page](https://p2i-lab.com/486/) has a test floppy that says in 3 minutes whether the core works on your MiSTer, a guide in pictures with the drivers, and a BIOS in the style of the early 1990s.

Both cores have a network card, James Gill's NE2000, which makes the PC a machine of its own on your network, by cable and over Wi-Fi: Windows 95 opens web pages and plays radio stations through it. It is off until you turn it on in the menu. [Our guide in pictures](https://p2i-lab.com/486/lan.html) shows how to set it up, and how to play DOOM, Duke Nukem 3D or Quake with another machine.

Both cores are test versions, not official releases. They start from nand2mario's release `20261025`. Since then, nand2mario has rewritten the processor (releases `20261207`, `20261211`, `20261222` and `20261228`): the new processor is not in here, and none of our work is in there. That core is worth a try too. If you find a fault in our cores, please tell us (P2i Lab, on the MiSTer FPGA Discord), not nand2mario.

| | z486dx2 | z586 |
| --- | ---: | ---: |
| File | z486dx2_20270101.rbf | z586_20270102.rbf |
| Exact sources | [`z486dx2-20270101`](https://github.com/P2i-Lab/z486_MiSTer/tree/z486dx2-20270101) | [`z586-20270102`](https://github.com/P2i-Lab/z486_MiSTer/tree/z586-20270102) |
| Our test floppy | no mistake in 3 minutes | no mistake in half an hour |
| Quake 1.06, demo3, with sound | 7.0 fps (a real 486DX2-66: 7.8) | 24.6 fps (a Pentium 90: 24.3) |
| 3DBench 1.0c | not tried | 148.2 fps (a Pentium 133: 101, the middle of the list) |
| TOPBENCH 0.40b | 181 (a real 486DX2-66: 185) | 628 (a 486DX4-120: 332) |
| SpeedSys 4.78 | 24.64 | 69.30 |
| MP3s with WinPlay3 | mono | stereo, full quality |
| Network card (NE2000) | yes, by cable and over Wi-Fi | yes, by cable and over Wi-Fi |

The z586 was measured on our MiSTer on January 1, 2027, with the file named above; Quake ran with 128 MB of memory (24.4 fps with 64 MB). The figures of the z486dx2 come from its versions of December 25 and 26. The new version keeps their table of instruction times, and we have not measured it again. The MP3s were tried with versions of December 10 and 18. Every figure, with its source and its history, is in [RESULTS.md](RESULTS.md).

## What we changed

The complete lists, with each commit: [the PC](CHANGES.md) and [the processor](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md). In short:

| | Checked |
| --- | --- |
| A complete x87 with 64-bit significands, instead of a partial one with 53 bits | on a MiSTer, and against a real x86 in simulation |
| z486dx2: the instruction times of Intel's manual, the 486's cache and the memory and video of a 1993-94 motherboard | on a MiSTer: TOPBENCH gives 181 (Turbo on) and 130 (off), like real ones |
| z586: 16 KB + 16 KB of cache, branch targets kept decoded, jumps, additions in memory, multiplications, divisions, string copies and x87 calculations in fewer clocks, 105 MHz instead of 85 | on a MiSTer: Quake went from 7.4 to 24.6 fps since November 30 |
| z586: the Pentium's `CPUID`, `RDTSC`, `CMPXCHG8B`, `RDMSR` and `WRMSR` | on a MiSTer: SpeedSys finds an Intel Pentium at 105 MHz |
| COM1, from the ao486 core: Internet under Windows 3.11 and Windows 95 | on a MiSTer |
| A network card (NE2000), by James Gill, with an address of its own on each MiSTer: off until you turn it on in the menu | on a MiSTer, by cable and over Wi-Fi; games over Wi-Fi in simulation only |
| A new SDRAM controller, which leaves its rows open, and a better place for the module's clock | on a MiSTer |
| The interrupt controllers and the floppy controller corrected | on a MiSTer: no interrupt lost in 38 million; the startup floppy of Windows 98 |
| Faults corrected: page faults in x87 instructions, programs that rewrite themselves, segment limits, descriptor tables, `ARPL`, and since December 18 more than a hundred others, nearly all of them rare, some of them our own | in simulation, next to a real Intel processor |
| Corrections to the picture and the sound, by janisc, vanfanel and gtaylormb | in simulation |
| MiSTerFS, the folder shared with the MiSTer: long names, folders, copies from Windows | on a MiSTer |

The change to MiSTerFS is in the MiSTer's program, not in the cores. The MiSTer project accepted it on December 21, 2026: [short names for DOS](https://github.com/MiSTer-devel/Main_MiSTer/pull/1478), [long names](https://github.com/MiSTer-devel/Main_MiSTer/pull/1479), [hard disk writes gathered into larger ones](https://github.com/MiSTer-devel/Main_MiSTer/pull/1480), and [the Windows 95 driver](https://github.com/MiSTer-devel/ao486_MiSTer/pull/261). Until the next official version of the MiSTer's program, [p2i-lab.com/486](https://p2i-lab.com/486/#misterfs) gives our build and explains how to install it.

## Known faults

- We have tried the z586 on one MiSTer only, and no two chips are the same. Before you start your own disks with it, run our test floppy: it takes 3 minutes and never writes to a disk. If it says BAD, please tell us, and take the z486dx2, which asks much less of the chip and of the SDRAM module.
- If you used an older version of ours, choose these menu settings again once: 16/24bit mode, 16bit format, Border and FM mode under Audio & Video, CPU Speed (z586) and Turbo (z486dx2) under Hardware. They have moved, so that the settings file agrees with the official z486 and ao486 cores.
- Windows 98 says that it uses the floppy drives in MS-DOS compatibility mode. They work.
- A few faults remain in the processor. As far as we know, only programs in error or unusual systems meet them: [the list](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md#9-known-limits).
- To make room, both cores go without the sound of MidiLink's software synthesizers and the low-latency video mode.

## Download

The RBF files are not on GitHub. They are on our page: [p2i-lab.com/486](https://p2i-lab.com/486/), with the installation. Disk images and BIOS files go where nand2mario's core has them (see the README below). Our [boot0.rom](verilator/boot0.rom) has [one correction](CHANGES.md#bios-and-start). The BIOS with the start screens is on our page, with its sources.

## Build

```
git clone --recursive --branch z586-20270102 https://github.com/P2i-Lab/z486_MiSTer.git
cd z486_MiSTer
quartus_sh --flow compile z486_mister
```

With Quartus Prime Lite 17.0.2, as for every MiSTer core. `z486dx2-20270101` gives the z486dx2. The branch `p2i` itself is the z586: what we changed for it is not kept working for the 486.

## How it is made

P2i Lab is one retro fan working with Claude, an AI by Anthropic. Claude writes most of the code and of the analysis. No change goes in without a test: programs that run on the simulated processor, many of them also on a real Intel processor (every difference has to be explained), then a whole PC in simulation. The last test is a real MiSTer: our test floppy, then benchmarks, games and Windows.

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
