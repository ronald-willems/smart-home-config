# Agent instructions: ESPHome + reTerminal E1001

Read this file before editing YAML in this repository. It applies to any AI or human contributor (Cursor, Claude Code, etc.).

## Project scope

- **Device:** Seeed [reTerminal E1001](https://www.seeedstudio.com/reTerminal-E1001-p-6534.html) — ESP32-S3, 7.5" monochrome e-paper, `waveshare_epaper` in ESPHome.
- **Primary config:** [`reTerminalESPHome.yaml`](reTerminalESPHome.yaml) (production device). **SPI, `image:` (MDI icons), and `display:`** are merged from [`packages/reterminal_display.yaml`](packages/reterminal_display.yaml) via [`packages:`](https://esphome.io/components/packages/). Edit the long **display `lambda`** there. Optional custom PNGs could live under `images/energy/` if you override those `image:` entries.
- **Reference:** [`helloworld.yaml`](helloworld.yaml) — minimal baseline.

Prefer **`esp32` + `framework: esp-idf`** to match the working device setup unless the user explicitly asks to switch (Seeed wiki examples sometimes use Arduino; mixing blindly breaks builds).

## Hardware truth (E1001 display / SPI)

Do **not** invent pins. Use Seeed’s ESPHome wiki unless the user changes hardware:

| Signal | GPIO |
|--------|------|
| SPI CLK | GPIO7 |
| SPI MOSI | GPIO9 |
| CS | GPIO10 |
| DC | GPIO11 |
| RESET | GPIO12 |
| BUSY | GPIO13 (`inverted: true` in known-good configs) |

Display platform: `waveshare_epaper`. Model is usually `7.50inv2`; use **`7.50inv2p`** when the hardware supports it for **partial refresh** + `full_update_every` (see ESPHome docs). At runtime logs may show a resolved name like `7.5inV2rev2`. If drawing is wrong, Seeed documents trying `7.50inv2alt`.

Details and links: [`docs/reterminal-e1001.md`](docs/reterminal-e1001.md).

## Documentation before YAML

For **every new or changed** `platform:` block:

1. Open the matching **ESPHome component** doc on [esphome.io](https://esphome.io/) (or [next.esphome.io](https://next.esphome.io/) for bleeding-edge).
2. Align options (pins, `id`, `internal`, triggers) with that spec — not with generic YAML intuition.

Canonical entry points:

- [Getting started (CLI)](https://esphome.io/guides/getting_started_command_line/)
- [Getting started (Home Assistant)](https://esphome.io/guides/getting_started_hassio/)
- [reTerminal E10xx + ESPHome (Seeed)](https://wiki.seeedstudio.com/reterminal_e10xx_with_esphome/)
- [Advanced ESPHome (Seeed)](https://wiki.seeedstudio.com/reterminal_e10xx_with_esphome_advanced/) — buttons, buzzer, battery, `online_image` / Lovelace screenshot flow, deep sleep

Verified patterns and snippets: [`docs/esphome-patterns.md`](docs/esphome-patterns.md).

## Home Assistant integration (read the right docs)

This project **mirrors Home Assistant entities** into ESPHome (`platform: homeassistant` on `sensor` / `text_sensor`) and may use **`time:` → `platform: homeassistant`** so the device clock matches HA. Weather helpers live in Home Assistant (see [`homeassistant/templates/`](homeassistant/templates/)); the firmware only **displays** mirrored states.

**Before changing anything that touches HA ↔ ESPHome, fetch or open the current official pages** (behavior and YAML keys change between releases):

### ESPHome (device side)

- [`api`](https://esphome.io/components/api/) — encrypted API; default port **6053**; HA connects here (`SocketAPIError` / connection refused usually mean wrong IP, device offline, or network — not template YAML on HA).
- [`sensor` → Home Assistant](https://esphome.io/components/sensor/homeassistant/) — `entity_id`, numeric state for sensors.
- [`text_sensor` → Home Assistant](https://esphome.io/components/text_sensor/homeassistant/) — string states (e.g. weather `condition`).
- [`time` → Home Assistant](https://esphome.io/components/time/#home-assistant-time) — sync time from HA for labels like hour columns.
- [`packages`](https://esphome.io/components/packages/) — splitting YAML (e.g. [`packages/reterminal_display.yaml`](packages/reterminal_display.yaml)).

### Home Assistant (helpers and services)

- [`Template` integration](https://www.home-assistant.io/integrations/template/) — **trigger-based** templates use **`triggers:`** / **`actions:`** and **`- action: ...`** with **`response_variable`**; older examples using `trigger:` / `service:` may not match current schema.
- [Trigger-based weather / `weather.get_forecasts`](https://www.home-assistant.io/integrations/template/#trigger-based-weather---weather-forecast-from-response-data) — official pattern for forecast data in template sensors.
- [`weather` integration](https://www.home-assistant.io/integrations/weather/) — entity + services; forecast fields depend on provider (e.g. Open-Meteo).
- [Scripts: actions with response data](https://www.home-assistant.io/docs/scripts/perform-actions/#use-templates-to-handle-response-data) — how `response_variable` is populated for template `actions:`.
- Repo copy/paste snippets: [`homeassistant/README.md`](homeassistant/README.md).

### Home Assistant Jinja template pitfalls

These have caused silent failures in this repo — check here before debugging a `unknown` state:

- **`today()` is undefined.** HA's Jinja environment does not expose `today()`. Use `now().date()` for a `date` object and `now().date().isoformat()` for a string. `today_at("HH:MM")` is fine — it takes a time and returns a full datetime for today at that time.
- **Trigger-based templates start as `unknown` after `template.reload`** (not after full HA restart). They only evaluate when one of their configured triggers fires. Always add `trigger: homeassistant, event: start` for the restart case, and a short `time_pattern minutes: "/1"` so reloads bootstrap within 60 seconds.
- **`{{ none }}` renders as the string `"None"`.** When a Jinja variable is `none`, using `{{ var }}` in a template outputs `"None"` — a truthy, non-empty string that will pass `if var:` checks and break downstream parsing (e.g. `strptime("None", ...)`). Guard with `{% if var %}{{ var }}{% endif %}` or `{{ var or '' }}`.

### Home Assistant automations (readable YAML, common pitfalls)

Repo automations live under [`homeassistant/automations/`](homeassistant/automations/) and deploy to HA’s config tree (see [`homeassistant/README.md`](homeassistant/README.md) for `automation manual: !include_dir_merge_list automations/`). Prefer YAML that stays clear in the **Automation** editor and survives **`automation.reload`** without errors.

- **Quoting and `:` in strings** — In YAML, **`:` inside an unquoted scalar starts a nested mapping.** Aliases like `alias: Laden: Some name` break parsing and can yield **HTTP 500** on reload. Use **double-quoted** strings: `alias: "Laden: Some name"`. Same idea for any user-visible string that contains a colon.

- **Stable `id`** — Optional per-automation `id` is a **unique string** (readable slug); see [Automation YAML → `id`](https://www.home-assistant.io/docs/automation/yaml/#id).

- **Entities, not device UUIDs** — Prefer **domain actions** and **`target.entity_id: domain.object_id`** (e.g. [`select.select_option`](https://www.home-assistant.io/integrations/select/#action-select-option)) instead of UI-exported **`device_id`** / internal registry IDs, so automations stay portable and readable.

- **`numeric_state` is strict** — [`above` / `below`](https://www.home-assistant.io/docs/scripts/conditions/#numeric-state-condition) exclude **equality**. “At or above” a threshold is often expressed as **`not`** + **`numeric_state` `below:` …** (or keep a **template** when you need `>=` in one expression). Simpler “numeric trigger + state condition” automations may omit edge-case extras; document tradeoffs in **`description:`** if needed.

- **Structured vs template** — Prefer **`state`**, **`numeric_state`**, and **`time`** triggers/conditions when they match the rule; they read well in the UI. Use **template** triggers/conditions only when the rule cannot be expressed cleanly (and accept the UI showing Jinja).

- **Several clock times** — Prefer one [`time`](https://www.home-assistant.io/docs/automation/trigger/#time-trigger) trigger with **`at:`** as a **list** ([multiple times](https://www.home-assistant.io/docs/automation/trigger/#multiple-times)) instead of many separate `time_pattern` blocks when the intent is “fire at these wall-clock times.”

- **Deploy output** — [`scripts/deploy-homeassistant.sh`](scripts/deploy-homeassistant.sh) hides the harmless "directory already exists" messages from `smbclient`, so any `NT_STATUS_...` line it does show is a real problem. It stops before reloading when an upload fails or the server does not match the repo.

- **Reload or restart?** — `yaml_reload` covers automations, scripts, templates, `input_boolean` / `input_number` / `input_datetime` helpers and light groups. A change in `configuration.yaml` itself (new integration or include) needs `scripts/ha-restart.sh`.

**Rule of thumb:** if advice conflicts with the pages above for your HA/ESPHome versions, **prefer the official docs** over forum snippets or memory.

## E-paper / display refresh discipline

- Full e-paper updates are **slow** (often several seconds) and block other work; logs may show “took a long time” warnings if refresh runs too often.
- **Do not** tie `component.update: epaper_display` to fast-changing Home Assistant entities (e.g. power meters every few seconds) without **throttling**, **debounced scripts**, or a **fixed `update_interval`**.
- Prefer: scheduled refresh, manual **button** refresh in HA, or debounced script + meaningful delta thresholds.

### Waveshare B/W: `COLOR_ON` is black ink in display lambdas (not `Color::BLACK`)

The generic [Display](https://esphome.io/components/display/#basic-shapes) doc says monochrome displays use `COLOR_ON` / `COLOR_OFF`. On **`waveshare_epaper`** B/W, **`WaveshareEPaper::fill()`** does **not** use the generic per-pixel path: it sets the **entire** buffer to **`0xFF`** when clearing with **`COLOR_OFF`** (white paper). Per-pixel drawing then **inverts** that convention in **`draw_absolute_pixel_internal()`**: **`color.is_on()` true** (`COLOR_ON`) **clears** the bit → **black** on the panel; **`is_on()` false** (`COLOR_OFF`, **`Color::BLACK`**) **sets** the bit → **same as the cleared buffer** → **white on white** → **invisible** lines, rectangles, and battery fills.

**Practical rules for [`packages/reterminal_display.yaml`](packages/reterminal_display.yaml) lambdas:**

- Use **`esphome::display::COLOR_ON`** for **black** `it.line()`, `it.rectangle()`, `it.filled_rectangle()`, and any custom vector shapes (quadrant dividers, battery outline, fills). This matches default **`it.print` / `printf`** foreground color (why text always looked correct).
- **Do not** use **`Color::BLACK`** or **`COLOR_OFF`** in lambdas expecting **dark** ink on the cleared screen — they draw **paper white** and disappear (including a full “battery” graphic).
- **`image:`** (MDI, etc.) still uses **`Color::BLACK` / `Color::WHITE`** with **`invert_alpha`**; that path is separate from raw shape APIs — don’t copy those colors into `line()` / `filled_rectangle()` without testing.
- On **`7.50inv2p`**, **partial refresh** can make **1px** `it.line()` unreliable; **`filled_rectangle`** a few pixels thick is safer for permanent grid lines.
- **Grayscale:** Seeed’s [E1001 overview](https://wiki.seeedstudio.com/reterminal_e10xx_main_page/) mentions **4-level grayscale** for the panel; ESPHome’s **`waveshare_epaper`** driver for this model still uses a **1 bpp** buffer and **binary** pixels (`draw_absolute_pixel_internal` only branches on `color.is_on()`). There is **no** API for intermediate gray levels — simulate “gray” with **dithering** (e.g. **`draw_pixel_at`** checkerboard of **`COLOR_ON`** and **`COLOR_OFF`**) so it reads lighter than solid black.

Implementation reference in ESPHome source: `waveshare_epaper.cpp` — `WaveshareEPaper::fill()` and `WaveshareEPaper::draw_absolute_pixel_internal()`.

## Machine setup (new laptop bootstrap)

A fresh machine needs three things before any workflow in this file works:

1. **Toolchain (macOS + Homebrew):**

   ```bash
   brew install esphome samba jq
   ```

   - `esphome` — the Homebrew formula ships the CLI on its own Python (ESPHome needs **Python 3.12+**; the macOS system Python is older, so plain `pip3 install esphome` into system Python does **not** reliably produce a working `esphome` binary).
   - `samba` — provides `smbclient` for [`scripts/deploy-homeassistant.sh`](scripts/deploy-homeassistant.sh). Homebrew installs it under `/opt/homebrew/opt/samba/bin`, which may need to be on `PATH` (the script checks bare `smbclient`).
   - `jq` — used by the `ha-get.sh` helper.

2. **Local secrets (gitignored, never commit):**

   ```bash
   cp secrets.yaml.example secrets.yaml          # Wi-Fi SSID/pass, HA Samba creds, HA API token
   cp deploy.local.yaml.example deploy.local.yaml  # ota_device, ha_samba_host, ha_api_url, ...
   ```

3. **Verify:**

   ```bash
   esphome version                              # CLI on PATH
   smbclient --version                          # Samba deploy path
   ./scripts/ha-get.sh sun.sun .state           # HA API reachable
   ```

   First `esphome compile` downloads the PlatformIO toolchain into `~/.platformio` and takes a while.

Alternative to step 1: the ESPHome **Device Builder** desktop app or the HA add-on bundle their own Python (<https://esphome.io/install/>), but the CLI + Homebrew route is what the repo's deploy scripts expect.

## Secrets

- Local: copy [`secrets.yaml.example`](secrets.yaml.example) to `secrets.yaml` and fill in real values.
- **`secrets.yaml` must not be committed** (see [`.gitignore`](.gitignore)).
- ESPHome requires **Wi‑Fi password length ≥ 8** characters; shorter placeholders fail `esphome config`.

## Local CLI deploy config (not device secrets)

- Copy [`deploy.local.yaml.example`](deploy.local.yaml.example) to **`deploy.local.yaml`** (gitignored). Put **OTA hostname or IP** (and optional `device_yaml`) there — used only by [`scripts/deploy-local.sh`](scripts/deploy-local.sh), not by ESPHome on the device. For **Home Assistant** YAML over Samba, use [`scripts/deploy-homeassistant.sh`](scripts/deploy-homeassistant.sh) and [`homeassistant/README.md`](homeassistant/README.md) (`homeassistant_deploy_manifest`, Samba credentials in `secrets.yaml`).
- **Do not commit `deploy.local.yaml`.** Do **not** put OTA targets in `secrets.yaml`; keep Wi‑Fi/API secrets separate from “how this laptop reaches the device.”
- When helping with deploy, read **`deploy.local.yaml.example`** for the schema; **do not invent** the user’s IP or hostname — they maintain **`deploy.local.yaml`** locally.

## Helper scripts (HA read access and debugging)

**Rule: always use these scripts to talk to Home Assistant and the ESPHome device** — never craft your own `curl` / raw REST / `smbclient` statements. If a script is missing for what you need, ask the user to approve creating one; do not improvise one-off requests.

They read credentials from `secrets.yaml` and the API URL from `deploy.local.yaml` by themselves. Run any of them with `-h` for its options.

| Script | Use it to | Effect |
|---|---|---|
| `scripts/ha-get.sh` | Read an entity's current state and attributes | Read-only, except `--update-entity` |
| `scripts/ha-template.sh` | Render Jinja on the live HA; shows HA's error message | Read-only |
| `scripts/ha-history.sh` | See how entities changed over time ("why did the light go off?") | Read-only |
| `scripts/ha-logs.sh` | Search the HA log, e.g. `ha-logs.sh tuya` | Read-only |
| `scripts/ha-check-config.sh` | Check the configuration that is on the server | Read-only |
| `scripts/deploy-homeassistant.sh --diff` | See what a deploy would change | Read-only |
| `scripts/deploy-homeassistant.sh` | Upload, verify and reload | **Write: ask first** |
| `scripts/ha-restart.sh` | Check the configuration, restart, wait until HA is back | **Write: ask first** |
| `scripts/deploy-local.sh` | Compile and flash the ESPHome device | **Write: ask first** |

Shared code (settings, API calls, masking) lives in `scripts/lib/common.sh`. New scripts should source it and must never print a token or password.

### Reading `/Volumes/config` directly

When the user has the Home Assistant share mounted at `/Volumes/config`, agents may **read** files there. This needs no password: macOS already logged in when the user connected the share. If it is not mounted, ask the user to connect it; do not mount it yourself.

- **Read-only.** Never write, move or delete anything there. Changes go through the repo and `deploy-homeassistant.sh`.
- **Never read `secrets.yaml` or `.storage/`**, also not through a recursive search. They hold passwords, tokens and keys. Exclude them, e.g. `grep -r --exclude-dir=.storage --exclude=secrets.yaml`.
- Other files can contain credentials too (old configs, logs, databases, `custom_components` settings). Read only what the task needs.

### Keep passwords out of the conversation

Everything an agent reads or prints is sent to the LLM provider.

- Never open or print the repo's `secrets.yaml`. The scripts read it for you and tell you when a value they need is missing.
- Do not run the scripts with `bash -x`, and do not print their environment.
- `ha-logs.sh` masks credentials and email addresses, but only on a best-effort basis. Search for something specific instead of dumping the whole log.
- If a secret does end up in the conversation, tell the user right away so they can change it.

### `scripts/ha-get.sh` — read entity state / attributes

```bash
./scripts/ha-get.sh sensor.magister_child1_slug_status           # full JSON
./scripts/ha-get.sh sensor.magister_child1_slug_status .state    # single jq field
./scripts/ha-get.sh sensor.magister_child1_slug_afspraken .attributes.afspraken_vandaag
./scripts/ha-get.sh --update-entity sensor.foo                   # POST homeassistant.update_entity (force refresh)
```

`--update-entity` is a write operation (POST to `/api/services/homeassistant/update_entity`). Use it when a sensor is stale and you need it to refresh before reading.

### `scripts/ha-template.sh` — render Jinja before deploying

```bash
./scripts/ha-template.sh '{{ now().date().isoformat() }}'
./scripts/ha-template.sh '{{ state_attr("sensor.foo", "bar") | length }}'
echo '{{ states("sensor.foo") }}' | ./scripts/ha-template.sh -   # stdin for multi-line
```

Use this to validate template logic against the live HA instance before deploying. A template that errors here will produce `unknown` state after `template.reload`.

**Validation for edits under `homeassistant/templates/`** (required before claiming a template change works):

1. Copy the **Jinja from the changed block** (`actions:` `variables:`, or sensor `state:`) into a snippet — not the surrounding YAML keys.
2. Render it against the **live** HA instance with `ha-template.sh` (inline or stdin for multi-line):

```bash
# One-liner (sensor state or short expression)
./scripts/ha-template.sh '{{ states("sensor.magister_child1_slug_status") }}'

# Multi-line logic (variables loop, filters) — paste from the YAML file
./scripts/ha-template.sh - <<'EOF'
{% set raw = state_attr("sensor.magister_child1_slug_afspraken", "afspraken") or [] %}
{% set ns = namespace(items=[]) %}
{% for a in raw %}
  {% if a.is_uitval != true
      and not (a.start[11:19] == "00:00:00" and a.einde[11:19] == "00:00:00") %}
    {% set ns.items = ns.items + [a] %}
  {% endif %}
{% endfor %}
{{ ns.items | count }} timed afspraken
EOF
```

3. Confirm output is **sensible** (not empty error, not the string `None`, not a traceback). For numeric/string sensors, compare with `./scripts/ha-get.sh <entity_id> .state` when the entity already exists.
4. Deploy with [`./scripts/deploy-homeassistant.sh`](scripts/deploy-homeassistant.sh) (or `template.reload` in HA) only after step 2–3 pass.

Scripts resolve `secrets.yaml` / `deploy.local.yaml` from the repo via their own path — no `cd` required if you invoke them by absolute path.

### `scripts/ha-history.sh` and `scripts/ha-logs.sh` — find out what happened

```bash
./scripts/ha-history.sh --hours 0.5 light.kamer_marlies automation.wake_up_light_kamer_marlies
./scripts/ha-history.sh --hours 24 --attr temperature climate.your_eurom_heater
./scripts/ha-logs.sh tuya                  # warnings and errors that mention tuya
./scripts/ha-logs.sh --all --lines 20 zha  # include INFO/DEBUG lines
```

Home Assistant does not record every attribute: light brightness and color are missing from the history.

### Permission model for agents

- `ha-get.sh`, `ha-template.sh`, `ha-history.sh`, `ha-logs.sh`, `ha-check-config.sh` and `deploy-homeassistant.sh --diff` only read; no persistent HA state changes.
- `--update-entity` (write), `ha-restart.sh` and all deploys — require explicit approval per session; see agent-specific settings below.

## Definition of done (validation)

### ESPHome device YAML

After substantive changes to `reTerminalESPHome.yaml`, packages, or display lambdas, run from the repo root (with ESPHome installed and `secrets.yaml` present):

```bash
esphome config reTerminalESPHome.yaml
esphome compile reTerminalESPHome.yaml   # when adding/changing components, display, or lambdas
```

Equivalent in Home Assistant: ESPHome add-on **Validate** / **Install**.

### Home Assistant templates (`homeassistant/templates/`)

After substantive Jinja changes, validate with [`./scripts/ha-template.sh`](scripts/ha-template.sh) per the **Validation for edits** steps under [Helper scripts](#helper-scripts-ha-read-access-and-debugging) above. Do **not** skip this for trigger-based templates — `esphome config` does not compile HA Jinja.

For **deploying** firmware from a machine (not only validating), document **OTA vs USB** per [`docs/deploy-local.md`](docs/deploy-local.md): prefer **`./scripts/deploy-local.sh`** (compile + OTA from `deploy.local.yaml`) or **`esphome run`** when the device is already on ESPHome; use USB for first flash or recovery.

**CLI deploy details (easy to trip over):**

- **`esphome upload` alone does not compile.** [`scripts/deploy-local.sh`](scripts/deploy-local.sh) runs **`esphome compile`** then **`esphome upload`**. If you call `esphome upload` by hand, build first, or use **`esphome run`** for an interactive compile + flash.
- **OTA target for automation** lives in **`deploy.local.yaml`** (`ota_device`); optional one-off override: first argument to `deploy-local.sh` or **`OTA_DEVICE`** env.
- **Agents / sandboxes:** `esphome compile` invokes PlatformIO, which writes under **`~/.platformio`** (and the build tree under `.esphome/`). Restricted environments that block creating `~/.platformio` will fail compile with `PermissionError` — that is an environment constraint, not a repo bug.

Do **not** claim a config “will work” without naming these steps (or HA equivalent) and noting any platform-specific caveats (e.g. `isnan` vs `std::isnan` in lambdas).

## Optional: Lovelace screenshot dashboard

Seeed documents using the **Puppet** add-on + `online_image` + `http_request` + PSRAM for a rendered HA dashboard image. Summary and YAML skeleton: [`docs/esphome-patterns.md`](docs/esphome-patterns.md).

## Agent-specific settings

Instructions in this file apply to **all agents**. Tool permissions and agent-specific behaviour live in agent-owned directories:

| Agent | Settings location | Notes |
|---|---|---|
| **Claude Code** | [`.claude/settings.json`](.claude/settings.json) | Committed. Auto-approves `./scripts/ha-get.sh *`, `./scripts/ha-template.sh *`, `esphome config *`, `esphome compile *`, and web fetch for docs domains. Blocks reading `secrets.yaml` (repo and server) and `/Volumes/config/.storage/`. |
| **Claude Code (local override)** | `.claude/settings.local.json` | Gitignored. Per-machine extras only (e.g. `Read(/tmp/**)` for background task output). |
| **Cursor** | [`.cursor/rules/esphome-reterminal.mdc`](.cursor/rules/esphome-reterminal.mdc) | Cursor-specific supplements; `AGENTS.md` remains authoritative. |

**Deploy scripts are intentionally excluded from all auto-approve lists** — they have side effects (Samba upload + HA reload, or OTA flash). Approve them explicitly per session when needed:

| Script | What it does |
|---|---|
| [`./scripts/deploy-homeassistant.sh`](scripts/deploy-homeassistant.sh) | Upload YAML to HA via Samba, verify it, trigger reload |
| [`./scripts/ha-restart.sh`](scripts/ha-restart.sh) | Check the configuration and restart HA |
| [`./scripts/deploy-local.sh`](scripts/deploy-local.sh) | Compile ESPHome + OTA flash to device |

## Cursor-only supplement

**Plan mode vs Agent mode:** In **Plan** mode, Cursor may block direct edits to non-markdown files (e.g. `reTerminalESPHome.yaml`), so the assistant cannot apply YAML changes with normal file tools until the user exits plan mode. When you want **implementation** (editing device YAML, scripts, etc.), use **Agent** mode (or explicitly ask to execute the plan). That avoids failed edits and the need for workarounds like writing files only via the terminal.
