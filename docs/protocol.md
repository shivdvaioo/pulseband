# Bluetooth protocol, version 1

All numbers are little endian. The band also offers the standard Heart Rate
(0x180D), Battery (0x180F) and Device Information (0x180A) services.

## Sync service

| Characteristic | Access | Content |
|---|---|---|
| Time | write | `time u32`: seconds since 1970, UTC |
| Status | read, notify | `version u8, log_id u32, oldest_seq u32, next_seq u32, flags u8` |
| Control | write | `0x01, from_seq u32`: send every record from here |
| | | `0x02, up_to_seq u32`: the app has stored everything before this |
| Data | notify | `0x01`, then records |
| | | `0x02, next_seq u32`: all records before `next_seq` were sent |

A record is 11 bytes and covers one minute:

| Field | Type | |
|---|---|---|
| seq | u32 | Counts up by one for every record |
| time | u32 | Start of the minute, or 0 if the band never learned the time |
| bpm | u8 | Average heart rate, or 0 if there was no reading |
| steps | u16 | Steps in this minute |

Flags: bit 0 is set when the band knows the time.

## Rules

1. The app stores records under `(device, log_id, seq)`, so a record that arrives
   twice changes nothing.
2. `log_id` is a random number the band picks when its memory is empty. Without it
   a band that was erased would start again at seq 0, and the app would mistake
   its new records for old ones.
3. Records arrive without gaps. After a gap the app stores what came before it and
   asks again from there.
4. The app confirms with `0x02` only after the records are safely stored. Until
   then the band keeps them, unless its memory is full. Then the oldest go first
   and `oldest_seq` rises.
5. The band has no clock battery. When the app writes the time, the band corrects
   the records made since it was switched on. Older ones keep time 0.

## Example

```
app  -> Time     now
app  <- Status   log 7f3a, oldest 100, next 130
app  -> Control  from 100
app  <- Data     100 ... 121
app  <- Data     122 ... 129
app  <- Data     end, next 130
app  -> Control  stored up to 130
```
