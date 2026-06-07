# Deploy ESPHome locally (OTA over Wi‑Fi + USB)

Use the [ESPHome CLI](https://esphome.io/guides/getting_started_command_line/) on your computer to validate, compile, and flash the reTerminal E1001 without opening the Home Assistant ESPHome web UI.

## Prerequisites

1. **Python + ESPHome** (same major version as on the device helps), for example:
   ```bash
   pip install "esphome>=2025.11.0"
   ```
2. **Repository root** as current directory (where [`reTerminalESPHome.yaml`](../reTerminalESPHome.yaml) lives).
3. **`secrets.yaml`** beside the YAML, with real Wi‑Fi credentials (copy from [`secrets.yaml.example`](../secrets.yaml.example)). ESPHome requires WPA password length **≥ 8** characters.
4. For **OTA**: PC and reTerminal on the **same LAN** (or a route to the device). mDNS must resolve (`.local` hostnames) unless you use the device **IP address**.
5. **`deploy.local.yaml`** for the recommended OTA script (see below). Copy from [`deploy.local.yaml.example`](../deploy.local.yaml.example); the file is **gitignored** — it is only for your machine’s CLI, not read by the firmware. The script only supports **simple one-line** `key: value` entries (no lists or multiline blocks); see the example file.

## Local deploy config (`deploy.local.yaml`)

Keep **device secrets** in `secrets.yaml` (Wi‑Fi, API keys). Keep **how you reach the device from this PC** in `deploy.local.yaml`:

| Key | Required | Meaning |
|-----|----------|---------|
| `ota_device` | Yes (unless you always pass a host/IP on the CLI) | Hostname or IP passed to `esphome upload --device` |
| `device_yaml` | No | Defaults to `reTerminalESPHome.yaml` |

Example:

```bash
cp deploy.local.yaml.example deploy.local.yaml
```

```yaml
ota_device: esphome-web-c975d8.local   # or e.g. 192.168.2.84
# device_yaml: reTerminalESPHome.yaml
```

## Option A — Over-the-air (Wi‑Fi), recommended for day-to-day

Use this when the board **already runs ESPHome** built from this project (or compatible) with **`ota:`** enabled in [`reTerminalESPHome.yaml`](../reTerminalESPHome.yaml).

Default OTA port is **3232/tcp**; ensure firewalls allow it between your PC and the device.

### Hostname

The mDNS name is derived from the `esphome:` `name` in YAML (currently `esphome-web-c975d8`), so the host is typically:

`esphome-web-c975d8.local`

If you change `name:` in YAML, update `ota_device` in `deploy.local.yaml` (or use the device IP).

### Recommended: compile + upload in one command

[`scripts/deploy-local.sh`](../scripts/deploy-local.sh) runs **`esphome compile`** then **`esphome upload`** using `ota_device` from `deploy.local.yaml`:

```bash
./scripts/deploy-local.sh
```

Override the OTA target for a single run without editing the file:

```bash
./scripts/deploy-local.sh 192.168.1.50
OTA_DEVICE=192.168.1.50 ./scripts/deploy-local.sh
```

### Manual commands (no script)

**`esphome upload` does not compile.** You must build first, or use `esphome run` (below).

```bash
esphome compile reTerminalESPHome.yaml
esphome upload reTerminalESPHome.yaml --device esphome-web-c975d8.local
# or: --device 192.168.x.x
```

Interactive compile + flash (pick OTA network target or USB serial when prompted):

```bash
esphome run reTerminalESPHome.yaml
```

## Option B — USB serial (first install or recovery)

Use when:

- The device has **never** been flashed with this ESPHome firmware.
- OTA fails (network, wrong firmware, bricked state).
- You need a guaranteed connection.

1. Connect the reTerminal with a **USB data** cable (charge-only cables will not work).
2. Wake the device if needed (Seeed: green button / power switch); see [Getting Started with reTerminal E1001](https://wiki.seeedstudio.com/getting_started_with_reterminal_e1001/).
3. Find the serial port:
   - **macOS:** `ls /dev/cu.*` — often `cu.usbmodem*` or similar.
   - **Linux:** `ls /dev/ttyUSB*` or `ttyACM*`.

Upload (after compile, or use `esphome run`):

```bash
esphome compile reTerminalESPHome.yaml
esphome upload reTerminalESPHome.yaml --device /dev/cu.usbmodemXXXX
```

Or run interactively:

```bash
esphome run reTerminalESPHome.yaml
```

and choose the USB serial device when asked.

Physical connection and drivers: [ESPHome — Physically connecting](https://esphome.io/guides/physically_connecting.html) and the Seeed getting-started page above. On macOS, if the serial port does not appear, you may need a USB serial driver (e.g. CH34x); Seeed’s wiki covers cable and driver notes for the reTerminal.

## Validate without flashing

```bash
esphome config reTerminalESPHome.yaml
esphome compile reTerminalESPHome.yaml
```

## Home Assistant add-on

You can still use **Settings → ESPHome → Install** for OTA; this document only adds **CLI parity** for local workflows.
