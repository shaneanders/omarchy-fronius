# Fronius for Omarchy

An [Omarchy](https://omarchy.org) bar widget showing live stats from a Fronius
inverter on your local network: battery charge in the bar, and a popup with
solar, battery, home and grid power, stored energy, battery temperature, and an
estimate of when the battery will be full or reach its reserve.

![Fronius widget](preview.png)

It is **read-only**. It only sends `GET` requests to the inverter's Solar API
and cannot change any inverter setting.

## Requirements

- Omarchy with the Quattro shell (plugin support).
- A Fronius inverter with the **Solar API** enabled, reachable over plain HTTP
  from your machine. It has been used with a Primo GEN24 Plus with a battery;
  other Fronius inverters that serve Solar API v1 should work, minus the
  battery readings if there is no battery.

To enable the Solar API, open the inverter's web interface and go to
**Communication → Solar API**, then switch it on. It needs no login, but it is
unauthenticated and unencrypted, so only enable it on a network you trust.

There are no other dependencies: no services, installers, background
processes, or privileged steps.

## Install

```bash
omarchy plugin add https://github.com/shaneanders/omarchy-fronius.git --enable
```

Then left-click the widget in the bar. On first open it shows the settings page:
enter the inverter's IP address or hostname and, optionally, the battery's
minimum charge (reserve %) as set on the inverter, so the discharge estimate
counts down to the reserve rather than to 0%.

To move it in the bar:

```bash
omarchy bar move io.github.shaneanders.fronius --after omarchy.clock
```

## Remove

```bash
omarchy plugin remove io.github.shaneanders.fronius
```

## Usage

| Action | Effect |
|---|---|
| Left click | Open or close the popup |
| Middle click | Refresh now |
| Right click | Show or hide the charge percentage beside the icon |
| `r` / `s` / `Esc` in the popup | Refresh / settings / back or close |

From a script or keybinding:

```bash
omarchy-shell io.github.shaneanders.fronius toggle   # also: open, close, refresh, togglePercentage
```

## Settings

Settings are stored in this widget's entry in the bar's `shell.json` and can all
be edited from the popup, except `pollSeconds`:

```json
{ "id": "io.github.shaneanders.fronius", "host": "192.168.1.50", "reservePercent": 5, "showPercentage": false, "pollSeconds": 30 }
```

| Key | Default | Meaning |
|---|---|---|
| `host` | none | Inverter IP or hostname, optionally with `:port` |
| `reservePercent` | `0` | Battery minimum charge set on the inverter |
| `showPercentage` | `false` | Show the charge beside the bar icon |
| `pollSeconds` | `30` | How often to poll the inverter (minimum 5) |

## Data source

The widget polls two Solar API v1 endpoints:

- `/solar_api/v1/GetPowerFlowRealtimeData.fcgi` for power flow and battery charge
- `/solar_api/v1/GetStorageRealtimeData.cgi?Scope=System` for capacity,
  temperature and battery model (optional; the widget works without it)

The time estimate uses battery power averaged over the last five minutes, so it
doesn't jump with every kettle or passing cloud.

## Development

```bash
scripts/check-manifest.sh   # manifest and repository layout checks
scripts/lint-qml.sh         # qmllint against the installed Omarchy shell
omarchy plugin validate .
```

CI runs both scripts on every push and pull request. To release, bump `version`
in `manifest.json`, commit, and push a matching tag (`git tag v1.0.1 && git push --tags`).
The release workflow fails if the tag and manifest version disagree.

## License

[MIT](LICENSE)
