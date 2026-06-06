# Hardware

See [bom.md](bom.md) for the full parts list. I'm still trying out different parts so feel free to try your own.

---

## Power

The printer and Pi are both powered from a USB-C power bank via a **PD trigger** that negotiates a fixed voltage (9V). The output feeds into a **buck down converter** set to 5V, which powers the Pi. The printer is wired to the 9v.

```
Power Bank (USB-C PD)
    └── PD Trigger (locks voltage at 9V)
            ├── Buck Converter (steps down to 5V)
            │       └── Raspberry Pi Zero W2 (5V via GPIO pins 2 & 6)
            └── Thermal Printer (9V direct via power terminals)
```

The printer draws a significant current spike when printing — make sure your PD trigger and power bank can handle it.

---

## Thermal Printer

The printer connects to the Pi via USB (Mini USB → Micro USB). USB is much faster than serial — serial tops out at 9600 baud. The printer shows up as `/dev/usb/lp0`.

---

## GPIO Wiring

> **Legacy / not required.** WiFi vs. hotspot mode is now chosen automatically in
> software (see [deploy.md → Network Modes](deploy.md#network-modes)). The GPIO14
> switch and GPIO15 LED are no longer used and don't need to be wired — `app/netswitch.py`
> no longer reads GPIO.

Earlier builds used a 2-state switch on GPIO14 (with a GPIO15 status LED) to pick the
network mode at boot. That's been replaced by the software selector + watchdog.

---

## Schematic

> TODO — a wiring schematic will be added here at some point.
