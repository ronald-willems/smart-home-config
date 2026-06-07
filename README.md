# HomeAutomation

Personal Home Assistant configuration for a smart home built around a **Seeed reTerminal E1001 e-ink display**, **De Warmte heat pump**, **Peblar EV charger**, **Hyundai IONIQ 5**, and **Magister school schedule** integration.

This repo is primarily my own living configuration, but it is public for **inspiration**. If you run similar hardware — especially the reTerminal E1001 with ESPHome — you may find working patterns here that are hard to find elsewhere.

---

![reTerminal E1001 showing the four-quadrant dashboard](docs/reTerminal%20screenshot.jpg)

---

## What's in this repo

The display shows a four-quadrant e-paper dashboard, refreshed via ESPHome:

| Quadrant | Content |
|---|---|
| Energy | Live grid power, solar (SolarEdge), heat pump (De Warmte), EV charger (Peblar) |
| Weather | 3-hour forecast from Home Assistant (Open-Meteo) |
| EV charging | Estimated IONIQ 5 battery SoC, charge goal, session energy, charger status |
| School | Today's and next school day start/end times per child (Magister integration) |

Beyond the display, the repo also includes Home Assistant **automations** (Peblar smart charging logic), **template sensors** (estimated EV SoC, weather helpers), and **helper entities**.

### Directory structure

```
reTerminalESPHome.yaml          Main ESPHome device config
packages/
  reterminal_display.yaml       SPI wiring, MDI images, full display lambda
  reterminal_buttons.yaml       Physical button bindings
homeassistant/
  templates/                    HA template sensors (weather, EV battery, Magister)
  automations/                  Peblar charging automations, display refresh triggers
  scripts/                      HA scripts (IONIQ 5 force update, display refresh)
  helpers/                      input_number / input_boolean helper definitions
docs/                           Hardware details, ESPHome patterns, deploy guide
scripts/                        CLI deploy + HA REST API helpers
secrets.yaml.example            Template for secrets.yaml (never committed)
deploy.local.yaml.example       Template for local OTA target (never committed)
```

## Hardware

- [Seeed reTerminal E1001](https://www.seeedstudio.com/reTerminal-E1001-p-6534.html) — ESP32-S3, 7.5" monochrome e-paper
- De Warmte AO heat pump — monitored via [Home Assistant integration](https://github.com/ronald-willems/dewarmte-homeassistant)
- [Peblar EV charger](https://www.peblar.com/) — smart charging controlled via HA `select` entity
- Hyundai IONIQ 5 — SoC via Kia/Hyundai Connect (telematics polling)
- SolarEdge solar inverter — current power via HA integration
- DSMR P1 meter — grid import/export

## Getting started

This is not a turn-key solution — entity IDs, slugs, and helper names are specific to my setup. Use it as a reference and adapt to yours.

### 1. Secrets and local config

```bash
cp secrets.yaml.example secrets.yaml
# Fill in wifi_ssid, wifi_password, HA Samba credentials, HA API token,
# and the Magister child slugs (see comments in secrets.yaml.example).

cp deploy.local.yaml.example deploy.local.yaml
# Set ota_device to your device hostname or IP.
```

`secrets.yaml` and `deploy.local.yaml` are gitignored and never committed.

**Magister child names** are configured entirely in `secrets.yaml` via ESPHome substitutions — no names are hardcoded in the YAML. See `secrets.yaml.example` for the four keys to set (`magister_child1_slug`, `magister_child1_label`, etc.).

### 2. ESPHome device

Flash or update over Wi-Fi:

```bash
./scripts/deploy-local.sh          # compile + OTA using deploy.local.yaml
esphome run reTerminalESPHome.yaml # interactive: choose OTA or USB
```

Validate without flashing:

```bash
esphome config reTerminalESPHome.yaml
```

See [docs/deploy-local.md](docs/deploy-local.md) for first-flash (USB), mDNS, and firewall notes.

### 3. Home Assistant YAML

Templates, automations, scripts and helpers live under `homeassistant/`. Deploy to your HA `/config` directory via Samba:

```bash
./scripts/deploy-homeassistant.sh
```

One-time server-side setup (the `!include_dir_merge_*` lines in `configuration.yaml`) is documented in [homeassistant/README.md](homeassistant/README.md).

### 4. Helper scripts

Two thin wrappers around the HA REST API for testing before deploying:

```bash
# Read entity state or attribute
./scripts/ha-get.sh sensor.peblar_ev_charger_power
./scripts/ha-get.sh sensor.peblar_ev_charger_power .state

# Render a Jinja template against the live HA instance
./scripts/ha-template.sh '{{ states("sensor.ev_battery_level_estimated") }}'
echo '{{ now().date().isoformat() }}' | ./scripts/ha-template.sh -
```

Both read credentials from `secrets.yaml` and the API URL from `deploy.local.yaml` automatically.

## CI

On every push and pull request, GitHub Actions runs `esphome config` with a minimal placeholder `secrets.yaml` to catch YAML and component errors early. See [.github/workflows/esphome-validate.yml](.github/workflows/esphome-validate.yml).

## Further reading

- [reTerminal E10xx + ESPHome (Seeed wiki)](https://wiki.seeedstudio.com/reterminal_e10xx_with_esphome/)
- [Advanced ESPHome for reTerminal (Seeed wiki)](https://wiki.seeedstudio.com/reterminal_e10xx_with_esphome_advanced/)
- [docs/reterminal-e1001.md](docs/reterminal-e1001.md) — pin mapping, display model quirks
- [docs/esphome-patterns.md](docs/esphome-patterns.md) — verified ESPHome snippets used in this repo
- [AGENTS.md](AGENTS.md) — instructions for AI assistants and contributors
