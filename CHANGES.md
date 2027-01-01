# What P2i Lab changed in z486_MiSTer

This page covers the branch `p2i`: 52 commits, not counting those of these texts, from November 22, 2026 to January 1, 2027, on top of nand2mario's z486_MiSTer as it was in release `20261025` (commit `c1b99f3`), plus one commit for each version that we publish. It is about the PC around the processor. The processor has [its own list](https://github.com/P2i-Lab/z486/blob/p2i/CHANGES.md), and the results are in [RESULTS.md](RESULTS.md).

Thirteen of these commits are the work of others, included under their own names: ten by janisc, one each by vanfanel, nand2mario and James Gill.

## Two cores

- **The 486 core and the Fast core** come from the same sources (`P2I_CORE_486`, `P2I_CORE_FAST`). To save room on the chip, each one leaves out what only the other needs: [`dd98005`](https://github.com/P2i-Lab/z486_MiSTer/commit/dd9800582cdae679a6897c072c35a32187c0631a). The files are called z486dx2 and, since January 2027, z586; before that, the Fast core was z486fast.
- **z486dx2:** the menu line "Turbo" chooses between a 486DX2-66 (On) and a 486DX-33 (Off). It comes from the "CPU Timing" setting of our first versions: [`453efc0`](https://github.com/P2i-Lab/z486_MiSTer/commit/453efc08bb1769884e939017b74fd5c9d0ceb23c).
- **z586:** the menu line "CPU Speed" is z486's own, and slows the processor down for old games.
- **The menu says which core is running**, and at what clock: [`36b51fe`](https://github.com/P2i-Lab/z486_MiSTer/commit/36b51fe7ec3e51bbe16fc46410b26103ce3b60d1), [`f86d7c9`](https://github.com/P2i-Lab/z486_MiSTer/commit/f86d7c9bb4df62cf34763cb2ad7c97fca5d6b39c).
- **Saved settings:** our cores share their settings file with nand2mario's z486. They now read it as that core and ao486 do: [`9b7e52b`](https://github.com/P2i-Lab/z486_MiSTer/commit/9b7e52b89a57eb721757b8c5989bbdeadc2dfd4a), [`d68e52e`](https://github.com/P2i-Lab/z486_MiSTer/commit/d68e52ee6c2d6284d3c9b7040ea4436078ff02d2). Six settings saved with a version of ours older than December 18 have to be chosen again once: 16/24bit mode, 16bit format, Border, FM mode, CPU Speed and Turbo.
- **Caches:** 16 KB of instructions and 16 KB of data in the Fast core, 8 KB each in the 486 core: [`1215156`](https://github.com/P2i-Lab/z486_MiSTer/commit/1215156443ad3be43de55501cdd2ad2a87d35ffb).
- **Left out of both, to make room:** z486's debug stream, the MiSTer's ALSA sound input (so MidiLink's software synthesizers are silent) and the low-latency video mode (`vsync_adjust=2` behaves as 1).
- **The HDMI picture filters**, left out from December 4 to 26, are back: [`36b51fe`](https://github.com/P2i-Lab/z486_MiSTer/commit/36b51fe7ec3e51bbe16fc46410b26103ce3b60d1), [`f86d7c9`](https://github.com/P2i-Lab/z486_MiSTer/commit/f86d7c9bb4df62cf34763cb2ad7c97fca5d6b39c).

## Interrupts

**An interrupt could be lost.** The processor takes the number of an interrupt one clock before the interrupt controllers see its acknowledge. When a more urgent request came in that very clock, the controllers took the new one for served, and the processor ran the older one. A byte of the mouse or the keyboard then stayed in its place for ever, and both were dead. Windows 95 with its own disk driver met this within a day. What counts as served is now what was shown to the processor: [`44eef64`](https://github.com/P2i-Lab/z486_MiSTer/commit/44eef643a141cee08febed4e250df055e56f2e2a).

- On our MiSTer, a few minutes of our test lost 120 interrupts out of 1.39 million with z486fast29. Half an hour with the z586: none out of 38 million.
- [`tests/tb_irq_ack.sv`](tests/tb_irq_ack.sv) shows it in simulation: the former controllers fail after 327 acknowledges, the new ones pass 127,610.

## Floppy drive

Writing a floppy in Windows could take more than an hour, and leave the drive stuck. Four faults of the floppy controller: [`03fc5b9`](https://github.com/P2i-Lab/z486_MiSTer/commit/03fc5b91a001e667296122afb70b8a37c6df6425).

- A format waited for more bytes than the command needs, for ever when Windows' own driver sent it.
- After a reset in the middle of a transfer, the controller was deaf until the whole PC was reset.
- Every sector was a request of its own to the MiSTer, and each one waited for the SD card. Up to eight now go together.
- The time of a step was calculated the wrong way round, and a seek that moves nothing took a whole step.

On our MiSTer, Windows 98 now writes its startup floppy quickly.

## A serial port, for the Internet

z486 decoded the addresses of COM1 but had no serial port behind them: Windows could not open COM1. The core now has ao486's 16550 (from OpenCores) at 3F8h, IRQ 4, on the MiSTer's serial line. With the UART mode "PPP" of the MiSTer's menu, Windows 3.11 and Windows 95 go on the Internet at 115,200 bits per second: [`6355236`](https://github.com/P2i-Lab/z486_MiSTer/commit/63552367cf27e1ac3f8071f45834836040881858).

## A network card

An NE2000, at address 300h with IRQ 3 or 9: [`e0b8d24`](https://github.com/P2i-Lab/z486_MiSTer/commit/e0b8d24dd7f242c38cc5bbabaa2cd3423b2302cc), [`5d7d604`](https://github.com/P2i-Lab/z486_MiSTer/commit/5d7d604a564e2232eaca0e33ab4910cf311edd4f). It is the work of James Gill (jnngill), part of [MiSTer NetBridge](https://github.com/jnngill/MiSTer_NetBridge) and offered to nand2mario's core in [pull request 130](https://github.com/nand2mario/z486_MiSTer/pull/130).

- It is off until you choose "300h IRQ 3" in the menu, under Hardware, NE2000 Network. The MIDI output already uses IRQ 9.
- It needs a network driver in DOS or Windows, and the `netbridge` helper on the MiSTer. James Gill's helper works by cable. We have made a version of it that adds Wi-Fi, several MiSTers on one network, and IPX games over the Internet in the way of DOSBox: [our guide in pictures](https://p2i-lab.com/486/lan.html) has the files, with their sources, and explains the settings.
- **An address of its own on each MiSTer.** Every card had the same hardware address, 02:4E:45:32:4B:01, so two of them on one network got in each other's way. The card now takes the address that our helper gives it: the MiSTer's own one on Wi-Fi, where an access point lets no other through, and one of its own for each MiSTer on a cable. With James Gill's helper, or without any, it keeps the old address, and "NE2000 Address" in the menu can change its last digit: [`c85c7b3`](https://github.com/P2i-Lab/z486_MiSTer/commit/c85c7b392c9f1a2e82d5ee3e68e8e555c90a4063), [`a7ebe5f`](https://github.com/P2i-Lab/z486_MiSTer/commit/a7ebe5ffa86b53a88a4059633b679662d43181b5).
- On a real MiSTer: by cable, with James Gill's helper and z486dx2p, a member of the MiSTer FPGA Discord has listened to web radio in Windows and played DOOM against a real Pentium 166. Over Wi-Fi, with our helper, Windows 95 opens web pages and plays radio stations on our MiSTer.
- In simulation only so far: games between two of our PCs over Wi-Fi and over the Internet, and games with DOSBox. DOOM, Duke Nukem 3D and Quake have run that way.

## Memory

The SDRAM controller ([`src/memory/sdram.v`](src/memory/sdram.v)) was rewritten around open rows.

- **Rows stay open** in each bank, and neighbouring blocks sit in different banks: [`0d7dd5c`](https://github.com/P2i-Lab/z486_MiSTer/commit/0d7dd5c2fb78faf45336c929d01ae048cd163146).
- **Bytes are written directly**, with the module's byte masks on A12 and A11, instead of reading the word first: [`bc7c9fc`](https://github.com/P2i-Lab/z486_MiSTer/commit/bc7c9fc956760354e26fb3ac4233e2913935c717).
- **Fast core:** the first read command leaves in the clock that takes the request, a double word is answered as soon as its second half arrives, and the banks are spread with bits of the row number. Quake gains 1.05 % and 0.40 %: [`093828d`](https://github.com/P2i-Lab/z486_MiSTer/commit/093828d2369bf90ffd0e032198075db34bb9b899).
- **Fast core:** a cache line comes in the order of a 486, starting with the double word that the processor waits for: [`cfaf7b5`](https://github.com/P2i-Lab/z486_MiSTer/commit/cfaf7b5853c366d01bac0cb820da5e28c57a549a).
- **Above 100 MHz**, the module works with a CAS latency of 3 clocks instead of 2.
- **The module's clock has left a bad point.** It stood half a period behind the core's. On our MiSTer, z486fast29 read or wrote wrong words there: 620 in 370 million, in a test made to provoke it. The same core with its memory clock a little earlier made none in 372 million. The clock now stands 3,869 ps behind the core's at 105 MHz, and 6,617 ps at 85 MHz: [`585767d`](https://github.com/P2i-Lab/z486_MiSTer/commit/585767d1666d44edca759321cb274ac78e44b9be).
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
- **z586:** a write to the video memory goes to the card in one clock instead of three, when nothing waits for it: [`52db5ef`](https://github.com/P2i-Lab/z486_MiSTer/commit/52db5eff2283beeae14350be3be482f9e08de2fe).
- **SVGA modes whose pixels are not chained by four:** a word or a double word only wrote one of its bytes, and gave one byte in every place when it was read. Windows' Tseng driver uses such writes: [`0810d11`](https://github.com/P2i-Lab/z486_MiSTer/commit/0810d11eaeb5b49f20075900f3e9534350d11b27). The fault was in z486 `20261025` too.
- **HDMI and analog output:** registers added where the paths were too long for the 148.5 MHz video clock. The picture does not change: [`44eecf3`](https://github.com/P2i-Lab/z486_MiSTer/commit/44eecf31dc5984bcf3fe272cdf3076e342c0fa15), [`52391e0`](https://github.com/P2i-Lab/z486_MiSTer/commit/52391e063ce66a3b1b147ac0db64b26d84d6fb25), [`a0bbf75`](https://github.com/P2i-Lab/z486_MiSTer/commit/a0bbf7575dd1e5b4192cfc17ed31b35b841446b9).

Four corrections by janisc, with programs that show them ([`81389e1`](https://github.com/P2i-Lab/z486_MiSTer/commit/81389e19c8c94a80ac05071b8fdc477eb1fa9602), [`c714a64`](https://github.com/P2i-Lab/z486_MiSTer/commit/c714a64f114745f7862a8bcb01159fbcf4b2354d), [`320287b`](https://github.com/P2i-Lab/z486_MiSTer/commit/320287be1656c7df5a1e9ae0540508e2e3da4c72), [`bb91004`](https://github.com/P2i-Lab/z486_MiSTer/commit/bb910049433d51e3faf32d69ceb103a6e9e49796)):

- A font loaded into another block than the first was not shown when both character sets named it: [`ddf9d4d`](https://github.com/P2i-Lab/z486_MiSTer/commit/ddf9d4d251f9b9d55d80e963969604f3552ce10b).
- Write mode 3 ignored the logical functions AND, OR and XOR: [`0ea4889`](https://github.com/P2i-Lab/z486_MiSTer/commit/0ea48899bc45c3dbd347fc62a37b063e64e49f19).
- The index of the CRTC could not be read back at 3B4h, the address of the monochrome modes: [`5c8b6e1`](https://github.com/P2i-Lab/z486_MiSTer/commit/5c8b6e12e11cee1ac11df6eba806846bae64fae2).
- In 800x600, the first column of the picture had the colour of the border: [`730bdbd`](https://github.com/P2i-Lab/z486_MiSTer/commit/730bdbdb6ba23dffd93e422d8b54058296f35080).

## Sound

- **Audio Boost** turned the loudest sounds into cracks. It now holds them at the maximum: [`1f72aa8`](https://github.com/P2i-Lab/z486_MiSTer/commit/1f72aa89ae7619ebae01a6d8e02de2b77a017d15), by janisc.
- An offset that some games leave on the Sound Blaster, Monkey Island for one, made Audio Boost quieten the music. It is taken out first: [`9f36a22`](https://github.com/P2i-Lab/z486_MiSTer/commit/9f36a22784dd253d2907585dc37f43972b588a1a), by janisc.
- **FM chip:** the timing of its ports ([`d18e2c1`](https://github.com/P2i-Lab/z486_MiSTer/commit/d18e2c155d35f38613b0008ac056751cd1b7a275), by vanfanel), and two corrections by gtaylormb, who wrote this FM chip for FPGAs (opl3_fpga): the four-operator voices of the second bank, and a held note that went on after a reset ([`15364b5`](https://github.com/P2i-Lab/z486_MiSTer/commit/15364b55551cfdb0f0d01ad5d59394d3a5df6587)).

## BIOS and start

- The BIOS image is the one of nand2mario's release `20261211`, with an answer for Windows NT 4, which asks for a PCI BIOS: [`d0f592e`](https://github.com/P2i-Lab/z486_MiSTer/commit/d0f592ec77bf38c28f7c13d993fb9c562a11891e), by nand2mario, and [`9b7e52b`](https://github.com/P2i-Lab/z486_MiSTer/commit/9b7e52b89a57eb721757b8c5989bbdeadc2dfd4a). The `boot0.rom` of before still works.
- **The BIOS waits longer for the disk:** about half a minute, where it gave up after less than a second. A message of the MiSTer's menu, such as the one that comes when a CD is unmounted, can stop the PC's disks for a second. Programs that read the disk through the BIOS then got an error; among them is Windows 95, when it runs its disks in MS-DOS compatibility mode. The new `boot0.rom` differs from the one before in two bytes, and our MiSTer has passed this test with it: [`024c9a7`](https://github.com/P2i-Lab/z486_MiSTer/commit/024c9a72b36d7f0ad4d8b479faa9b5cbe647d168). We have proposed the same change to nand2mario ([pull request 147](https://github.com/nand2mario/z486_MiSTer/pull/147)), and one that removes the stop itself to the MiSTer project ([pull request 1494](https://github.com/MiSTer-devel/Main_MiSTer/pull/1494)).
- **A BIOS with start screens**, in the style of the early 1990s, is on [our page](https://p2i-lab.com/486/#bios) with its sources. It is not in this repository. SpeedSys, which freezes with the usual `boot0.rom`, starts with it.
- There is one copy of the BIOS instead of two. The second one lay in the memory that programs may use: when a program had written over it, a reset of the processor alone ran whatever stood there: [`d8535dd`](https://github.com/P2i-Lab/z486_MiSTer/commit/d8535ddc2b1c7f0cb5971692287dd721b4017a5b).
- "RAM Size" in the menu now takes effect at a reset ([`d8535dd`](https://github.com/P2i-Lab/z486_MiSTer/commit/d8535ddc2b1c7f0cb5971692287dd721b4017a5b)), and the processor knows how much memory is installed ([`4fa4da0`](https://github.com/P2i-Lab/z486_MiSTer/commit/4fa4da02075a46271a3f1ea840ed65b85ab8edc1)).

## A faster clock

- **The Fast core went from 85 to 110 MHz in December. The z586 runs at 105 MHz**: [`585767d`](https://github.com/P2i-Lab/z486_MiSTer/commit/585767d1666d44edca759321cb274ac78e44b9be). With its processor, our MiSTer makes mistakes at 110 MHz, and none at 105: we tried both clocks with one and the same file.
- **The end of a reset is a timed signal now.** It was left out of the timing analysis, so Quartus could give it ways of two and a half periods, and a register that the reset clears could keep a wrong value: [`585767d`](https://github.com/P2i-Lab/z486_MiSTer/commit/585767d1666d44edca759321cb274ac78e44b9be).
- **Less logic** in the PC's parts of the z586, some 1,500 logic blocks, with the same behaviour: [`52db5ef`](https://github.com/P2i-Lab/z486_MiSTer/commit/52db5eff2283beeae14350be3be482f9e08de2fe).
- **Profiles for 90, 95, 100, 105 and 110 MHz** in `build_profile.py`, for the Fast core: [`db82645`](https://github.com/P2i-Lab/z486_MiSTer/commit/db826455125866af369938b7f2c84155cf0b1d5b), [`b1c28d9`](https://github.com/P2i-Lab/z486_MiSTer/commit/b1c28d96143101864a2817a6149025a203d57eb8), [`656e381`](https://github.com/P2i-Lab/z486_MiSTer/commit/656e381d3ac002e43d586f47c000dd2b776d1434), [`cfaf7b5`](https://github.com/P2i-Lab/z486_MiSTer/commit/cfaf7b5853c366d01bac0cb820da5e28c57a549a), [`7b4907c`](https://github.com/P2i-Lab/z486_MiSTer/commit/7b4907cd5a513df5513900954c84783426cb767c). Every device of the PC takes its rate from the same constant, so timers, sound and serial port stay right.
- **Shorter paths** between the processor, its caches and the SDRAM pins, with the same timing at the pins: [`e36b96e`](https://github.com/P2i-Lab/z486_MiSTer/commit/e36b96ee9d5595b9d372be60890e4e0e9def6d75), [`52391e0`](https://github.com/P2i-Lab/z486_MiSTer/commit/52391e063ce66a3b1b147ac0db64b26d84d6fb25), [`1f76aba`](https://github.com/P2i-Lab/z486_MiSTer/commit/1f76aba88dca3630d2aa907a039b4ce6aa324d4e).
- **Shorter paths** also for the answers to the processor ([`cfaf7b5`](https://github.com/P2i-Lab/z486_MiSTer/commit/cfaf7b5853c366d01bac0cb820da5e28c57a549a)) and for the writes to the floppy controller ([`6767dca`](https://github.com/P2i-Lab/z486_MiSTer/commit/6767dca80d5fe9907a1412a81d68dcea95df745c)). No program can see the difference.
- **Less logic** for the menu, the keyboard and the FM chip, 958 logic blocks in all, with the same behaviour: [`15364b5`](https://github.com/P2i-Lab/z486_MiSTer/commit/15364b55551cfdb0f0d01ad5d59394d3a5df6587).
- A declaration moved because Quartus 17 stopped on it: [`c21983c`](https://github.com/P2i-Lab/z486_MiSTer/commit/c21983caa03ccb22ff8010ce66a12a222130aed6).

## The simulator

The whole PC runs in Verilator (`verilator/`), with the image of an ordinary DOS and Windows 3.11 disk, and the board's own SDRAM controller. We start DOS, and often Windows 3.11, on it to check a version.

- The speed settings, picture checksums, more keys: [`d5e8352`](https://github.com/P2i-Lab/z486_MiSTer/commit/d5e83524265e4a421171cf0fb7b110284457e7f5). The last text screen printed, for benchmarks: [`df5efb1`](https://github.com/P2i-Lab/z486_MiSTer/commit/df5efb114417b0c5953d4c2ee91b1fb761510096).
- The simple memory model builds again: [`001f57f`](https://github.com/P2i-Lab/z486_MiSTer/commit/001f57f5b62d4b1e8f01a9ab38d17df904994290).
- The disk image is mapped instead of read into memory: two runs of one disk share it instead of taking 2 GB each: [`7ac2e59`](https://github.com/P2i-Lab/z486_MiSTer/commit/7ac2e59369468d50c953533baa7c2e25a746ba4d).
- A floppy drive can be added to a PC restored from a saved state: [`24ca76d`](https://github.com/P2i-Lab/z486_MiSTer/commit/24ca76def72b7d43bea224573255e18722dbe92d).
- A network for the simulated network card, which sends every packet back: [`1febc2c`](https://github.com/P2i-Lab/z486_MiSTer/commit/1febc2ca91c77e89027f90bcf465734d254bc86f).
- The simulated card can use the real `netbridge` helper: two simulated PCs then play on one network: [`8085fa7`](https://github.com/P2i-Lab/z486_MiSTer/commit/8085fa719535e41a26c1761c7479ab3e6bc83cf9).
- A run that is stopped still prints the counts of its checks: [`6f9cb00`](https://github.com/P2i-Lab/z486_MiSTer/commit/6f9cb00c7fb61ea23b73adb0650e388c10f33202).

## MiSTerFS, the shared folder

This part is in other repositories. The MiSTer project accepted it on December 21, 2026:

- short names for DOS and Windows 3.11 ([Main_MiSTer 1478](https://github.com/MiSTer-devel/Main_MiSTer/pull/1478));
- long names ([Main_MiSTer 1479](https://github.com/MiSTer-devel/Main_MiSTer/pull/1479));
- hard disk writes gathered into larger ones ([Main_MiSTer 1480](https://github.com/MiSTer-devel/Main_MiSTer/pull/1480));
- the Windows 95 driver that shows the long names ([ao486_MiSTer 261](https://github.com/MiSTer-devel/ao486_MiSTer/pull/261)).

Until the next official version of the MiSTer's program, [p2i-lab.com/486](https://p2i-lab.com/486/#misterfs) gives our build and explains how to install it.

It should also work with the official z486 and ao486 cores, since nothing changes in the core itself. We have not tried it with them.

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

**December 22**

- [`d18e2c1`](https://github.com/P2i-Lab/z486_MiSTer/commit/d18e2c155d35f38613b0008ac056751cd1b7a275) Improve OPL I/O timing accuracy (by vanfanel)
- [`1f72aa8`](https://github.com/P2i-Lab/z486_MiSTer/commit/1f72aa89ae7619ebae01a6d8e02de2b77a017d15) Audio Boost: saturate instead of wrapping (by janisc)
- [`ddf9d4d`](https://github.com/P2i-Lab/z486_MiSTer/commit/ddf9d4d251f9b9d55d80e963969604f3552ce10b) vga: show the selected font block when both character map fields are equal (by janisc)
- [`0ea4889`](https://github.com/P2i-Lab/z486_MiSTer/commit/0ea48899bc45c3dbd347fc62a37b063e64e49f19) vga: apply the logical function in write mode 3 (by janisc)
- [`5c8b6e1`](https://github.com/P2i-Lab/z486_MiSTer/commit/5c8b6e12e11cee1ac11df6eba806846bae64fae2) vga: read the CRTC index register at 3B4h as well as at 3D4h (by janisc)
- [`81389e1`](https://github.com/P2i-Lab/z486_MiSTer/commit/81389e19c8c94a80ac05071b8fdc477eb1fa9602) tests: VGA3, a DOS program that shows the three VGA cases on any machine (by janisc)
- [`c714a64`](https://github.com/P2i-Lab/z486_MiSTer/commit/c714a64f114745f7862a8bcb01159fbcf4b2354d) tests: tb_vga_corner_cases, the three VGA cases at register level (by janisc)
- [`730bdbd`](https://github.com/P2i-Lab/z486_MiSTer/commit/730bdbdb6ba23dffd93e422d8b54058296f35080) vga: look up the first picture dot when blanking ends right before it (by janisc)
- [`320287b`](https://github.com/P2i-Lab/z486_MiSTer/commit/320287be1656c7df5a1e9ae0540508e2e3da4c72) tests: tb_vga_first_dot, the display window with blanking to the line end (by janisc)
- [`bb91004`](https://github.com/P2i-Lab/z486_MiSTer/commit/bb910049433d51e3faf32d69ceb103a6e9e49796) tests: FIRSTDOT, a DOS program that shows the first column in 800x600 (by janisc)
- [`9f36a22`](https://github.com/P2i-Lab/z486_MiSTer/commit/9f36a22784dd253d2907585dc37f43972b588a1a) Audio mix: remove the DC offset before Audio Boost (by janisc)
- [`d0f592e`](https://github.com/P2i-Lab/z486_MiSTer/commit/d0f592ec77bf38c28f7c13d993fb9c562a11891e) bios/rtc: add INT 1Ah PCI BIOS stub to boot0.rom for NT4 and fix RTC ce_8192hz race (by nand2mario)
- [`9b7e52b`](https://github.com/P2i-Lab/z486_MiSTer/commit/9b7e52b89a57eb721757b8c5989bbdeadc2dfd4a) menu: the settings on the status bits of the official z486 and of ao486
- [`d68e52e`](https://github.com/P2i-Lab/z486_MiSTer/commit/d68e52ee6c2d6284d3c9b7040ea4436078ff02d2) menu: our own settings above those of the NE2000 card
- [`e0b8d24`](https://github.com/P2i-Lab/z486_MiSTer/commit/e0b8d24dd7f242c38cc5bbabaa2cd3423b2302cc) network: an NE2000 card through the HPS DDR and the NetBridge helper (by James Gill)
- [`5d7d604`](https://github.com/P2i-Lab/z486_MiSTer/commit/5d7d604a564e2232eaca0e33ab4910cf311edd4f) network: the NE2000 card in our cores (OSD: Hardware, NE2000 Network)
- [`1febc2c`](https://github.com/P2i-Lab/z486_MiSTer/commit/1febc2ca91c77e89027f90bcf465734d254bc86f) sim: a network for the NE2000 card and its whole-system check
- [`6767dca`](https://github.com/P2i-Lab/z486_MiSTer/commit/6767dca80d5fe9907a1412a81d68dcea95df745c) floppy: the processor's writes from registers of their own (timing)

**December 23**

- [`4fa4da0`](https://github.com/P2i-Lab/z486_MiSTer/commit/4fa4da02075a46271a3f1ea840ed65b85ab8edc1) core: the processor is told the installed RAM's size
- [`d8535dd`](https://github.com/P2i-Lab/z486_MiSTer/commit/d8535ddc2b1c7f0cb5971692287dd721b4017a5b) system: one copy of the BIOS, the RAM's size taken at a reset
- [`15364b5`](https://github.com/P2i-Lab/z486_MiSTer/commit/15364b55551cfdb0f0d01ad5d59394d3a5df6587) Less logic for the menu, the keyboard and the FM chip; two FM corrections

**December 24**

- [`cfaf7b5`](https://github.com/P2i-Lab/z486_MiSTer/commit/cfaf7b5853c366d01bac0cb820da5e28c57a549a) A line's order for the Fast core, shorter answers, a profile at 105 MHz

**December 25**

- [`6f9cb00`](https://github.com/P2i-Lab/z486_MiSTer/commit/6f9cb00c7fb61ea23b73adb0650e388c10f33202) Simulator: a run ends with the text's final blocks, SIGTERM stops it
- [`7b4907c`](https://github.com/P2i-Lab/z486_MiSTer/commit/7b4907cd5a513df5513900954c84783426cb767c) build: a 110 MHz profile for the Fast core

**December 26**

- [`c85c7b3`](https://github.com/P2i-Lab/z486_MiSTer/commit/c85c7b392c9f1a2e82d5ee3e68e8e555c90a4063) NE2000: a choice of eight addresses in the menu
- [`a7ebe5f`](https://github.com/P2i-Lab/z486_MiSTer/commit/a7ebe5ffa86b53a88a4059633b679662d43181b5) NE2000: the card takes the address that the helper gives
- [`8085fa7`](https://github.com/P2i-Lab/z486_MiSTer/commit/8085fa719535e41a26c1761c7479ab3e6bc83cf9) Simulator: --ne2000-shm FILE, the real netbridge serves the network card

**December 27**

- [`024c9a7`](https://github.com/P2i-Lab/z486_MiSTer/commit/024c9a72b36d7f0ad4d8b479faa9b5cbe647d168) BIOS: boot0.rom waits for the disk for half a minute

**December 29**

- [`0810d11`](https://github.com/P2i-Lab/z486_MiSTer/commit/0810d11eaeb5b49f20075900f3e9534350d11b27) SVGA modes without chain-4: a word or a double word is all its bytes

**January 1**

- [`44eef64`](https://github.com/P2i-Lab/z486_MiSTer/commit/44eef643a141cee08febed4e250df055e56f2e2a) An interrupt is never lost any more at the acknowledge
- [`03fc5b9`](https://github.com/P2i-Lab/z486_MiSTer/commit/03fc5b91a001e667296122afb70b8a37c6df6425) Floppy controller: Windows formats and writes at a real drive's speed
- [`585767d`](https://github.com/P2i-Lab/z486_MiSTer/commit/585767d1666d44edca759321cb274ac78e44b9be) The SDRAM's clock leaves a bad point; the end of a reset is a timed signal
- [`52db5ef`](https://github.com/P2i-Lab/z486_MiSTer/commit/52db5eff2283beeae14350be3be482f9e08de2fe) z586: posted video writes go to the card one a clock; less space

The versions:

- z486fast23, December 18: [`9da0fe2`](https://github.com/P2i-Lab/z486_MiSTer/commit/9da0fe29eab2c710a0d7a59c506afba605058811) (tag `z486fast23-20261218`)
- z486dx2k, December 18: [`b27ad04`](https://github.com/P2i-Lab/z486_MiSTer/commit/b27ad04add38fc1c39703b1b466ddc9569f71b45) (tag `z486dx2k-20261218`)
- z486fast28, December 25: [`445fb43`](https://github.com/P2i-Lab/z486_MiSTer/commit/445fb4337b823c361a69986a6adcad69f4cb7c10) (tag `z486fast28-20261225`)
- z486dx2p, December 25: [`420e1ae`](https://github.com/P2i-Lab/z486_MiSTer/commit/420e1ae2880f39281d06c7fc0e23f9f2cbf3fee0) (tag `z486dx2p-20261225`)
- z486fast29, December 26: [`c42db5a`](https://github.com/P2i-Lab/z486_MiSTer/commit/c42db5af9f179c50fae600ba33b87251c69ab650) (tag `z486fast29-20261226`)
- z486dx2q, December 26: [`42252a6`](https://github.com/P2i-Lab/z486_MiSTer/commit/42252a6da763860bc84342512002a4e5088c238e) (tag `z486dx2q-20261226`)
- z486dx2, January 1: [`36b51fe`](https://github.com/P2i-Lab/z486_MiSTer/commit/36b51fe7ec3e51bbe16fc46410b26103ce3b60d1) (tag `z486dx2-20270101`)
- z586, January 2: [`f86d7c9`](https://github.com/P2i-Lab/z486_MiSTer/commit/f86d7c9bb4df62cf34763cb2ad7c97fca5d6b39c) (tag `z586-20270102`)
