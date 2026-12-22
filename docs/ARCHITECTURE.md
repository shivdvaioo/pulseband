# PulseBand: Architecture

## System overview

```
+------------------+      BLE GATT       +---------------------------+     HTTPS     +------------------+
|  Band (ESP32)    | <-----------------> |  Flutter app              | <-----------> |  Go backend      |
|  MAX30102 (HR)   |   notify / write    |  Dart UI + state (BLoC)   |   REST/JSON   |  REST API        |
|  MPU6050 (steps) |                     |  BLE layer                |               |  PostgreSQL      |
|  ring buffer     |                     |  local DB (offline-first) |               |  daily summaries |
|  OTA partitions  |                     |  Kotlin fg service        |               +------------------+
+------------------+                     |  Swift background BLE     |
                                         +---------------------------+
```

## Monorepo layout

```
pulseband/
  firmware/        ESP32 (Arduino or ESP-IDF, NimBLE)
  app/             Flutter
    android/       Kotlin foreground service + channel
    ios/           Swift CoreBluetooth restoration + channel
  backend/         Go
  docs/            protocol.md, wiring.md
```

## 1. Firmware (ESP32)

**Hardware**
| Part | Bus | Pins (typical) |
|------|-----|----------------|
| MAX30102 | I2C | SDA 21, SCL 22 |
| MPU6050 | I2C (shared) | SDA 21, SCL 22 |
| Battery sense (optional) | ADC | GPIO 34 via divider |

**Tasks**
- Sensor task: sample MAX30102, compute BPM over a rolling window; read MPU6050, run peak-detection step counter.
- Aggregator: every 60 s, write `{timestamp, avg_bpm, steps}` to a ring buffer in flash/NVS (1440 records = 24 h).
- BLE task: GATT server (NimBLE stack is lighter than Bluedroid).
- OTA task: receives image into the inactive OTA partition.

**Time**: the band has no RTC battery. The app writes current epoch time on every connect; records before first sync use a boot-relative counter the app converts.

## 2. BLE protocol

**Standard services**
| Service | UUID | Characteristic | Use |
|---------|------|----------------|-----|
| Heart Rate | 0x180D | 0x2A37 Measurement (notify) | live BPM |
| Battery | 0x180F | 0x2A19 Level (read/notify) | battery % |
| Device Information | 0x180A | firmware revision 0x2A26 | version check for OTA |

**Custom sync service** (generate your own 128-bit UUIDs)
| Characteristic | Props | Payload |
|----------------|-------|---------|
| Time | write | u32 epoch seconds |
| Sync Control | write | `0x01 | since_seq:u32` request records after seq; `0x02 | up_to_seq:u32` ack/delete |
| Sync Data | notify | repeated `seq:u32 | ts:u32 | bpm:u8 | steps:u16` packed to MTU |
| Status | read/notify | last_seq, buffer_used, flags |

Sync is pull-based and idempotent: the app asks for records after the last
sequence number it stored, writes them to its DB keyed by `(device_id, seq)`,
then acks. Lost notifications just mean the next request repeats them.

**Custom OTA service**
| Characteristic | Props | Payload |
|----------------|-------|---------|
| OTA Control | write/indicate | `BEGIN size:u32 sha256[32]`, `END`, `ABORT`; indicates status + next expected offset |
| OTA Data | write without response | `offset:u32 | chunk` |

Flow: negotiate high MTU and fast connection interval -> BEGIN -> stream chunks,
band acks every N chunks with its offset (resume point) -> END -> band verifies
SHA-256, sets boot partition, reboots -> new firmware marks itself valid after a
successful BLE connection, otherwise the bootloader rolls back.

Security: require bonding (LE Secure Connections) before sync/OTA
characteristics are accessible. Stretch: sign firmware images and verify on device.

## 3. Flutter app

```
lib/
  core/            di, routing, theme
  ble/
    ble_client.dart        wraps flutter_blue_plus: scan, connect, MTU, bond
    heart_rate_parser.dart parses 0x2A37 flags/uint8/uint16
    sync_engine.dart       since_seq loop, ack, retries
    ota_engine.dart        chunking, progress, resume
  data/
    local/                 drift or isar: samples(device_id, seq, ts, bpm, steps, uploaded)
    remote/                dio client for backend
    repository.dart
  features/
    pairing/  live/  dashboard/  device/ (battery, firmware, OTA)
  background/
    background_channel.dart  MethodChannel + EventChannel to native
```

State management: BLoC per feature. Connection state is one stream that all
features observe.

**Offline-first**: BLE sync writes to the local DB; an uploader pushes rows with
`uploaded = false` to the backend in batches and marks them done.

## 4. Native platform code

**Android (Kotlin)**
- `PulseSyncService`: foreground service, type `connectedDevice`, persistent notification.
- Holds the `BluetoothGatt` connection with `autoConnect = true`, runs periodic sync, writes samples to the same DB (or hands them to Dart via a headless isolate / EventChannel).
- Permissions: `BLUETOOTH_SCAN`, `BLUETOOTH_CONNECT`, `FOREGROUND_SERVICE_CONNECTED_DEVICE`, `POST_NOTIFICATIONS`.
- `BootReceiver` to restart after reboot (optional).

**iOS (Swift)**
- `UIBackgroundModes: bluetooth-central`.
- `CBCentralManager` created with a restore identifier; implement `willRestoreState` to reattach to the peripheral after the system relaunches the app.
- Background work is event-driven (notifications from the band wake the app), so the band should notify when new data is available.

**Channel design**
- `MethodChannel("pulseband/background")`: `startService`, `stopService`, `getState`.
- `EventChannel("pulseband/background/events")`: connection state, sync progress.

Decision to make early: either native owns the BLE connection in background and
Flutter owns it in foreground (handover needed), or native owns it always and
Dart is a client. The second is cleaner; document why you chose it.

## 5. Go backend

```
backend/
  cmd/api/main.go
  internal/
    http/        chi router, handlers, middleware (auth, logging)
    store/       pgx queries
    summary/     daily aggregation
  migrations/
  docker-compose.yml    api + postgres
```

**API**
| Method | Path | Purpose |
|--------|------|---------|
| POST | `/v1/auth/login` | returns JWT |
| POST | `/v1/devices` | register a band |
| POST | `/v1/samples:batch` | ingest up to 1000 samples |
| GET | `/v1/summary/daily?from=&to=` | steps, avg/min/max bpm per day |
| GET | `/v1/samples?from=&to=` | raw series for charts |
| GET | `/v1/firmware/latest` | version + download URL + sha256 |

**Schema**
```sql
users(id, email, password_hash, created_at)
devices(id, user_id, name, firmware_version, created_at)
samples(device_id, seq, ts, bpm, steps, PRIMARY KEY (device_id, seq))
```
Batch insert uses `ON CONFLICT (device_id, seq) DO NOTHING`, which makes uploads
idempotent end to end.

Stretch: MQTT ingest (Mosquitto + a Go subscriber) to show an IoT-style path.

## Data flow: one sample
1. Band aggregates a minute -> ring buffer (seq 4812).
2. App connects -> writes time -> requests `since_seq = 4811`.
3. Band notifies record 4812 -> app stores locally -> acks 4812.
4. Uploader posts batch -> backend upserts -> app marks uploaded.
5. Dashboard reads local DB first, refreshes summaries from backend.

## Test plan
- Firmware: unit-test the step and packing logic on host; serial logs for sensor sanity.
- Protocol: Dart unit tests for the heart-rate parser, sync packing and OTA chunking using a fake BLE transport.
- App: integration tests against a mock band (a second ESP32 or a fake implementing the same interface).
- Backend: Go table tests for handlers; ingest idempotency test (same batch twice -> same row count).
- Field: 24-hour wear test; OTA interrupted at 50% -> resume; OTA with corrupted image -> rejected.

## Build steps
1. Wire sensors, read values over serial.
2. GATT server with Heart Rate service; verify with a generic BLE scanner app.
3. Flutter scan/connect/live HR.
4. Ring buffer + sync service + `sync_engine` + local DB.
5. Dashboards.
6. Kotlin foreground service.
7. OTA service + `ota_engine`.
8. Go backend + uploader.
9. Swift background restoration.
10. Docs, wiring diagram, demo video.

## Verify before relying on
Android foreground-service types and Bluetooth permissions change between OS
versions, and BLE library APIs change between releases. Check the current
Android docs and the flutter_blue_plus and NimBLE docs when you start each step.
