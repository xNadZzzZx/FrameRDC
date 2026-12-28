# Architecture and acceptance criteria

## Two independent coordinate spaces
- RDP mode: negotiate one session with three adjacent logical client monitor rectangles. Windows may change the session's resolution and lock the physical console; it is not a copy of the active physical outputs. Keep monitor IDs and pixel bounds stable while arranging the VR panels.
- Existing physical desktop mirror (later): optional authenticated host companion capturing each actual Windows display separately via Desktop Duplication / Windows Graphics Capture; investigate a Linux equivalent using PipeWire with user consent. Do not equate this mode to RDP.
- XR mode: one texture surface per monitor, independent position, rotation, width, distance; placement changes only visual geometry. A controller ray or mouse hit maps the local UV coordinate to the corresponding remote pixel rectangle. Use a single input focus and release keys/buttons on disconnect.

## Milestones
1. OpenXR spatial layout prototype (placeholder panels, keyboard, three screens, independent transforms and saved layout).
2. Native FreeRDP 3 integration via GDExtension, certificate validation, secure credential entry, one-display framebuffer; validate ARM64 ABI and headless update loop.
3. Three-display RDP session, separate texture crops, correct negative monitor coordinates and mouse mapping, clipboard and audio.
4. Controller rays, grab/rotate/resize, keyboard and mouse focus, saved profiles, performance tuning on real Steam Frame.
5. Linux XRDP and VNC interoperability; optional active physical-desktop streaming (separate encrypted host service).
6. ARM64 release packaging, device test and installation guidance. No credentials, real hostnames, addresses or private config in the public repository.

## First device acceptance
- Verify actual executable ELF AArch64 and headset launch.
- Test desktop fallback and XR without a host.
- Position each of three panels separately; edit one without changing the others.
- Save/restart and verify layout restoration.
- Later: connect to Windows 11 Pro, verify three discrete remote displays in Windows display settings, drag windows across all three, and position panels without triggering Windows display changes.
- Reject invalid certificates, never expose RDP to the public internet, and test reconnect across VPN.
