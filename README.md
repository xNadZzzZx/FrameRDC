# FrameRDC

A VR-first remote desktop workspace for ARM64 SteamOS and Steam Frame. The goal is to work on independently positioned virtual monitors connected to Windows and Linux.

**Current status: experimental alpha.** Alpha 2's native OpenXR three-monitor display was confirmed on a Steam Frame headset. Alpha 3 adds an encrypted, read-only Windows physical-screen preview and an ARM64 client; both build in CI but live streaming has not yet been validated on the headset. See [Alpha 3 installation and pairing](docs/ALPHA3-INSTALL.txt). Real RDP/VNC connections, remote input and Linux hosting remain future milestones.

## Planned experience
- One Windows RDP session with three distinct monitors.
- Independently move, resize and rotate virtual monitors, with saved workspace layouts.
- Bluetooth keyboard and mouse; controller pointing and grabbing.
- Linux connections via XRDP or VNC.
- Optional physical-screen mirroring mode that does not lock or replace the active host desktop.
- LAN and existing private VPN connections. No public RDP port exposure.

RDP virtual displays are distinct from capturing the physical host monitors. RDP requests a client-side display topology and may lock the Windows console. Physical mirroring requires a different, consent-based streaming backend.

## Try the layout prototype on a development machine
Open `project.godot` with Godot 4.3 or later and run the main scene. The Mobile Vulkan renderer is selected; an available OpenXR runtime can supply headset tracking. Without OpenXR this opens a desktop preview.

| Key | Action |
|---|---|
| 1 / 2 / 3 | Select a monitor |
| Arrow keys | Move selected monitor |
| Page Up / Page Down | Change distance |
| Q / E | Rotate |
| + / - | Resize |
| S | Save local layout |
| R | Reset layout (S to persist) |

Without a paired Windows host, the panels are explicitly labeled as disconnected. The default preview is a mixed-resolution preset: two 3840 × 2160 (16:9) displays flanking one 7680 × 2160 (32:9) dual-UHD display. These are geometry labels only, not negotiated remote resolutions. Actual full-resolution transport, aggregate pixel limits and device performance remain to be tested. The user can change panel placement without changing remote pixel dimensions once a transport is implemented.

## Steam Frame
Valve documents native Linux ARM64/OpenXR export with Godot. ARM64 export and headless startup are checked in CI. Alpha 2's placeholder visuals were verified on-device; Alpha 3's live transport remains experimental.

- [Valve Steam Frame documentation](https://partner.steamgames.com/doc/steamhardware/steamframe)
- [FreeRDP](https://github.com/FreeRDP/FreeRDP)
- [Architecture and test milestones](docs/architecture.md)

Public source; a project license has not yet been selected. Never commit passwords, real machine addresses, logs, or personal connection profiles.
