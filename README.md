# tgradientCMD

Command-line controller for the Biometra T-Gradient thermal cycler. It replays keypad sequences through an Arduino Uno and six optocouplers, so stored cycler programs can be started and stopped by external automation without a native remote-control interface.

The interface was developed for the ToRNAdo workcell, where Agilent VWorks 13.0 invokes the controller from a Bravo liquid-handling workflow. Native external control of the T-Gradient was not functional in that installation.

## Hardware

![T-Gradient keypad injection schematic and connector photograph (adapted Figure 21)](docs/figure-21.png)

*Adapted from Figure 21 http://hdl.handle.net/20.500.11956/128315, 2021, section 3.8.1, pp. 43–44. Arduino input labels corrected to D2–D7 to match the firmware.*

The 20-key keypad is multiplexed across nine conductors (five columns and four rows). A momentary connection between the corresponding row and column simulates one physical key press. Only six keys are required to navigate, start and stop stored programs: A, B, D, up, right and down.

The injection point is the keypad connector on the left-front side of the instrument, shown by labels **9 8 7 6 5 4 3 2 1**, from left to right in that view; the contacts to their left are not used by this interface. Verify the  orientation against the actual board; do not count from the opposite end of the connector.

The implementation uses six 4N25 phototransistor optocouplers, each with its own 330 Ω series resistor. On the Arduino side, the GPIO drives the LED anode, and the cathode returns to GND through the resistor. On the cycler side, the phototransistor collector connects to the indicated column contact and its emitter to the indicated row contact. The base is left unconnected in the original schematic. There is no direct Arduino-to-cycler signal ground connection in this interface. The original keypad remains usable; the modification does not require permanently altering the cycler.

The Arduino Uno is powered and controlled over USB using its onboard CH340G USB-to-serial converter. The module is mounted in the black enclosure on the left of the cycler in the photograph.

### Keypad matrix

The numbers at the top and left of the matrix refer to the cycler connector. This is the complete matrix established experimentally in the original work; only the six bold entries need to have optocouplers installed for arbitrary protocol execution.

| Row / column | 1 | 2 | 3 | 4 | 5 |
|---|---|---|---|---|---|
| 9 | 7 | 8 | 9 | **↑** | **A** |
| 8 | 4 | 5 | 6 | **→** | **B** |
| 7 | 1 | 2 | 3 | ← | C |
| 6 | • | 0 | − | **↓** | **D** |

### Wiring and command mapping

| Key | Protocol token | Serial command | Arduino GPIO | 4N25 collector → emitter (cycler contacts) |
|---|---|---|---|---|
| A | `A` | `PUSH1` | D2 | 5 → 9 |
| B | `B` | `PUSH2` | D3 | 5 → 8 |
| D | `D` | `PUSH3` | D4 | 5 → 6 |
| Up | `8` | `PUSH4` | D5 | 4 → 9 |
| Right | `6` | `PUSH5` | D6 | 4 → 8 |
| Down | `2` | `PUSH6` | D7 | 4 → 6 |

Take proper safety precautions and disconnect mains and USB power before opening the instrument or altering its wiring. 

## Installation

1. Open `tgradient_master/tgradient_master.ino` in the Arduino IDE, select the correct Uno board and port, and upload after checking the wiring table.
2. Install AutoIt v3 on Windows. Working deployment used AutoIt 3.3.14.5.
3. Use Martin Gibson's [Serial/COM port UDF DLL](https://www.autoitscript.com/forum/topic/128546-serial-port-com-port-udf/)
   ([original download link](https://www.mosaiccgl.co.uk/AutoItDownloads/confirm.php?get=COMMGvv2.zip) no longer works, so the dll is included in the repo).
   The UDF is v2.90, which requires `commg.dll` v2.79 or later. Keep the original 32-bit `commg.dll` beside `tgradientcmd.au3` or its compiled executable and run/compile AutoIt as x86.
4. Set the Arduino COM port in `default.cfg`:

   ```ini
   [general]
   comport=7
   ```

## Running a protocol

Each protocol is a text file containing one key token per line. For example:

```text
B
6
8
D
```

Use the included `protocols/sample.txt` as a reference. The token `6` means right, not the numeric keypad key 6; `8` means up, and `2` means down. Program sequences must be prepared for the cycler's actual starting menu and saved programs.

From a Windows command prompt or VWorks external command:

```cmd
AutoIt3.exe tgradientcmd.au3 "C:\Protocols\my protocol.txt"
tgradientcmd.exe "C:\Protocols\my protocol.txt"
```

The second form assumes you compiled the script. A relative protocol path is resolved from the caller's working directory. Configuration, the COM DLL and logs are resolved relative to the script/executable. Blank lines are ignored; leading/trailing whitespace is stripped. Unknown nonblank tokens are logged and skipped. The controller preserves a 500 ms delay between processed nonblank tokens. A COM-open/send failure stops the sequence; the controller returns a nonzero exit code for setup or send failures and empty/no-valid-key protocols. A second simultaneous controller invocation is rejected within the same Windows session to avoid interleaving sequences.

Logs are written synchronously to `log/YYYYMMDD HHMMSS/YYYYMMDD HHMMSS status.log` (with a suffixed directory on a same-second collision). Logs record transmissions, not instrument state. No retry is made after a potentially ambiguous send failure, because repeating a key could select the wrong menu item.

### Serial interface

The firmware runs at 9600 baud, 8N1. The Windows script retains the original serial UDF's flow-control and RTS/DTR settings for compatibility. Commands are case-sensitive ASCII strings terminated by LF; CRLF also works. `PUSH1` through `PUSH6` each activate one GPIO HIGH for 200 ms, then release it LOW. A blank line returns `Ready.`. Successful pulses return `Button N pushed.`. Other or oversized commands are rejected without asserting a keypad output. All six outputs initialize LOW and only one is asserted at a time. With the existing 500 ms host pacing, blocking for the 200 ms pulse is intentional; this is not a high-rate command queue.

## Validation and limitations

A 72-hour historical stress test with hourly start/stop and plate transfers monitored by a camera image detection of the cycler display showed no missed attempts. No observable control errors were reported in that test. 

The keypad interface is open loop: the Arduino can acknowledge that it produced a pulse, but neither the Arduino nor the host can determine whether the T-Gradient accepted that press or entered the intended screen. A startup response is logged when available, but is not a condition for sending (a reconnect may not reset the Uno). The host does not wait for a per-key acknowledgement and does not retry. Always establish the expected starting screen and validate the entire sequence on the instrument before unattended automation. 

## Reference

Robin Kryštůfek (2021). *Development of instrumentation and high-throughput screening methods for peptide ligand discovery and validation* / *Vývoj instrumentace a metod s vysokou propustností pro hledání a validaci peptidových ligandů*. Diploma thesis, Faculty of Science, Charles University, Prague. Section 3.8.1, pp. 43–44, Figure 21, http://hdl.handle.net/20.500.11956/128315.
