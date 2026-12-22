# PulseBand: PRD

## One-liner
A DIY fitness band and companion app: an ESP32 wearable prototype that measures
heart rate and steps, a Flutter app that pairs, syncs and updates it over BLE,
and a small Go backend for history.

## Problem
Device + app roles want proof that you can own the link between hardware and a
mobile app: BLE, background sync, firmware updates, native platform code. Most
mobile engineers have never shipped that chain. This project is that proof.

## Goals
- G1: Live heart rate and step count from the band to the app over BLE.
- G2: Band buffers data while disconnected; app syncs it reliably on reconnect.
- G3: Sync continues with the app in the background on Android and iOS.
- G4: Firmware can be updated from the app over BLE.
- G5: History is stored in a backend and shown in dashboards.

## Non-goals
- Not a medical device; readings are approximate.
- No custom PCB or enclosure (breadboard prototype is fine).
- No multi-user social features.
- No SpO2, sleep staging or GPS in v1.

## Users
- You (dogfooding and demo).
- Interviewers for wearable / IoT / device-app roles.

## User stories
1. As a user, I pair my band from the app in under 30 seconds.
2. As a user, I see my live heart rate while the app is open.
3. As a user, when I open the app after hours away, my missed data appears.
4. As a user, I see daily steps and heart-rate trends for the past week.
5. As a user, I can update my band's firmware from the app and see progress.
6. As a user, I see the band's battery level and connection state.

## Functional requirements
| ID  | Requirement | Priority |
|-----|-------------|----------|
| F1  | Firmware reads heart rate (MAX30102) and steps (MPU6050) | Must |
| F2  | BLE GATT server: standard Heart Rate + Battery services, custom sync service | Must |
| F3  | App: scan, pair, bond, auto-reconnect | Must |
| F4  | App: live heart-rate screen | Must |
| F5  | Firmware ring buffer of 1-minute samples; app pulls records since last sync | Must |
| F6  | Android foreground service (Kotlin) keeps BLE sync alive in background | Must |
| F7  | iOS background BLE with state restoration (Swift) | Should |
| F8  | OTA firmware update over BLE with progress, checksum and rollback | Should |
| F9  | Local storage on phone (offline-first), upload to backend when online | Must |
| F10 | Go backend: auth, batch sample ingest, daily summaries | Must |
| F11 | Dashboards: today, 7-day heart rate and steps | Must |
| F12 | MQTT ingest path in addition to REST | Could |

## Non-functional requirements
- Sync is idempotent: re-sending the same samples never duplicates data.
- No data loss across disconnects up to 24 hours (buffer sized accordingly).
- OTA never bricks the device: dual partitions, verify before switching.
- BLE link is bonded/encrypted; backend API requires a token.

## Success metrics
- 24-hour wear test: data continuous after sync, no gaps beyond buffer limits.
- OTA succeeds 10 times in a row, and an interrupted OTA recovers to the old firmware.
- Background sync works with the phone locked for 1 hour (Android).
- 2-minute demo video showing pairing, live HR, background sync, OTA, dashboard.

## Risks
| Risk | Mitigation |
|------|------------|
| Heart-rate signal is noisy on a breadboard | Use a known library algorithm, average over windows, be honest about accuracy |
| iOS background BLE is restrictive | Ship Android background first; iOS state restoration as phase 2 |
| OTA over BLE is slow and fragile | Chunked transfer with acks, resume from offset, CRC per chunk + full-image hash |
| Scope creep | Phases below; each phase is demoable on its own |

## Phases
1. **Bench**: firmware reads sensors, prints over serial.
2. **Live**: BLE GATT + Flutter live heart rate.
3. **Sync**: buffer, sync protocol, local DB, dashboards.
4. **Background**: Kotlin foreground service, then Swift background mode.
5. **OTA**: firmware update from the app.
6. **Cloud**: Go backend, upload, history across reinstalls.

## Deliverables
- Firmware, Flutter app, Go backend in one monorepo
- Wiring diagram + parts list
- BLE protocol spec
- Demo video
