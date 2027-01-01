# Results of the two cores

Every result we have for the z486dx2 and the z586, as of January 2, 2027. Until December, the z586 was called the Fast core, z486fast. What was changed is in [CHANGES.md](CHANGES.md).

Contents: [On our MiSTer](#on-our-mister) · [The test floppy](#the-test-floppy) · [Quake](#quake) · [3DBench](#3dbench-10c) · [TOPBENCH](#topbench-040b) · [SpeedSys](#speedsys-478) · [MP3s](#mp3s-with-winplay3) · [Windows and the Internet](#windows-and-the-internet) · [In simulation](#in-simulation) · [On the chip](#on-the-chip) · [What we do not know](#what-we-do-not-know)

## On our MiSTer

One MiSTer, with an SDRAM module. The programs were started by hand and their results read on the screen.

| | z486dx2, Turbo on | z586 |
| --- | ---: | ---: |
| Version measured | z486dx2p, December 25 | z586_20270102.rbf, January 1 |
| Processor clock | 85 MHz, at the pace of a 486DX2-66 | 105 MHz |
| Quake 1.06, timedemo demo3, with sound | 7.0 fps | 24.6 fps with 128 MB of memory, 24.4 with 64 MB |
| 3DBench 1.0c | not tried | 148.2 fps |
| TOPBENCH 0.40b, score | 181 (Turbo off: 130) | 628 |
| SpeedSys 4.78, processor | 24.64 (Turbo off: 12.32 \*) | 69.30 |
| WinPlay3, 192 kbit/s MP3 | mono, lowest quality \* | stereo, full quality \* |
| Windows | 3.11 and 95 \* | 95 and 98 Second Edition \*\* |
| Internet (PPP on COM1) | 115,200 bit/s \* | 115,200 bit/s \* |

\* With earlier versions: z486dx2e, of December 10, for the z486dx2; z486fast23, of December 18, at 100 MHz, for the z586.

\*\* With z586_20270101.rbf, a trial version of the same processor at the same clock, without the picture filters. Windows 98 was installed with it. The version that we publish has started it too.

The z486dx2 that we publish now is the one of January 1, 2027. It differs from z486dx2p and z486dx2q in corrections, in the picture filters and in the place of the memory's clock. It keeps the same table of instruction times, and we have not measured it again.

The figures of real PCs below were published by other people. We name them each time.

## The test floppy

On [our page](https://p2i-lab.com/486/#test) there is a floppy image that tests the core on your MiSTer. Small programs run again and again, and each result is compared with the one of a real Intel processor. Meanwhile the floppy reads the hard disk, plays silence on the Sound Blaster, follows the mouse, counts the interrupts and checks the memory. It never writes to a disk.

| z586_20270102.rbf, January 1, 2027 | 30 minutes, 64 MB | 3 minutes, 128 MB |
| --- | ---: | ---: |
| Programs run / wrong | 6,995 / 0 | 695 / 0 |
| Interrupts / lost | 37,810,510 / 0 | 3,711,648 / 0 |
| Disk sectors read / errors | 6,436,712 / 0 | 631,368 / 0 |
| Sound blocks played | 614,408 | 60,646 |
| Words of memory checked / wrong | 2,284 million / 0 | 226 million / 0 |

z486dx2_20270101.rbf: no mistake in the 3 minutes of the short test, on January 2, 2027: 180 programs, none wrong; 3,422,484 interrupts, none lost; 575,064 sectors read without an error; 58 million memory words, none wrong.

The same floppy, or its first forms, has found faults on our MiSTer:

- z486fast29, the version before: 120 interrupts lost out of 1.39 million in a few minutes, and wrong words in memory ([what was wrong](CHANGES.md#memory)).
- The z586 at 110 MHz: wrong results after 14 seconds. At 105 MHz, the same file of the same core made no mistake: it was a trial core with a choice of clocks. That is why we stay at 105 MHz.
- A trial version at 105 MHz, wrong after 12 seconds: Quartus 17.0.2 had made a wrong circuit from a correct text. We did not publish it.

## Quake

Frames per second, timedemo demo3:

| | fps |
| --- | ---: |
| Our z486dx2 | 7.0 |
| 486DX2-66 | 7.8 |
| 486DX4-120 (AMD) | 12.4 |
| 5x86-133 (AMD) | 13.6 |
| Pentium 75 | 20.0 |
| Pentium 90 | 24.3 |
| **Our z586** | **24.6** |
| Pentium 100, good PCI video card | 26 to 29 |

Our cores run Quake 1.06 with the sound on: 1,090 frames in 154.7 s (z486dx2q) and 44.3 s (z586 with 128 MB of memory; 44.6 s with 64 MB). z486fast23 took 51.3 s, and 51.4 s after an hour and a half of Quake; we have not tried so long a run since. The real PCs come from [thandor.net](https://thandor.net/benchmark/33): Quake 1.08, without the sound, the same demo. Their 486s are on a later PCI board, which explains most of the gap between our z486dx2 and the real 486DX2-66.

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
| January 1 | z586 | [`15ce17d`](https://github.com/P2i-Lab/z486/commit/15ce17d4f1c0da80d7a1c30940eefb5dca775641) | 105 MHz | 24.6 (128 MB), 24.4 (64 MB) |

z486fast28 and z486fast29 took the same 44.2 s: they are less than a tenth of a second apart. Every version before the z586 was measured with 64 MB.

At the pace of a 486DX2-66, the same versions gave 6.3 (z486fpu5), 6.6 (z486fpu7 and z486fpu8) and 7.0 (z486dx2e, [`902e5b4`](https://github.com/P2i-Lab/z486/commit/902e5b4cceb4a221077888021bc2ace603829851)).

## 3DBench 1.0c

| | Middle of the list | Best |
| --- | ---: | ---: |
| 486DX2-66 (28 PCs) | 43 | 52 |
| AMD 5x86-133 (36 PCs) | 77 | 85 |
| Pentium 100 (31 PCs) | 91 | 110 |
| Pentium 133 (37 PCs) | 101 | 124 |
| Pentium 166 (10 PCs) | 114 | 137 |
| **Our z586** | **148.2** | |

The real PCs come from [Phil's Ultimate VGA Benchmark Database](https://docs.google.com/spreadsheets/d/1PPPODxY7rdg0omIeEWgJKD_Y4pKcvKiMsTjXgDB343A/htmlview), read on December 25, 2026, with processors at their normal speed. z486fast28 gave 103.9 on December 25.

This does not make the z586 a Pentium 166. 3DBench spends much of its time filling areas and copying the picture to the video card, and we have made both much shorter. Our video card is also in the same chip as the processor; on a real PC, the picture has to cross the motherboard. In Quake, which calculates more, the z586 is like a Pentium 90.

## TOPBENCH 0.40b

Millionths of a second: less is better, except for the score.

| Test | Our z486dx2 | A real 486DX2-66 | Our z586 | A real 486DX4-120 | A real Pentium 133 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Memory: fill, copy, search | 87 | 82 | 39 | 55 | 32 |
| Reads and writes at many addresses | 46 | 53 | 16 | 31 | 4 |
| Instructions of all kinds | 37 | 45 | 14 | 25 | 11 |
| Text on the screen | 140 | 139 | 15 | 61 | 77 |
| Code like that of a 3D game | 31 | 33 | 10 | 20 | 6 |
| Total | 341 | 352 | 94 | 192 | 130 |
| **Score** | **181** | 185 | **628** | 332 | 357 |

The real PCs come from the list that is part of [TOPBENCH](https://github.com/MobyGamer/TOPBENCH). Nine of its eleven 486DX2-66s score between 170 and 218. With Turbo off, our z486dx2 scores 130, like a real 486DX-33. The score of the z586 is above the Pentium 133's only because that PC is slow at writing to its screen: in the four other tests, the Pentium wins. z486fast28, at 110 MHz, scored 600.

## SpeedSys 4.78

Processor: 69.30 for the z586, 24.64 for the z486dx2 (12.32 with Turbo off, in z486dx2e). On the scale that SpeedSys draws, a 486DX2-50 stands at about 20, a 5x86-133 at about 44 and a Pentium 133 at about 102. z486fast28 had 72.75 at 110 MHz: in each megahertz, as much as the z586. SpeedSys takes the z586 for an Intel Pentium at 105 MHz.

Writes to the VESA video memory: 122,850 KB/s on the z586, 73,406 on z486fast28.

With the usual `boot0.rom`, SpeedSys 4.78 freezes after its first lines: it looks for the name of the BIOS's maker, and loses its way when it does not know it. The BIOS on [our page](https://p2i-lab.com/486/#bios) holds a line that it understands.

## MP3s with WinPlay3

Under Windows 3.11, the Fast core of December 18 (z486fast23) plays a 192 kbit/s MP3 in stereo at full quality, with WinPlay3 as it was released. The z486dx2 plays it in mono at the lowest quality, and stutters with Turbo off. Fraunhofer's own table, which comes with WinPlay3, says the same of real processors: stereo is for the Pentium, a 486DX2-66 plays in mono only.

## Windows and the Internet

- Windows 3.11 and Windows 95 start and work on both cores. We have timed nothing there.
- Windows 98 Second Edition was installed on January 1, 2027 with the z586, from its upgrade CD, over a copy of a Windows 95 disk. Internet Explorer goes on the Internet through the network card, and Winamp plays music. We have not tried Windows 98 on the z486dx2.
- Tomb Raider, the MS-DOS version of 1996, runs smoothly on the z586 with good sound. We have not counted its frames.
- The Internet through COM1 at 115,200 bit/s, with the MiSTer's PPP mode: Trumpet Winsock and Netscape under Windows 3.11, and Windows 95.
- The network card (NE2000) over Wi-Fi, with our version of NetBridge: Windows 95 opens web pages in Internet Explorer 3, on both cores, and plays radio stations in Winamp. On December 27, with z486fast29 and then with z486dx2q, our test program had an address from the router in 10 to 14 ms; its 80 messages to the router all came back, in 1 to 38 ms, and 19 of the 20 to the Internet.
- The network card by cable, with James Gill's NetBridge: a member of the MiSTer FPGA Discord has played DOOM against a real Pentium 166 with z486dx2p, and listened to web radio in Windows.
- The shared folder (MiSTerFS) shows files and folders, and copies work in Windows 3.11 and Windows 95, with [our changes to the MiSTer's program](CHANGES.md#misterfs-the-shared-folder).

## In simulation

The z486dx2 and the z586 no longer come from the same sources of the processor: [`61947bf`](https://github.com/P2i-Lab/z486/commit/61947bfce984d32478073ddd167ddb507d4486e1) for the z486dx2, [`15ce17d`](https://github.com/P2i-Lab/z486/commit/15ce17d4f1c0da80d7a1c30940eefb5dca775641) for the z586, one commit later. On them, we ran:

- 691 of our test programs on each core. Their results are the same on both, except for ten programs that count clocks or tell at which instruction an event came;
- 63 programs with more than 20,000 pairs of instructions, with interrupts at every turn, next to a real Intel processor: every difference explained;
- on the z586, some 130 programs written for its new short cuts, also with slow memories and with interrupts, next to a real Intel processor: every difference explained;
- on the z586, 29 scenes of games, benchmarks and Windows in the simulated PC, with every instruction checked against a second, simple model of the processor: in step to the end;
- the interrupt controllers with a processor that works as Windows 95 does ([`tests/tb_irq_ack.sv`](tests/tb_irq_ack.sv)): no interrupt lost in 127,610. The former ones lost one after 327;
- the public tests of the sources, with the commands of the [processor's README](https://github.com/P2i-Lab/z486/blob/p2i/README.md#build-and-test): all pass.

The full list below was run on the sources of December 25, [`42217a1`](https://github.com/P2i-Lab/z486/commit/42217a1ecc2c830ac6ce9a270943195f349558b0):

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

The network card was checked in the simulated PC with our sources of December 22: it sent and received packets of 60 to 1,514 bytes without an error, on both cores. Since then, two simulated PCs have played DOOM, Duke Nukem 3D and Quake with each other through our version of NetBridge, with the rules of a Wi-Fi network, and one of them has played DOOM with a real DOSBox. 

## On the chip

Quartus Prime Lite 17.0.2, for the MiSTer's Cyclone V:

| | z486dx2_20270101 | z586_20270102 |
| --- | ---: | ---: |
| Clock | 85 MHz | 105 MHz |
| Logic used | 85 % | 86 % |
| Worst setup slack, processor's clock | -3.380 ns | -4.771 ns |
| Worst setup slack, HDMI clock | +0.325 ns | +0.194 ns |
| Worst hold slack | +0.236 ns | +0.240 ns |

**The processor's clock is above what Quartus guarantees** in its worst case: the slowest chip, at 100 °C. The official ao486 core is in the same case: compiled by us at its own 90 MHz, its worst slack is -5.850 ns. We keep our cores within the same proportion (-5.01 ns at 105 MHz) and choose among several compiles. On our MiSTer, a trial core with a choice of clocks worked at 105 MHz and made mistakes at 110. But that is one chip. No two are the same, and a warm one is a little slower: hence the test floppy.

**The SDRAM module.** Until December, its clock stood half a period behind the core's. On our MiSTer that is a narrow bad point: z486fast29 read or wrote wrong words there. The clock now comes earlier, 3,869 ps behind the core's at 105 MHz and 6,617 ps at 85 MHz. Around the new place, five places from 3,274 to 4,464 ps gave no error at 105 MHz.

**These sources give these files.** We compiled the sources of both tags again: with the date of the file set to the same day, Quartus gives the same RBF, byte for byte.

## What we do not know

- How the z486dx2 of January 1 runs MP3s: the last try was with z486dx2e.
- How the z586 runs on other boards and with other SDRAM modules.
- How games run over Wi-Fi, over the Internet or with DOSBox on a real MiSTer: only in simulation so far.
- Why Windows 98 uses the floppy drives in MS-DOS compatibility mode.
- How much power is left for other programs while an MP3 plays.
- How fast Windows itself is: nothing was timed there.
- The known faults and limits are at the end of the [processor's list of changes](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md#9-known-limits).
