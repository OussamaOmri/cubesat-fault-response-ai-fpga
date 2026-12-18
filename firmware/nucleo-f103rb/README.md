# Firmware for the NUCLEO-F103RB

Plain C with register writes, no HAL. Built with the arm-none-eabi-gcc that comes with STM32CubeIDE; flashed with STM32CubeProgrammer over the on-board ST-Link. The board's USB serial port (USART2, pins PA2 and PA3) is the link to the PC.

| folder | what it does |
|---|---|
| `blink/` | step 1: blink LED LD2 |
| `echo/` | step 2: clock to 72 MHz, serial port, echo every byte; test `pc/echo_test.py` |
| `frames/` | step 3: receive 8-byte frames, check the CRC with the brain's `frame.c`, answer with a STATUS frame; test `pc/frame_test.py` |
| `brain/` | steps 4 to 6: the brain on the chip. The PC sends a telemetry segment, the board answers with the ASSESS frame, the score, the 14 features and the cycle counts; test `pc/segments_test.py` |

```
powershell -File build.ps1 blink                  # or echo; use -Extra ../../brain/frame.c for frames; -Brain for brain
powershell -File flash.ps1 blink
powershell -File erase.ps1                        # wipe the flash
```
`link.ld` and `startup.c` are the memory map and start-up code shared by all steps. Results of the full brain test: [docs/hardware-results.md](../../docs/hardware-results.md).
