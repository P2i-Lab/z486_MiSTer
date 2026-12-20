# Results of the two cores

Every result we have for the 486 core and the Fast core, as of December 20, 2026. What was changed is in [CHANGES.md](CHANGES.md).

Contents: [On our MiSTer](#on-our-mister) · [Quake](#quake) · [3DBench](#3dbench-10c) · [TOPBENCH](#topbench-040b) · [SpeedSys](#speedsys-478) · [MP3s](#mp3s-with-winplay3) · [Windows and the Internet](#windows-and-the-internet) · [In simulation](#in-simulation) · [On the chip](#on-the-chip) · [What we do not know](#what-we-do-not-know)

## On our MiSTer

One MiSTer, with an SDRAM module. The programs were started by hand and their results read on the screen.

| | 486 core, Turbo on | Fast core |
| --- | ---: | ---: |
| Version measured | z486dx2e, December 10 | z486fast23, December 18 and 19 |
| Processor clock | 85 MHz, at the pace of a 486DX2-66 | 100 MHz |
| Quake 1.06, timedemo demo3, with sound | 7.0 fps | 21.2 fps |
| 3DBench 1.0c | not tried | 96.6 fps |
| TOPBENCH 0.40b, score | 181 (Turbo off: 130) | 546 |
| SpeedSys 4.78, processor | 24.65 (Turbo off: 12.32) | 65.78 |
| WinPlay3, 192 kbit/s MP3 | mono, lowest quality | stereo, full quality |
| Windows 3.11, Windows 95 | both start | both start |
| Internet (PPP on COM1) | 115,200 bit/s | 115,200 bit/s |

**The 486 core that we publish, z486dx2k, has not been measured on the MiSTer yet.** It was checked in simulation only. The figures of the 486 core are those of z486dx2e, an earlier version.

The figures of real PCs below were published by other people. We name them each time.

## Quake

Frames per second, timedemo demo3:

| | fps |
| --- | ---: |
| Our 486 core | 7.0 |
| 486DX2-66 | 7.8 |
| 486DX4-120 (AMD) | 12.4 |
| 5x86-133 (AMD) | 13.6 |
| Pentium 75 | 20.0 |
| **Our Fast core** | **21.2** |
| Pentium 100, PCI video card | 26 to 29 |

Our cores run Quake 1.06 with the sound on: 1,090 frames in 154.8 s (486 core) and 51.3 s (Fast core). After an hour and a half of Quake, the Fast core took 51.4 s: still 21.2. The real PCs come from [thandor.net](https://thandor.net/benchmark/33): Quake 1.08, without the sound, the same demo. Their 486s are on a later PCI board, which explains most of the gap between our 486 core and the real 486DX2-66.

How we got there, always demo3 on the same MiSTer:

| Measured | Version | Processor sources | Clock | fps |
| --- | --- | --- | ---: | ---: |
| November 30 | z486fpu5 | [`1820f70`](https://github.com/P2i-Lab/z486/commit/1820f70bfeef0f8a66b6c3e031554e1fe7c463a5) | 85 MHz | 7.4 |
| December 1 | z486fpu7 | [`6ebdb8b`](https://github.com/P2i-Lab/z486/commit/6ebdb8b690ddaabd13d25343dba6abef3380403d) | 85 MHz | 8.4 |
| December 1 | z486fpu8 | [`48c288a`](https://github.com/P2i-Lab/z486/commit/48c288a317cc9e5007fb311c7f49905c1b25dbfe) | 85 MHz | 9.0 |
| December 5 | z486fast7 | [`b14d2ba`](https://github.com/P2i-Lab/z486/commit/b14d2baab143941686d91b49bd9e98d63961dc71) | 85 MHz | 12.1 |
| December 9 | z486fast10 | [`902e5b4`](https://github.com/P2i-Lab/z486/commit/902e5b4cceb4a221077888021bc2ace603829851) | 85 MHz | 12.7 |
| December 10 | z486fast11 | [`19ea9dc`](https://github.com/P2i-Lab/z486/commit/19ea9dc1d016b36b5999c898b4d62d1abf9f20c9) | 85 MHz | 13.1 |
| December 14 | z486fast15 | [`eb5cd05`](https://github.com/P2i-Lab/z486/commit/eb5cd054ce65ad5e9131e2078500519c0d3b5776) | 85 MHz | 13.2 |
| December 15 | z486fast16 | [`93f7d29`](https://github.com/P2i-Lab/z486/commit/93f7d29adc77a6b1279688929ccce2bd4911593f) | 85 MHz | 13.4 |
| December 18 | z486fast23 | [`c44f8e8`](https://github.com/P2i-Lab/z486/commit/c44f8e87706646a8f91529d0b3d557c7a57a507e) | 100 MHz | 21.2 |

At the pace of a 486DX2-66, the same versions gave 6.3 (z486fpu5), 6.6 (z486fpu7 and z486fpu8) and 7.0 (z486dx2e, [`902e5b4`](https://github.com/P2i-Lab/z486/commit/902e5b4cceb4a221077888021bc2ace603829851)).

## 3DBench 1.0c

| | Middle of the list | Best |
| --- | ---: | ---: |
| 486DX2-66 (28 PCs) | 43 | 52 |
| AMD 5x86-133 (36 PCs) | 77 | 85 |
| Pentium 100 (31 PCs) | 91 | 110 |
| **Our Fast core** | **96.6** | |
| Pentium 133 (37 PCs) | 101 | 124 |

The real PCs come from [Phil's Ultimate VGA Benchmark Database](https://docs.google.com/spreadsheets/d/1PPPODxY7rdg0omIeEWgJKD_Y4pKcvKiMsTjXgDB343A/htmlview), read on December 19, 2026, with processors at their normal speed. 17 of the 31 Pentium 100s are slower than our Fast core.

## TOPBENCH 0.40b

Millionths of a second: less is better, except for the score.

| Test | Our 486 core | A real 486DX2-66 | Our Fast core | A real 486DX4-120 | A real Pentium 133 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Memory: fill, copy, search | 86 | 82 | 43 | 55 | 32 |
| Reads and writes at many addresses | 45 | 53 | 16 | 31 | 4 |
| Instructions of all kinds | 37 | 45 | 15 | 25 | 11 |
| Text on the screen | 141 | 139 | 17 | 61 | 77 |
| Code like that of a 3D game | 31 | 33 | 10 | 20 | 6 |
| Total | 340 | 352 | 101 | 192 | 130 |
| **Score** | **181** | 185 | **546** | 332 | 357 |

The real PCs come from the list that is part of [TOPBENCH](https://github.com/MobyGamer/TOPBENCH). Nine of its eleven 486DX2-66s score between 170 and 218. With Turbo off, our 486 core scores 130, like a real 486DX-33. The score of the Fast core is above the Pentium 133's only because that PC is slow at writing to its screen: in the four other tests, the Pentium wins.

## SpeedSys 4.78

Processor: 65.78 for the Fast core, 24.65 for the 486 core (12.32 with Turbo off). On the scale that SpeedSys draws, a 486DX2-50 stands at about 20, a 5x86-133 at about 44 and a Pentium 133 at about 102. Writes to the VESA video memory on the Fast core: 66,723 KB/s.

## MP3s with WinPlay3

Under Windows 3.11, the Fast core plays a 192 kbit/s MP3 in stereo at full quality, with WinPlay3 as it was released. The 486 core plays it in mono at the lowest quality, and stutters with Turbo off. Fraunhofer's own table, which comes with WinPlay3, says the same of real processors: stereo is for the Pentium, a 486DX2-66 plays in mono only.

## Windows and the Internet

- Windows 3.11 and Windows 95 start and work on both cores. We have timed nothing there.
- The Internet through COM1 at 115,200 bit/s, with the MiSTer's PPP mode: Trumpet Winsock and Netscape under Windows 3.11, and Windows 95.
- The shared folder (MiSTerFS) shows files and folders, and copies work in Windows 3.11 and Windows 95, with [our changes to the MiSTer's program](CHANGES.md#misterfs-the-shared-folder).

## In simulation

For the two versions that we publish:

| Check | Fast core | 486 core |
| --- | --- | --- |
| Test programs (z486's and ours) | 274: 273 give the same results and clocks as the version before, the last one times itself and passes | 260: 259 the same, the last one passes |
| Pairs of 212 instruction forms | 53 programs with two slow memories, no failure | not run |
| Random x87 programs against a real x86 processor | 600, the same answers | not run for this version |
| Boot of MS-DOS, then Windows 3.11, whole PC | to the desktop, at 100 MHz | to the desktop |
| Other random programs: loops, jumps, calculations, faults, interrupts | 45, the same results with every speedup turned off | not run for this version |
| Instruction times against Intel's manual, at the 486DX2-66 setting | not its purpose | 175 forms measured, none faster than on a real 486 |

Windows 95 was not run in the simulator for these two versions.

## On the chip

Quartus Prime Lite 17.0.2, for the MiSTer's Cyclone V:

| | z486dx2k | z486fast23 |
| --- | ---: | ---: |
| Clock | 85 MHz | 100 MHz |
| Logic used | 94 % | 97 % |
| Worst setup slack, processor's clock | -4.889 ns | -5.234 ns |
| Worst setup slack, HDMI clock | +0.695 ns | +0.425 ns |
| Worst hold slack | +0.191 ns | +0.242 ns |

**The processor's clock is above what Quartus guarantees** in its worst case: the slowest chip, at 100 °C. The official ao486 core is in the same case: compiled by us at its own 90 MHz, its worst slack is -5.850 ns. We keep our cores within the same proportion (-5.27 ns at 100 MHz), we choose among several compiles, and z486fast23 ran Quake for an hour and a half on our MiSTer. But we have tried it on one board only.

At 100 MHz, the SDRAM pins keep a computed margin of 1.064 ns on reads and 1.510 ns on commands, with chips of speed grade 6. With grade 7 chips, two delays of the module would be slightly too short.

**These sources give these files.** We compiled the published sources of z486fast23 again: with the date of the file set to the same day, Quartus gives the same RBF, byte for byte. The same holds for z486dx2k.

## What we do not know

- How z486dx2k runs on a real MiSTer.
- How z486fast23 runs on other boards and with other SDRAM modules.
- How much power is left for other programs while an MP3 plays.
- How fast Windows itself is: nothing was timed there.
- The known faults and limits are at the end of the [processor's list of changes](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md#9-known-limits).
