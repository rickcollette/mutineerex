# eX/MODEM in Altirra

Runs the eX/MODEM Pico W firmware (`pico-w-rmodem`, unmodified `main.c` and
`core.c`) on Windows and attaches it to Altirra's SIO port as a custom device,
wired as on the real board: TX to DATA IN, RX from DATA OUT, MOTOR in,
DCD to PROCEED, DSR to INTERRUPT. Use it with the `RVRFULL` R: handler at 19200,
as on the real R-Verter/BOB-Verter.

Altirra's own modem device emulates an 850 on SIO, so it cannot test the
R-Verter path. This device can: answer, carrier sampling, hang-up and XMODEM all
run through the real firmware.

## Build

```powershell
python tools\exmodem_altirra\build.py      # needs gcc (Strawberry/MinGW-w64)
python tools\exmodem_altirra\fake_altirra_test.py   # protocol check, no Altirra
```

The firmware is read from `$EXMODEM_FIRMWARE` or the `pico-w-rmodem` checkout in
Downloads (`--firmware DIR` overrides). Output: `build\exmodem\exmodem-altirra.exe`
and `build\exmodem\exmodem.atdevice`.

## Use it by hand

1. Start the modem first: `build\exmodem\exmodem-altirra.exe -v`
   (`-v` logs MOTOR edges and every byte; `--flash FILE` keeps settings, as the
   Pico's flash does; the first run saves Wi-Fi "ALTIRRA" at 19200).
2. In Altirra: System > Configure System > Peripherals > Devices > Add >
   Custom device, and select `build\exmodem\exmodem.atdevice`.
3. Boot the BBS with `RVRFULL` (R: driver 2).
4. Call it: `telnet localhost 6400`. Outgoing `ATDT host:port` also works.

Not emulated: the web page, No-IP DDNS, OTA and the setup access point (their
AT commands still answer). `AT$RESTART` restarts the host process; reload the
device in Altirra afterwards.

## Automated call test

```powershell
$env:MUTINEER_TRANSPORT = "exmodem"; python tools\sdx_telnet_test.py
```

Answers a call, registers, uses the menus, mail and files, downloads and
uploads with XMODEM-CRC, then drops the line and calls again
(`MUTINEER_RECALL=0` skips that). `MUTINEER_DROP_IN_UPLOAD=1` drops the line
while an upload waits for the caller instead. `MUTINEER_EXMODEM_DEAF=20` keeps
the modem silent for 20 s after MOTOR first rises (`--deaf-secs`), like a Pico
still booting, so WFC has to retry the modem. The modem's log is
`tmp\mutinrex-sdx-telnet-test\exmodem.log`.

## Why the script gates PROCEED and INTERRUPT

The firmware follows MOTOR from an edge interrupt within microseconds, and
RVRFULL samples the CA1/CB1 latches about 0.7 ms after raising MOTOR. A round
trip to the host process takes longer, so the host sends the firmware's
DCD/DSR wishes and `exmodem.atdevice` applies the MOTOR gate at the emulated
instant of each edge. Without that, RVRFULL reads "no carrier" right after
CONNECT.
