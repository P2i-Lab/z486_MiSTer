# Results of the two cores

Every result we have for the 486 core and the Fast core, as of December 27, 2026. What was changed is in [CHANGES.md](CHANGES.md).

Contents: [On our MiSTer](#on-our-mister) · [Quake](#quake) · [3DBench](#3dbench-10c) · [TOPBENCH](#topbench-040b) · [SpeedSys](#speedsys-478) · [MP3s](#mp3s-with-winplay3) · [Windows and the Internet](#windows-and-the-internet) · [In simulation](#in-simulation) · [On the chip](#on-the-chip) · [What we do not know](#what-we-do-not-know)

## On our MiSTer

One MiSTer, with an SDRAM module. The programs were started by hand and their results read on the screen.

| | 486 core, Turbo on | Fast core |
| --- | ---: | ---: |
| Version measured | z486dx2p, December 25 | z486fast28, December 25 |
| Processor clock | 85 MHz, at the pace of a 486DX2-66 | 110 MHz |
| Quake 1.06, timedemo demo3, with sound | 7.0 fps | 24.7 fps |
| 3DBench 1.0c | not tried | 103.9 fps |
| TOPBENCH 0.40b, score | 181 (Turbo off: 130) | 600 |
| SpeedSys 4.78, processor | 24.64 (Turbo off: 12.32 \*) | 72.75 |
| WinPlay3, 192 kbit/s MP3 | mono, lowest quality \* | stereo, full quality \* |
| Windows 3.11, Windows 95 | both start \* | both start |
| Internet (PPP on COM1) | 115,200 bit/s \* | 115,200 bit/s \* |

\* With earlier versions: z486dx2e, of December 10, for the 486 core; z486fast23, of December 18, at 100 MHz, for the Fast core.

We now publish z486dx2q and z486fast29, of December 26. They differ from the versions measured here in the network card's address and in circuits made shorter, which change neither a result nor a duration ([In simulation](#in-simulation)). On December 27 we ran Quake on them again, on the same MiSTer: 44.2 s on the Fast core, as with z486fast28, and 154.7 s on the 486 core, 155.0 s with z486dx2p.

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
| Pentium 90 | 24.3 |
| **Our Fast core** | **24.7** |
| Pentium 100, good PCI video card | 26 to 29 |

Our cores run Quake 1.06 with the sound on: 1,090 frames in 155.0 s (486 core) and 44.2 s (Fast core). The version before, z486fast23, took 51.3 s, and 51.4 s after an hour and a half of Quake; we have not tried so long a run with z486fast28. The real PCs come from [thandor.net](https://thandor.net/benchmark/33): Quake 1.08, without the sound, the same demo. Their 486s are on a later PCI board, which explains most of the gap between our 486 core and the real 486DX2-66.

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
| December 25 | z486fast28 | [`42217a1`](https://github.com/P2i-Lab/z486/commit/42217a1ecc2c830ac6ce9a270943195f349558b0) | 110 MHz | 24.7 |
| December 27 | z486fast29 | [`4b6c843`](https://github.com/P2i-Lab/z486/commit/4b6c843230c4fcaca848fbed0dec7ab283f26833) | 110 MHz | 24.6 |

The last two took the same 44.2 s: they are less than a tenth of a second apart.

At the pace of a 486DX2-66, the same versions gave 6.3 (z486fpu5), 6.6 (z486fpu7 and z486fpu8) and 7.0 (z486dx2e, [`902e5b4`](https://github.com/P2i-Lab/z486/commit/902e5b4cceb4a221077888021bc2ace603829851)).

## 3DBench 1.0c

| | Middle of the list | Best |
| --- | ---: | ---: |
| 486DX2-66 (28 PCs) | 43 | 52 |
| AMD 5x86-133 (36 PCs) | 77 | 85 |
| Pentium 100 (31 PCs) | 91 | 110 |
| Pentium 133 (37 PCs) | 101 | 124 |
| **Our Fast core** | **103.9** | |
| Pentium 166 (10 PCs) | 114 | 137 |

The real PCs come from [Phil's Ultimate VGA Benchmark Database](https://docs.google.com/spreadsheets/d/1PPPODxY7rdg0omIeEWgJKD_Y4pKcvKiMsTjXgDB343A/htmlview), read on December 25, 2026, with processors at their normal speed. 22 of the 37 Pentium 133s are slower than our Fast core, and so are 2 of the 10 Pentium 166s.

## TOPBENCH 0.40b

Millionths of a second: less is better, except for the score.

| Test | Our 486 core | A real 486DX2-66 | Our Fast core | A real 486DX4-120 | A real Pentium 133 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Memory: fill, copy, search | 87 | 82 | 40 | 55 | 32 |
| Reads and writes at many addresses | 46 | 53 | 15 | 31 | 4 |
| Instructions of all kinds | 37 | 45 | 13 | 25 | 11 |
| Text on the screen | 140 | 139 | 15 | 61 | 77 |
| Code like that of a 3D game | 31 | 33 | 10 | 20 | 6 |
| Total | 341 | 352 | 93 | 192 | 130 |
| **Score** | **181** | 185 | **600** | 332 | 357 |

The real PCs come from the list that is part of [TOPBENCH](https://github.com/MobyGamer/TOPBENCH). Nine of its eleven 486DX2-66s score between 170 and 218. With Turbo off, our 486 core scores 130, like a real 486DX-33. The score of the Fast core is above the Pentium 133's only because that PC is slow at writing to its screen: in the four other tests, the Pentium wins.

## SpeedSys 4.78

Processor: 72.75 for the Fast core, 24.64 for the 486 core (12.32 with Turbo off, in z486dx2e). On the scale that SpeedSys draws, a 486DX2-50 stands at about 20, a 5x86-133 at about 44 and a Pentium 133 at about 102. Writes to the VESA video memory on the Fast core: 73,406 KB/s.

## MP3s with WinPlay3

Under Windows 3.11, the Fast core (tried with z486fast23) plays a 192 kbit/s MP3 in stereo at full quality, with WinPlay3 as it was released. The 486 core plays it in mono at the lowest quality, and stutters with Turbo off. Fraunhofer's own table, which comes with WinPlay3, says the same of real processors: stereo is for the Pentium, a 486DX2-66 plays in mono only.

## Windows and the Internet

- Windows 3.11 and Windows 95 start and work on both cores. We have timed nothing there.
- The Internet through COM1 at 115,200 bit/s, with the MiSTer's PPP mode: Trumpet Winsock and Netscape under Windows 3.11, and Windows 95.
- The network card (NE2000) over Wi-Fi, with our version of NetBridge: Windows 95 opens web pages in Internet Explorer 3, on both cores, and plays radio stations in Winamp. On December 27, with z486fast29 and then with z486dx2q, our test program had an address from the router in 10 to 14 ms; its 80 messages to the router all came back, in 1 to 38 ms, and 19 of the 20 to the Internet.
- The network card by cable, with James Gill's NetBridge: a member of the MiSTer FPGA Discord has played DOOM against a real Pentium 166 with z486dx2p, and listened to web radio in Windows.
- The shared folder (MiSTerFS) shows files and folders, and copies work in Windows 3.11 and Windows 95, with [our changes to the MiSTer's program](CHANGES.md#misterfs-the-shared-folder).

## In simulation

The two versions that we publish are made from the same sources of the processor, [`4b6c843`](https://github.com/P2i-Lab/z486/commit/4b6c843230c4fcaca848fbed0dec7ab283f26833): those of December 25, [`42217a1`](https://github.com/P2i-Lab/z486/commit/42217a1ecc2c830ac6ce9a270943195f349558b0), with twelve circuits made shorter. On the new sources, 691 programs give the same results in the same number of clocks as on the old ones, on each core. The hard conditions that we ran again (six on the Fast core, four on the 486 core) showed no defect, and the whole PC starts to the MS-DOS prompt. The full list was run on `42217a1`:

| Check | Fast core | 486 core |
| --- | --- | --- |
| Test programs (z486's and ours) | 830: 825 end with success | 830: 823 end with success |
| — of these, programs that must give back the results of a real Intel processor (or, where it differs from a 486, those that Intel's manuals ask for) | 233: they do | 232: they do |
| The same programs under hard conditions: slow memories, caches turned off and on again, another device on the memory, interrupts at every turn, other speeds | 13 conditions, 691 programs in each: no defect | 6 of these conditions, 691 programs in each: no defect |
| Pairs of 212 instruction forms | 53 programs, no failure, also with two slow memories | 53 programs, no failure |
| Random x87 programs against a real x86 processor | 600, the same answers | 600, the same answers |
| Other random programs against a real Intel processor: calculations, segments, faults, pages that vanish | more than 500, with our sources of the day before, December 24: every difference explained | more than 500, the same |
| Start of a whole PC | to the MS-DOS prompt; to the desktop of Windows 3.11 with our sources of the day before | to the MS-DOS prompt; to the desktop of Windows 3.11 with our sources of the day before |
| Instruction times against Intel's manual, at the 486DX2-66 setting | not its purpose | 175 forms measured with z486dx2k, our version of December 18: none faster than on a real 486 |

The few programs that do not end with success are the same on every version of ours. Four watch what the processor does in an unusual case, and never come to their end. One expects, bit for bit, the sines and tangents of z486's own calculation, not those of a 486. On the 486 core, two more expect the durations of the Fast core.

The network card was checked in the simulated PC with our sources of December 22: it sent and received packets of 60 to 1,514 bytes without an error, on both cores. Since then, two simulated PCs have played DOOM, Duke Nukem 3D and Quake with each other through our version of NetBridge, with the rules of a Wi-Fi network, and one of them has played DOOM with a real DOSBox. Windows 95 was not run in the simulator for these two versions.

## On the chip

Quartus Prime Lite 17.0.2, for the MiSTer's Cyclone V:

| | z486dx2q | z486fast29 |
| --- | ---: | ---: |
| Clock | 85 MHz | 110 MHz |
| Logic used | 84 % | 84 % |
| Worst setup slack, processor's clock | -4.199 ns | -4.729 ns |
| Worst setup slack, HDMI clock | +0.392 ns | +0.689 ns |
| Worst hold slack | +0.238 ns | +0.221 ns |

**The processor's clock is above what Quartus guarantees** in its worst case: the slowest chip, at 100 °C. The official ao486 core is in the same case: compiled by us at its own 90 MHz, its worst slack is -5.850 ns. We keep our cores within the same proportion (-4.79 ns at 110 MHz), we choose among several compiles, and both cores have run on our MiSTer. But we have tried them on one board only.

**The SDRAM module is at its limit too.** At 110 MHz it works with a CAS latency of 3. The computed margin is about 1 ns on commands and used up on reads: between -0.3 and +0.3 ns before the clock edge, depending on the chips that one supposes, and -0.5 ns after it. At 100 MHz, z486fast23 had 1.510 and 1.064 ns. Our module follows; another one may not.

**These sources give these files.** We compiled the published sources of z486fast29 again: with the date of the file set to the same day, Quartus gives the same RBF, byte for byte. The same holds for z486dx2q.

## What we do not know

- How z486dx2q runs Windows 3.11 and MP3s: the last tries were with z486dx2e.
- How z486fast29 runs on other boards and with other SDRAM modules.
- How games run over Wi-Fi, over the Internet or with DOSBox on a real MiSTer: only in simulation so far.
- How much power is left for other programs while an MP3 plays.
- How fast Windows itself is: nothing was timed there.
- The known faults and limits are at the end of the [processor's list of changes](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md#9-known-limits).
