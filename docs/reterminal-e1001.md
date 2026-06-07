# reTerminal E1001 — curated notes for ESPHome

Official sources stay upstream; this file is a **short checklist** and pin reference for this repo.

## Official links

- [Getting Started with reTerminal E1001](https://wiki.seeedstudio.com/getting_started_with_reterminal_e1001/) — USB, drivers (e.g. CH34x on macOS), wake/sleep, Wi‑Fi 2.4 GHz only.
- [reTerminal E10xx + ESPHome](https://wiki.seeedstudio.com/reterminal_e10xx_with_esphome/) — Hello World, drawing, HA entities.
- [Advanced ESPHome (E10xx)](https://wiki.seeedstudio.com/reterminal_e10xx_with_esphome_advanced/) — GPIO buttons (3, 4, 5), LED (6), buzzer (45), battery (GPIO1 + enable GPIO21), Puppet screenshot demo, deep sleep.

## SPI + e-paper (E1001)

Matches Seeed basic ESPHome examples and this repo’s [`reTerminalESPHome.yaml`](../reTerminalESPHome.yaml):

| Function | GPIO |
|----------|------|
| SPI CLK | 7 |
| SPI MOSI | 9 |
| CS | 10 |
| DC | 11 |
| RESET | 12 |
| BUSY | 13 (typically `inverted: true`) |

- **Component:** `display` → `platform: waveshare_epaper`
- **Model:** start with `7.50inv2`. If rendering is poor on complex layouts, try `7.50inv2alt` (per Seeed wiki). Boot logs may show an internal resolved model name (e.g. `7.5inV2rev2`).
- **Frequent redraws / partial refresh:** ESPHome supports **`7.50inv2p`** on newer 7.5″ V2 panels (manufactured after ~September 2023) with `full_update_every` so most updates are partial (faster) and every *n*-th update is a full clear. Older panels should stay on `7.50inv2` (no partial in ESPHome). See [waveshare_epaper](https://esphome.io/components/display/waveshare_epaper.html).

## Flash / USB / first-time provisioning

- Use a **USB data** cable; charge-only cables fail silently.
- Device may need to be **awake** (green button) for flash or Improv; see Getting Started wiki.
- Browser-based flash (`https://web.esphome.io`) needs HTTPS; HA UI on plain `http://` may not expose Web Serial — use web flasher or compile + flash from a machine that can.

## Expansion header (J2)

Seeed documents 8-pin header: 3V3, GND, GPIO46, GPIO2, UART TX/RX (17/18), I2C SCL/SDA (20/19). Use only if you add hardware; do not confuse with display SPI pins above.
