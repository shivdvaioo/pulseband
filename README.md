# PulseBand

A fitness band built from an ESP32, with a Flutter app that shows the heart rate
live and collects what the band recorded while the phone was away.

> **Status:** early. The app runs with a simulated band. The firmware, the real
> Bluetooth connection and the backend do not exist yet.

## What works

- Live heart rate, battery level and a chart of the last minute
- Sync that continues after lost packets, never stores a record twice and only
  lets the band forget what the phone has stored
- A simulated band that sends the same bytes a real one will, and can lose packets
  on purpose

Synced records are kept in memory for now, so they are gone when the app closes.

## Try it

```
cd app
flutter run
```

## Read more

- [Bluetooth protocol](docs/protocol.md)
- [Plan](docs/PRD.md) and [architecture](docs/ARCHITECTURE.md)

This is not a medical device.

[MIT license](LICENSE)
