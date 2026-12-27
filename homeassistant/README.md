# Home Assistant YAML for reTerminal e-paper

This folder holds YAML that you deploy to your Home Assistant `/config` tree with [`scripts/deploy-homeassistant.sh`](../scripts/deploy-homeassistant.sh). The device firmware only **reads** mirrored entities; the logic lives here and in the UI.

## Deploy from this repo

1. Copy [`deploy.local.yaml.example`](../deploy.local.yaml.example) to `deploy.local.yaml` and set at least:
   - `ha_samba_host`, `ha_samba_share`
   - `homeassistant_deploy_manifest` (default: `homeassistant/deploy.manifest`)
   - `ha_api_url` and `ha_post_deploy_action: yaml_reload` if you want automatic reload after upload
2. In [`secrets.yaml`](../secrets.yaml.example): `ha_samba_username`, `ha_samba_password`, and `ha_api_token` (long-lived token) when using reload.
3. Run:

```bash
./scripts/deploy-homeassistant.sh
```

The manifest lists `local_path|remote_path` pairs (paths on the right are under `/config` on the server).

Post-deploy actions (see `ha_post_deploy_action` in `deploy.local.yaml`):

| Value | Behavior |
| ----- | -------- |
| `none` | Upload only |
| `yaml_reload` | Reloads groups (including light groups), `input_boolean`, `input_number`, `input_datetime`, then templates, automations, scripts and the core config |
| `template_reload` | `template.reload` only |
| `restart` | Configuration check, full restart, wait until Home Assistant is back |

Every deploy compares the uploaded files with the repo before it reloads anything. To see what a deploy would change without uploading, run `./scripts/deploy-homeassistant.sh --diff`.

## `configuration.yaml`

[`configuration.yaml`](configuration.yaml) is managed in this repo and deployed with the manifest. Edit it here, not on the server: the next deploy overwrites server-side edits.

- **Changes need a restart.** `yaml_reload` does not load new integrations or includes. After deploying a change, run [`./scripts/ha-restart.sh`](../scripts/ha-restart.sh). It checks the configuration first and does not restart if that fails.
- **Keep secrets out.** Use `!secret name`; the values live in `/config/secrets.yaml` on the server, which is not in this repo.
- **Not deployed on purpose:** `automations.yaml`, `scripts.yaml` and `scenes.yaml` belong to the Home Assistant UI.

Use [splitting configuration](https://www.home-assistant.io/docs/configuration/splitting_configuration/) so **new files under a directory do not require editing `configuration.yaml` again**.

| Integration | Example one-line include | Notes |
| ----------- | ------------------------ | ----- |
| `template` | `template: !include_dir_merge_list templates/` | Each file is a **list** of template entries. |
| `script` | `script: !include_dir_merge_named scripts/` | Each file merges into one mapping. |
| `input_number` | `input_number: !include_dir_merge_named helpers/input_number/` | Same pattern for `input_boolean`, etc. |
| `input_datetime` | `input_datetime: !include_dir_merge_named helpers/input_datetime/` | Time pickers etc. (`has_time: true`). |
| `light` (light groups) | `light: !include_dir_merge_list helpers/light/` | Each file is a **list** of `- platform: group` entries. Creates `light.<name>` with brightness/color controls; an old-style `group:` entry only toggles. |

### UI `automations.yaml` and repo `automations/` together

You cannot use two top-level `automation:` keys. Home Assistant supports **labeled** keys ([docs](https://www.home-assistant.io/docs/configuration/splitting_configuration/#example-combine-include_dir_merge_list-with-automationsyaml)):

```yaml
# YAML / repo-managed automations (deploy lands files here)
automation manual: !include_dir_merge_list automations/

# Automations created in the UI (keep your existing file)
automation ui: !include automations.yaml
```

Labels `manual` and `ui` are arbitrary. If you currently have only `automation: !include automations.yaml`, replace that line with the two lines above.

## Template sensors (weather)

Pick your weather entity id (e.g. `weather.open_meteo`) and replace every occurrence in [`templates/reterminal_epaper.yaml`](templates/reterminal_epaper.yaml).

After reload, check **Developer Tools → States** for:

- `sensor.weather_h0_temperature`, `sensor.weather_h1_temperature`, `sensor.weather_h2_temperature`
- `sensor.weather_h0_precipitation`, …
- `sensor.weather_h0_condition`, …

If sensors stay `unknown`, confirm your template uses **`triggers:`** / **`actions:`** and **`- action: weather.get_forecasts`** (see [Template integration](https://www.home-assistant.io/integrations/template/)).
