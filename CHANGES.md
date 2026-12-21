# What P2i Lab changed in z486_MiSTer

This page covers the branch `p2i`: 23 commits, from November 22 to December 20, 2026, on top of nand2mario's z486_MiSTer as it was in release `20261025` (commit `c1b99f3`), plus one commit for each version that we publish. It is about the PC around the processor. The processor has [its own list](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md), and the results are in [RESULTS.md](RESULTS.md).

## Two cores

- **The 486 core and the Fast core** come from the same sources (`P2I_CORE_486`, `P2I_CORE_FAST`). The chip is full, so each one leaves out what only the other needs: [`dd98005`](https://github.com/P2i-Lab/z486_MiSTer/commit/dd9800582cdae679a6897c072c35a32187c0631a).
- **486 core:** the menu line "Turbo" chooses between a 486DX2-66 (On) and a 486DX-33 (Off). It comes from the "CPU Timing" setting of our first versions: [`453efc0`](https://github.com/P2i-Lab/z486_MiSTer/commit/453efc08bb1769884e939017b74fd5c9d0ceb23c).
- **Fast core:** the menu line "CPU Speed" is z486's own, and slows the processor down for old games.
- **Caches:** 16 KB of instructions and 16 KB of data in the Fast core, 8 KB each in the 486 core: [`1215156`](https://github.com/P2i-Lab/z486_MiSTer/commit/1215156443ad3be43de55501cdd2ad2a87d35ffb).
- **Left out of both, to make room:** z486's debug stream, the HDMI picture filters (triple buffering stays: [`dd98005`](https://github.com/P2i-Lab/z486_MiSTer/commit/dd9800582cdae679a6897c072c35a32187c0631a)), the MiSTer's ALSA sound input (so MidiLink's software synthesizers are silent) and the low-latency video mode (`vsync_adjust=2` behaves as 1).

## A serial port, for the Internet

z486 decoded the addresses of COM1 but had no serial port behind them: Windows could not open COM1. The core now has ao486's 16550 (from OpenCores) at 3F8h, IRQ 4, on the MiSTer's serial line. With the UART mode "PPP" of the MiSTer's menu, Windows 3.11 and Windows 95 go on the Internet at 115,200 bits per second: [`6355236`](https://github.com/P2i-Lab/z486_MiSTer/commit/63552367cf27e1ac3f8071f45834836040881858).

## Memory

The SDRAM controller ([`src/memory/sdram.v`](src/memory/sdram.v)) was rewritten around open rows.

- **Rows stay open** in each bank, and neighbouring blocks sit in different banks: [`0d7dd5c`](https://github.com/P2i-Lab/z486_MiSTer/commit/0d7dd5c2fb78faf45336c929d01ae048cd163146).
- **Bytes are written directly**, with the module's byte masks on A12 and A11, instead of reading the word first: [`bc7c9fc`](https://github.com/P2i-Lab/z486_MiSTer/commit/bc7c9fc956760354e26fb3ac4233e2913935c717).
- **Fast core:** the first read command leaves in the clock that takes the request, a double word is answered as soon as its second half arrives, and the banks are spread with bits of the row number. Quake gains 1.05 % and 0.40 %: [`093828d`](https://github.com/P2i-Lab/z486_MiSTer/commit/093828d2369bf90ffd0e032198075db34bb9b899).
- **Pin registers** stay in the chip's I/O cells. Our first version with open rows showed a black screen on the board because some had moved: [`7030eec`](https://github.com/P2i-Lab/z486_MiSTer/commit/7030eec5f9c3e45b6a32252cb2c54d49444209ca).

Clocks per request, in simulation, with the controller against a strict model of the SDRAM chips ([`0d7dd5c`](https://github.com/P2i-Lab/z486_MiSTer/commit/0d7dd5c2fb78faf45336c929d01ae048cd163146)):

| Requests | Before | Open rows |
| --- | ---: | ---: |
| Writes of a double word, one after the other | 7.1 | 3.1 |
| Writes of a word | 6.1 | 3.1 |
| Writes of a byte | 13.1 | 7.2 |
| Reads of a cache line | 14.2 | 12.3 |
| Single reads | 8.1 | 6.2 |
| A copy loop | 8.5 | 6.5 |
| Reads of a cache line, each in another row | 14.1 | 15.9 |

The last line is the price: a row that is open must be closed first. With random traffic of every kind, the same work takes 165,000 clocks instead of 209,000. These figures are older than the byte masks, which make byte writes cheaper still.

## Video

- **Fast core, VGA memory:** writes are posted by the processor, and a byte goes in every clock instead of every other clock. A double word in planar mode takes 5 clocks instead of 9: [`9bb12db`](https://github.com/P2i-Lab/z486_MiSTer/commit/9bb12db9068a32dcee9be4fef41c169f5b8fd812).
- **HDMI and analog output:** registers added where the paths were too long for the 148.5 MHz video clock. The picture does not change: [`44eecf3`](https://github.com/P2i-Lab/z486_MiSTer/commit/44eecf31dc5984bcf3fe272cdf3076e342c0fa15), [`52391e0`](https://github.com/P2i-Lab/z486_MiSTer/commit/52391e063ce66a3b1b147ac0db64b26d84d6fb25), [`a0bbf75`](https://github.com/P2i-Lab/z486_MiSTer/commit/a0bbf7575dd1e5b4192cfc17ed31b35b841446b9).

## A faster clock

- **Profiles for 90, 95 and 100 MHz** in `build_profile.py`, for the Fast core: [`db82645`](https://github.com/P2i-Lab/z486_MiSTer/commit/db826455125866af369938b7f2c84155cf0b1d5b), [`b1c28d9`](https://github.com/P2i-Lab/z486_MiSTer/commit/b1c28d96143101864a2817a6149025a203d57eb8), [`656e381`](https://github.com/P2i-Lab/z486_MiSTer/commit/656e381d3ac002e43d586f47c000dd2b776d1434). Every device of the PC takes its rate from the same constant, so timers, sound and serial port stay right.
- **Shorter paths** between the processor, its caches and the SDRAM pins, with the same timing at the pins: [`e36b96e`](https://github.com/P2i-Lab/z486_MiSTer/commit/e36b96ee9d5595b9d372be60890e4e0e9def6d75), [`52391e0`](https://github.com/P2i-Lab/z486_MiSTer/commit/52391e063ce66a3b1b147ac0db64b26d84d6fb25), [`1f76aba`](https://github.com/P2i-Lab/z486_MiSTer/commit/1f76aba88dca3630d2aa907a039b4ce6aa324d4e).
- A declaration moved because Quartus 17 stopped on it: [`c21983c`](https://github.com/P2i-Lab/z486_MiSTer/commit/c21983caa03ccb22ff8010ce66a12a222130aed6).

## The simulator

The whole PC runs in Verilator (`verilator/`), with the user's disk image and the board's own SDRAM controller. We boot DOS, then Windows 3.11, on it before any version goes on a real MiSTer.

- The speed settings, picture checksums, more keys: [`d5e8352`](https://github.com/P2i-Lab/z486_MiSTer/commit/d5e83524265e4a421171cf0fb7b110284457e7f5). The last text screen printed, for benchmarks: [`df5efb1`](https://github.com/P2i-Lab/z486_MiSTer/commit/df5efb114417b0c5953d4c2ee91b1fb761510096).
- The simple memory model builds again: [`001f57f`](https://github.com/P2i-Lab/z486_MiSTer/commit/001f57f5b62d4b1e8f01a9ab38d17df904994290).
- The disk image is mapped instead of read into memory: two runs of one disk share it instead of taking 2 GB each: [`7ac2e59`](https://github.com/P2i-Lab/z486_MiSTer/commit/7ac2e59369468d50c953533baa7c2e25a746ba4d).
- A floppy drive can be added to a PC restored from a saved state: [`24ca76d`](https://github.com/P2i-Lab/z486_MiSTer/commit/24ca76def72b7d43bea224573255e18722dbe92d).

## MiSTerFS, the shared folder

This part is in other repositories. The MiSTer project accepted it on December 21, 2026:

- short names for DOS and Windows 3.11 ([Main_MiSTer 1478](https://github.com/MiSTer-devel/Main_MiSTer/pull/1478));
- long names ([Main_MiSTer 1479](https://github.com/MiSTer-devel/Main_MiSTer/pull/1479));
- hard disk writes gathered into larger ones ([Main_MiSTer 1480](https://github.com/MiSTer-devel/Main_MiSTer/pull/1480));
- the Windows 95 driver that shows the long names ([ao486_MiSTer 261](https://github.com/MiSTer-devel/ao486_MiSTer/pull/261)).

Until the next official version of the MiSTer's program, [p2i-lab.com/486](https://p2i-lab.com/486/#misterfs) gives our build and explains how to install it.

It also works with the official z486 and ao486 cores: nothing changes in the core itself.

## Every commit

**November 22**

- [`453efc0`](https://github.com/P2i-Lab/z486_MiSTer/commit/453efc08bb1769884e939017b74fd5c9d0ceb23c) CPU Timing setting: the Intel486 instruction durations of the z486 CPU (pace486)

**November 23**

- [`d5e8352`](https://github.com/P2i-Lab/z486_MiSTer/commit/d5e83524265e4a421171cf0fb7b110284457e7f5) sim: --pace-sel (the CPU Timing setting, also after a restore), picture checksum, more key names

**November 29**

- [`0d7dd5c`](https://github.com/P2i-Lab/z486_MiSTer/commit/0d7dd5c2fb78faf45336c929d01ae048cd163146) sdram: open pages and bank interleave; the harness can run the board's controller
- [`7030eec`](https://github.com/P2i-Lab/z486_MiSTer/commit/7030eec5f9c3e45b6a32252cb2c54d49444209ca) sdram: keep the pin registers in the I/O cells (no synchronous load / clear)

**November 30**

- [`df5efb1`](https://github.com/P2i-Lab/z486_MiSTer/commit/df5efb114417b0c5953d4c2ee91b1fb761510096) bus486 (the 486 board model of the CPU's pacer) in the file lists; the harness prints the screen it stops on
- [`6355236`](https://github.com/P2i-Lab/z486_MiSTer/commit/63552367cf27e1ac3f8071f45834836040881858) COM1: ao486's 16550 on 3F8h / IRQ 4, on the MiSTer's serial line

**December 4**

- [`dd98005`](https://github.com/P2i-Lab/z486_MiSTer/commit/dd9800582cdae679a6897c072c35a32187c0631a) Two cores (486 / Fast), no debug stream, triple buffering without the filters
- [`1215156`](https://github.com/P2i-Lab/z486_MiSTer/commit/1215156443ad3be43de55501cdd2ad2a87d35ffb) Fast core: 16 KB caches
- [`9bb12db`](https://github.com/P2i-Lab/z486_MiSTer/commit/9bb12db9068a32dcee9be4fef41c169f5b8fd812) Fast core: VGA writes behind the posted queue (I/O gate, a byte a clock)

**December 13**

- [`44eecf3`](https://github.com/P2i-Lab/z486_MiSTer/commit/44eecf31dc5984bcf3fe272cdf3076e342c0fa15) sys: register the analog output converter's inputs first

**December 16**

- [`bc7c9fc`](https://github.com/P2i-Lab/z486_MiSTer/commit/bc7c9fc956760354e26fb3ac4233e2913935c717) sdram: byte masks on A12 / A11, no read before a partial write
- [`093828d`](https://github.com/P2i-Lab/z486_MiSTer/commit/093828d2369bf90ffd0e032198075db34bb9b899) Fast core: SDRAM reads two cycles sooner, banks split with row bits
- [`e36b96e`](https://github.com/P2i-Lab/z486_MiSTer/commit/e36b96ee9d5595b9d372be60890e4e0e9def6d75) memory: the BIOS mirror and the SDRAM port select off the long paths
- [`52391e0`](https://github.com/P2i-Lab/z486_MiSTer/commit/52391e063ce66a3b1b147ac0db64b26d84d6fb25) system: three paths cut for the clocks (ramsel, HDMI scaler), same values
- [`a0bbf75`](https://github.com/P2i-Lab/z486_MiSTer/commit/a0bbf7575dd1e5b4192cfc17ed31b35b841446b9) system: five more HDMI paths cut, and a decode that Quartus 17 accepts
- [`c21983c`](https://github.com/P2i-Lab/z486_MiSTer/commit/c21983caa03ccb22ff8010ce66a12a222130aed6) memory: a simulation switch out of its generate block (Quartus 17)

**December 17**

- [`db82645`](https://github.com/P2i-Lab/z486_MiSTer/commit/db826455125866af369938b7f2c84155cf0b1d5b) build: a 90 MHz profile for the Fast core

**December 18**

- [`1f76aba`](https://github.com/P2i-Lab/z486_MiSTer/commit/1f76aba88dca3630d2aa907a039b4ce6aa324d4e) memory: shorter paths to the SDRAM's pins and the data cache (timing only)
- [`b1c28d9`](https://github.com/P2i-Lab/z486_MiSTer/commit/b1c28d96143101864a2817a6149025a203d57eb8) build: a 95 MHz profile for the Fast core
- [`656e381`](https://github.com/P2i-Lab/z486_MiSTer/commit/656e381d3ac002e43d586f47c000dd2b776d1434) build: a 100 MHz profile for the Fast core

**December 19**

- [`001f57f`](https://github.com/P2i-Lab/z486_MiSTer/commit/001f57f5b62d4b1e8f01a9ab38d17df904994290) sim: the simple memory model builds again (SDRAM_MODEL=sim)
- [`7ac2e59`](https://github.com/P2i-Lab/z486_MiSTer/commit/7ac2e59369468d50c953533baa7c2e25a746ba4d) sim: map the disk image instead of reading it into memory

**December 20**

- [`24ca76d`](https://github.com/P2i-Lab/z486_MiSTer/commit/24ca76def72b7d43bea224573255e18722dbe92d) Simulator: --attach-floppy gives a restored PC a floppy drive

The versions:

- z486fast23, December 18: [`9da0fe2`](https://github.com/P2i-Lab/z486_MiSTer/commit/9da0fe29eab2c710a0d7a59c506afba605058811) (tag `z486fast23-20261218`)
- z486dx2k, December 18: [`b27ad04`](https://github.com/P2i-Lab/z486_MiSTer/commit/b27ad04add38fc1c39703b1b466ddc9569f71b45) (tag `z486dx2k-20261218`)
