# Widgies IPC protocol v1

This document defines the byte-level protocol used by WidgiesSDK.

## Transport

The host launches a widget as a child process with three standard streams:

- stdin: host to widget
- stdout: widget to host
- stderr: diagnostic text only

The widget stays alive between frames. The host controls frame scheduling. stdout contains protocol bytes only.

## Primitive encodings

All multi-byte integers are little-endian. Floating-point values are IEEE 754 binary32. Strings are UTF-8 byte sequences. C++ struct layout is never serialized.

| Type | Encoding |
|---|---|
| uint8 | 1 byte |
| uint16 | 2 bytes, little-endian |
| uint32 | 4 bytes, little-endian |
| float32 | 4-byte IEEE 754 binary32 |
| RGBA | Four bytes in R, G, B, A order |
| UTF-8 string | uint32 byte length, then exactly that many bytes |

There are no null terminators, implicit padding, or alignment bytes.

## Message envelope

Every message contains:

| Field | Type | Size |
|---|---|---:|
| type | uint16 | 2 |
| payloadSize | uint32 | 4 |
| payload | bytes | payloadSize |

The header is exactly 6 bytes. Read the complete header, validate the payload length, then read exactly that many bytes. Stream reads may return fewer bytes than requested. Maximum payload size: 16 MiB.

## Message types

| Value | Name | Direction |
|---:|---|---|
| 1 | Initialize | Host to widget |
| 2 | Ready | Widget to host |
| 3 | Frame | Host to widget |
| 4 | FrameResult | Widget to host |
| 5 | Shutdown | Host to widget |
| 6 | Error | Widget to host |

Unknown top-level message types are protocol errors.

### Initialize (1)

Exactly 10 payload bytes:

| Field | Type |
|---|---|
| protocolVersion | uint16 |
| initialWidth | float32 |
| initialHeight | float32 |

Protocol version is currently 1. Dimensions must be finite and greater than zero.

### Ready (2)

Empty payload. Sent once after a valid Initialize message has been accepted.

### Frame (3)

Payload fields in order:

| Field | Type |
|---|---|
| dt | float32 |
| width | float32 |
| height | float32 |
| eventCount | uint32 |
| events | eventCount records |

dt is elapsed seconds since the previous frame. It must be finite and non-negative. Width and height are current logical widget dimensions and must be finite and greater than zero. Sending dimensions on every frame handles resizing without a separate resize event.

Each input record has a 6-byte header: type (uint16), payloadSize (uint32), followed by exactly payloadSize bytes.

| Value | Name | Payload |
|---:|---|---|
| 1 | Key | keyCode: uint32, pressed: uint8, repeat: uint8 |
| 2 | MouseMove | x: float32, y: float32 |
| 3 | MouseButton | button: uint8, pressed: uint8, x: float32, y: float32 |
| 4 | MouseScroll | deltaX: float32, deltaY: float32 |
| 5 | Focus | focused: uint8 |

Boolean values must be 0 or 1. Known records must have exactly the specified size and finite floating-point values. Unknown event records are skipped by payloadSize. Maximum event count: 100,000.

### FrameResult (4)

Payload fields in order:

| Field | Type |
|---|---|
| commandCount | uint32 |
| commands | commandCount records |

Each drawing command record uses the same 6-byte header as input events.

| Value | Name | Payload |
|---:|---|---|
| 1 | Clear | RGBA |
| 2 | FillRect | x, y, width, height: float32; RGBA |
| 3 | DrawRect | x, y, width, height: float32; RGBA; thickness: float32 |
| 4 | DrawLine | x1, y1, x2, y2: float32; RGBA; thickness: float32 |
| 5 | FillCircle | x, y, radius: float32; RGBA |
| 6 | DrawCircle | x, y, radius: float32; RGBA; thickness: float32 |
| 7 | DrawText | x, y, fontSize: float32; RGBA; text: UTF-8 string |
| 8 | DrawImage | x, y, width, height: float32; squircle: uint8; pathLength: uint32; UTF-8 resource path bytes |

The SDK preserves command order. Coordinates use logical widget units. Scaling and clipping are host responsibilities. DrawImage paths are relative to the widget's resources/ directory; the host resolves and validates the path before loading it. The host must validate command payload sizes and finite numeric values before rendering.

### Shutdown (5)

Empty payload. The widget exits cleanly after receiving it.

### Error (6)

Payload fields: errorCode (uint16), messageLength (uint32), UTF-8 message bytes. Errors are terminal in v1. The widget also writes diagnostic details to stderr.

## Lifecycle

1. Host launches the child and connects its standard streams.
2. Host sends Initialize.
3. Widget validates it and replies Ready.
4. Host sends one Frame at a time.
5. Widget runs the callback and replies with one FrameResult.
6. Host sends Shutdown, or closes stdin to terminate the widget.

The host must wait for each FrameResult before sending the next Frame. This lockstep design needs no frame IDs, queues, or synchronization primitives.

## Validation

Receivers reject truncated headers and payloads, oversized messages, malformed known records, invalid numeric values, and unsupported protocol versions. Unknown event record types are skippable because they are length-prefixed. Unknown top-level messages are not. Protocol v1 uses no magic bytes, checksum, compression, shared memory, sockets, or external serialization dependency.
