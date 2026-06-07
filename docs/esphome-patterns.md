# ESPHome patterns verified / recommended for this project

Copy fragments into [`reTerminalESPHome.yaml`](../reTerminalESPHome.yaml) as needed. Always run `esphome config` / `compile` after edits.

## 1. Minimal SPI + display + font (E1001)

```yaml
font:
  - file: "gfonts://Inter@700"
    id: myFont
    size: 24

spi:
  clk_pin: GPIO7
  mosi_pin: GPIO9

display:
  - platform: waveshare_epaper
    id: epaper_display
    model: 7.50inv2
    cs_pin: GPIO10
    dc_pin: GPIO11
    reset_pin:
      number: GPIO12
      inverted: false
    busy_pin:
      number: GPIO13
      inverted: true
    update_interval: 300s
    lambda: |-
      it.print(0, 0, id(myFont), "Hello World!");
```

On the E1001 / `7.50inv2`, skipping `it.fill()` matches the working [`helloworld.yaml`](../helloworld.yaml); `it.fill(Color::WHITE)` can appear as a solid black screen if polarity does not match.

For **partial refresh** on supported 7.5″ V2 hardware, ESPHome uses model **`7.50inv2p`** with optional **`full_update_every:`** (every *n*-th redraw is a full clear; the rest are partial). See [waveshare_epaper](https://esphome.io/components/display/waveshare_epaper.html).

## 2. Home Assistant numeric sensor on display

```yaml
sensor:
  - platform: homeassistant
    id: p1_power
    entity_id: sensor.p1_meter_power

# In lambda — handle unknown state until first HA push.
# Avoid it.fill(Color::WHITE) on E1001 unless you verify polarity; it can invert to an all-black panel.
# Use %d (integer) not %.0f: esp-idf often has no float printf, which can break the draw/update.
lambda: |-
  if (std::isnan(id(p1_power).state)) {
    it.print(0, 0, id(myFont), "P1: -- W");
  } else {
    it.printf(0, 0, id(myFont), "P1: %d W", (int) id(p1_power).state);
  }
```

If compile errors on `std::isnan`, try `isnan(...)`.

## 3. Boot + one-shot display update

```yaml
esphome:
  on_boot:
    priority: 200
    then:
      - component.update: epaper_display
```

`on_boot` runs at boot only; combine with `update_interval: never` if you want strictly manual / scripted updates.

## 4. Debounced redraw (avoid stacking slow e-paper updates)

```yaml
script:
  - id: redraw_debounced
    mode: restart
    then:
      - delay: 1s
      - component.update: epaper_display
```

Use `on_value` / `on_state` on **slow** entities only, or throttle; **never** wire fast power sensors directly to this without filters or long intervals.

## 5. Manual refresh button in Home Assistant

```yaml
button:
  - platform: template
    name: "reTerminal Refresh"
    on_press:
      - component.update: epaper_display
```

## 6. Lovelace screenshot → e-paper (Seeed Advanced Demo 2)

Requires: Home Assistant **Puppet** add-on, long-lived token, network path from ESP to `http://<ha-ip>:10000/...`.

Seeed documents:

- URL shape: `http://homeassistant.local:10000/lovelace/0?viewport=800x480&eink=2&invert` (replace host; use IP if mDNS fails on device).
- ESPHome: `psram`, `http_request`, `online_image` with `on_download_finished` → `component.update: epaper_display`, and display lambda `it.image(0, 0, id(dashboard_image));`

Full YAML blocks: [Advanced ESPHome wiki — Demo 2](https://wiki.seeedstudio.com/reterminal_e10xx_with_esphome_advanced/).

## 7. Framework note

This repo’s device YAML uses **`esp-idf`**. Seeed wiki snippets sometimes use **`arduino`** + `board: esp32-s3-devkitc-1`. Do not mix framework/board blindly when pasting examples.
