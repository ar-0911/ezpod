# ezpod design

The original screen designs ezpod was built from. They are drawn at the Galaxy F41's landscape viewport, 892 × 412 CSS px (exported here at 2×). They use sample data. The shipped UI was later decluttered; see `docs/screens/` for the real app.

| Screen | |
| --- | --- |
| Home | ![Home](home.png) |
| Media | ![Media](media.png) |
| Processes | ![Processes](processes.png) |
| System | ![System](system.png) |
| Dev | ![Dev](dev.png) |
| Meeting (opens when a call starts) | ![Meeting](meeting.png) |
| Ambient (idle) | ![Ambient](ambient.png) |

## Design language

- macOS-style dark widgets on true black (#000, kind to AMOLED).
- Cards #1C1C1E, 1 px rgba(255,255,255,0.07) border, 22 px radius.
- Text #F5F5F7, secondary #AEAEB2 / #8E8E93.
- One accent, macOS blue #0A84FF. Red #FF453A only for quit, force quit, leave and on-air.
- Inter as the SF Pro stand-in, tabular numbers, touch targets of 44 px or more.

`source/` holds each screen as a standalone HTML file; open one in a browser at 892 × 412 to see it live.
