<div align="center">

# PulseBand

**A fitness band you can build yourself, and an app that catches up after hours apart.**<br>
ESP32 band, Flutter app, open Bluetooth protocol.

[![CI](https://github.com/shivdvaioo/pulseband/actions/workflows/ci.yml/badge.svg?event=push)](https://github.com/shivdvaioo/pulseband/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Status: early](https://img.shields.io/badge/status-early-orange.svg)

[Why](#why-it-exists) · [Status](#what-works-today) · [Try it](#try-it-without-a-band) · [How sync works](#how-sync-works) · [Hardware](#the-band) · [Protocol](docs/protocol.md)

</div>

<p align="center">
  <img src="docs/images/live-light.png" width="260" alt="Live screen: heart rate, a chart of the last minute and the state of the sync">
  &nbsp;&nbsp;
  <img src="docs/images/live-dark.png" width="260" alt="The same screen in dark mode">
</p>
<p align="center"><sub>The app on an iPhone simulator. The readings come from the simulated band.</sub></p>

> **Status: early.** The app works with a simulated band. The firmware, the real
> Bluetooth connection and the backend do not exist yet.

## Why it exists

Showing a heart rate on a screen is easy. The hard part of a wearable is everything
around it: the phone is in another room, the connection drops halfway, the app gets
closed, the band restarts and forgets what time it is. Then a day has a hole in it,
or the same steps are counted twice.

PulseBand is built around those moments:

| What goes wrong | What PulseBand does |
|---|---|
| **The phone is away for hours** | The band records every minute, and the app fetches what it missed |
| **Packets get lost** | The app notices the gap and asks again from there |
| **The connection dies halfway** | What arrived is kept, and the next sync continues from that point |
| **The same data arrives twice** | Every record has a number, so it is stored only once |
| **The app fails before saving** | The band keeps its records until the app confirms them. Only a full memory drops the oldest |
| **The band's memory is erased** | A new log number keeps new records apart from old ones |
| **The band does not know the time** | The app sets it, and the band corrects the minutes since it was switched on |

The app's side of this works today, against a simulated band. The band's side is
specified in the [protocol](docs/protocol.md) and comes with the firmware.

## What works today

| Part | State |
|---|---|
| Live heart rate, battery and a chart of the last minute | Works |
| Sync protocol and sync engine | Works |
| Simulated band, which can lose packets on purpose | Works |
| Keeping the data after the app closes | Next |
| Daily steps and 7-day charts | Next |
| Go backend for the history | Planned |
| Real Bluetooth connection, also in the background | Planned |
| Firmware for the ESP32 | Planned |
| Firmware updates from the app | Planned |

## Try it without a band

You need [Flutter](https://docs.flutter.dev/get-started/install) and a phone,
emulator or simulator.

```sh
git clone https://github.com/shivdvaioo/pulseband
cd pulseband/app
flutter run
```

The app starts with a simulated band that was "worn" for three hours without the
phone. You see its heart rate live, and the 180 missed minutes arrive.

## How sync works

```mermaid
sequenceDiagram
    participant App
    participant Band
    App->>Band: The time is now
    Band-->>App: I have records 100 to 129
    App->>Band: Send from 100
    Band-->>App: 100 to 121
    Band--xApp: 122 to 129 (lost)
    Band-->>App: End, next is 130
    Note over App: Expected 122, so store<br>100 to 121 and ask again
    App->>Band: Send from 122
    Band-->>App: 122 to 129
    Band-->>App: End, next is 130
    Note over App: Everything is stored
    App->>Band: Stored up to 130
    Note over Band: May forget them now
```

One record is 11 bytes and covers a minute: number, time, average heart rate and
steps. A whole day is under 16 KB. The [protocol](docs/protocol.md) describes every
byte, so you can also write your own band or your own app for it.

## How it fits together

```mermaid
flowchart LR
    B["Band<br>ESP32 and sensors"] <-->|Bluetooth| A["App<br>Flutter"]
    S["Simulated band"] <-->|same bytes| A
    A <-->|HTTPS| G["Backend<br>Go and PostgreSQL"]
    classDef planned stroke-dasharray: 5 5
    class B,G planned
```

Dashed parts are planned. The app only sees a small
[`Band`](app/lib/band/band.dart) interface that moves bytes. The simulated band
implements it now and the real one will later, so both use the same code for
everything else.

<details>
<summary><b>Where to find what</b></summary>

| File | Content |
|---|---|
| [`protocol.dart`](app/lib/band/protocol.dart) | Reads and writes the bytes |
| [`sync_engine.dart`](app/lib/band/sync_engine.dart) | Fetches, stores, asks again and confirms |
| [`sample_store.dart`](app/lib/band/sample_store.dart) | Where records are kept, in memory for now |
| [`simulated_band.dart`](app/lib/band/simulated_band.dart) | The band you can use without hardware |
| [`live/`](app/lib/live) | The live screen |
| [`docs/`](docs) | [Protocol](docs/protocol.md), [plan](docs/PRD.md) and [architecture](docs/ARCHITECTURE.md) |

</details>

## The band

The firmware is not written yet. This is the planned hardware, on a breadboard:

| Part | For |
|---|---|
| ESP32 board | Bluetooth and memory |
| MAX30102 | Heart rate |
| MPU6050 | Steps |

## How it is tested

Every push runs these in CI:

- A whole day of records arrives complete and in order
- Records and end messages get lost, and nothing is missing afterwards
- The band goes silent halfway: what arrived stays, and nothing is deleted
- An erased band is not mistaken for the old one
- Damaged bytes are refused
- The live screen shows the readings, and offers to try again when a sync fails

## Not a medical device

PulseBand is a hobby project. Do not use its readings for decisions about your health.

## License

[MIT](LICENSE)
