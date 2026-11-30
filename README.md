# GCProbe

A windowed macOS inspector for the **GameController framework**: it shows exactly
what macOS reports for every connected controller — identity, product category,
dpad, sticks, face buttons — with a live event log.

Built for diagnosing dead or partial controller input on macOS. Written in one
afternoon while hunting down why a controller's stick was completely dead in a
game (spoiler: the controller was booting in the wrong emulation mode — see
*Diagnosis patterns* below).

![what it looks like](docs/screenshot.png)

## Build & run

```bash
./build.sh
open build/GCProbe.app
```

That's it — no dependencies beyond Xcode CLT (`swiftc`). macOS 12+.

## Why a signed .app? (the permission traps)

If you try to write this probe yourself, three traps will eat your afternoon.
They cost mine, so here they are:

1. **Unsigned `swift` scripts see ZERO controllers.** No error, no permission
   prompt — `GCController.controllers()` just returns `[]`. This is not evidence
   the system can't see the pad. A properly bundled **ad-hoc-signed .app** sees
   controllers with no permission prompt at all.

2. **Raw `IOHIDManager` probes get zero input reports** for Bluetooth HID
   gamepads unless the user grants Input Monitoring permission in System
   Settings. The GameController framework path doesn't need it.

3. **Chrome's Gamepad API** (hardwaretester.com et al.) also needs Input
   Monitoring for Chrome — "nothing detected" in the browser is inconclusive.

Rule: don't conclude anything from a probe until you've proven the probe itself
can see.

## What the window shows

- **Top line**: controller count + log path
- **Per-pad line**: vendor name, `productCategory` (this is the interesting one),
  live dpad buttons (■ = pressed), dpad x/y, both sticks, face buttons
- **Log area**: every input event as it happens — dpad transitions, stick
  movement, button presses, connect/disconnect events
- **Full log** written continuously to `~/Library/Logs/GCProbe.log` — transient
  events (like a mode switch) are captured even if you blink

## Diagnosis patterns (why this tool exists)

The input path on macOS is:

```
hardware → Bluetooth HID → gamecontrollerd (GameController framework) →
game runtime/library → game logic
```

Input can die at any layer, and each layer fails differently. GCProbe measures
at the **GameController framework** layer — above HID, below the game.

### The emulation-mode pattern

Clone and third-party controllers ship with multi-mode firmware: the same
physical pad can present as DualShock 4, Switch Pro, XInput, or generic HID
depending on a mode chosen at power-on. macOS decodes whatever mode the pad
presents — and if the clone's emulation is imperfect, some inputs never arrive.

**Signature**: `productCategory` disagrees with what the pad physically is
(e.g. a PS4-shaped pad reported as `Switch Pro Controller`, firmware `0.0.1`),
dpad works, stick is 100% dead — zero events, not even noise.

**Fix**: mode-switch chord at power-on. Varies by clone family; for DS4 clones
try holding **PS+× (cross)** or **SHARE+OPTIONS** while powering on. Watch
GCProbe: the category flips and stick events start flowing.

**Note**: a pad working on Windows (or via CrossOver) does NOT contradict this —
Wine reads HID directly, bypassing macOS's decoder entirely. Working-on-Windows
proves the hardware is fine; it says nothing about what macOS will decode.

### The GameMaker axis bug

GameMaker runtime `2024.14.2.255` reports stick axes unsigned 0–1 centered at
0.5 instead of signed ±1 ([YoYoGames/GameMaker-Bugs#13286](https://github.com/YoYoGames/GameMaker-Bugs/issues/13286)).
Fixed in `.256+`. If your game's directions die in weird edge-triggered ways
(including for keyboard input feeding the same counters), GCProbe will show the
stick fine — the corruption is downstream, in the runtime. Upgrade the runtime.

### Noise, not signal

- `ioreg` showing `GameControllerSupportedHIDDevice = No` on your pad is normal
  for Bluetooth HID devices. Not evidence of anything.

## FAQ

**Does it need Input Monitoring permission?**
No — that's the point of the GameController-framework route.

**Does it see Xbox controllers / 8BitDo / Joy-Cons?**
Whatever the GameController framework sees, GCProbe shows. If a controller
doesn't appear at all, macOS itself doesn't recognize it — no probe can fix that.

**Keyboard/mouse?**
No — this is controller-only by design.

## License

MIT — see [LICENSE](LICENSE).
