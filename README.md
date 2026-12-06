# Sungrow Desk for Omarchy

An [Omarchy](https://omarchy.org) shell plugin (`sungrow.desk`) for real-time local monitoring of a **Sungrow SH series** hybrid inverter (e.g. SHx.0RS / SHx.0RT) and optional **SBS050-V11** battery packs via **read-only local Modbus TCP**.

Fully local: no cloud connection, no external Python dependencies, and no separate system service to manage.

---

## UI Preview

### Bar Widget

![Omarchy bar widget](docs/screenshots/bar-widget.png)

### Power Flows

![Power flows tab](docs/screenshots/01-flows.png)

### Panel Tabs

| Individual Batteries | Production (MPPT) |
| --- | --- |
| ![Individual batteries](docs/screenshots/02-batteries.png) | ![Production](docs/screenshots/03-production.png) |

| Battery Bank | Grid & Home |
| --- | --- |
| ![Battery bank](docs/screenshots/04-bank.png) | ![Grid and home](docs/screenshots/05-grid.png) |

| Energy (Today / Total) | Technical |
| --- | --- |
| ![Energy](docs/screenshots/06-energy.png) | ![Technical](docs/screenshots/07-technical.png) |

| Settings (Read-only) | |
| --- | --- |
| ![Settings](docs/screenshots/08-settings.png) | |

---

## How It Works

`sungrow.desk` bundles both the background telemetry collector and the bar UI inside a single Omarchy shell plugin:

1. **Background service (`Service.qml` → `collector/collector.py`)**
   - Started automatically by `omarchy-shell` as a single background process (`python3 -B collector/collector.py`).
   - Keeps one persistent, serialized Modbus TCP connection to the inverter's **WiNet-S / WiNet-S2** module (or Ethernet port) on port `502`.
   - **Read-only**: sends only Modbus `FC03` (Holding Registers) and `FC04` (Input Registers); never writes to the inverter.
   - **Contiguous register batching**: groups adjacent registers (up to 125 words) and falls back to single-register reads if a block is rejected.
   - **Dual-rate polling**: updates active foreground sensors every `500 ms` and sweeps the full register map in the background every `10 s`, with a `12 ms` spacing between requests to avoid overloading the WiNet-S.
   - Computes derived metrics (MPPT power, battery charge/discharge, grid import/export, consumed energy, inverter state and model labels) and updates `~/.cache/sungrow-desk/live.json` atomically.

2. **Bar widget and panel (`BarWidget.qml`, `Panel.qml`, `Model.js`)**
   - **`BarWidget.qml`**: watches `~/.cache/sungrow-desk/live.json` and displays `PV · Home · Bat % power` in the bar, flagging missing configuration, stale data, or connection loss.
   - **`Panel.qml`**: 8-tab popout panel with a live power flow diagram, individual SBS050 pack telemetry, graphical cumulative energy flows (Today / Lifetime), MPPT, grid, diagnostics, and read-only EMS settings.
   - **Keyboard shortcuts**: `1`–`8` switch tabs, `h` / `l` cycle tabs, `t` toggles Today / Lifetime on the Energy tab, `r` refreshes, `Esc` closes.

---

## Architecture

```mermaid
flowchart LR
    subgraph LAN["Local Network (LAN)"]
        INV["Sungrow Inverter (SH series)<br/>+ WiNet-S / WiNet-S2<br/>Modbus TCP :502"]
        BAT["SBS050-V11 Battery Packs<br/>(optional, FC04 reg. 10740)"]
        BAT --- INV
    end

    subgraph HOST["Linux Host running Omarchy"]
        CFG["Configuration<br/>shell.json (omarchy bar set)<br/>or ~/.config/sungrow-desk/config.env"]

        subgraph SHELL["omarchy-shell (Quickshell) · ~/.config/omarchy/plugins/sungrow.desk"]
            SVC["Service.qml<br/>Manages single collector process"]
            BAR["BarWidget.qml<br/>FileView + 2 s timer"]
            PANEL["Panel.qml + Model.js<br/>Flow Canvas + 8 tabs"]
            BAR --> PANEL
        end

        subgraph PY["python3 -B collector/collector.py"]
            COL["500 ms / 10 s Scheduler<br/>Contiguous batching"]
            MOD["read_sensors.py + sbs.py<br/>FC03 / FC04 only (read-only)"]
            DER["sungrow_derived.py<br/>Derived metrics & enums"]
            COL --> MOD
            MOD --> DER
        end

        CACHE["~/.cache/sungrow-desk/live.json<br/>(atomic snapshot)"]
    end

    CFG -. "CLI args / env" .-> SVC
    SVC -- "spawns" --> PY
    MOD <-- "TCP :502 (FC03/FC04)" --> INV
    DER -- "tmp + rename" --> CACHE
    CACHE -- "watchChanges" --> BAR
```

---

## Enabling Static IP and Modbus TCP on Sungrow

Your **WiNet-S / WiNet-S2** module (or inverter LAN port) must have a **fixed LAN IP** and **Modbus TCP port 502** enabled (often disabled by default on recent firmware). Your PC and inverter must be on the same LAN (or routable subnets with TCP port `502` open).

### 1. Open the WiNet-S / WiNet-S2 Local Web Interface

- **Already on your LAN:** find the dongle's current IP in your router's DHCP table (often listed as `espressif` or `WiNet-S`) and open `http://<WINET_IP>`.
- **Direct hotspot:** press the multifunction button on the WiNet-S **3 times quickly**, connect to the `SG-WiNet-S...` Wi-Fi network (or use **iSolarCloud** -> *Support / Local Access* via QR code), and open `http://11.11.11.1` (or `http://192.168.12.1` on some firmware versions).

Log in with the local admin/installer account (check your dongle manual or installer label if credentials were changed).

### 2. Set a Fixed IP

- **Recommended (router):** add a DHCP reservation for the WiNet-S MAC address on your router.
- **Alternative (on the WiNet-S):** go to **Network Settings** (*Ethernet/LAN* or *WLAN*), switch from **DHCP** to **Static IP**, configure IP / Subnet Mask / Gateway / DNS for your LAN, and save.

### 3. Enable Modbus TCP (Port 502) and Check the Unit ID

1. Go to **System** -> **Port Parameters** (or **Forwarding / Transfer Configuration**, depending on firmware).
2. Enable **Modbus TCP** on port **`502`**.
   - *Alternative via iSolarCloud (installer/O&M account):* **Settings** -> **Communication Parameters** -> communication module -> enable **Modbus TCP (port 502)**.
3. If your firmware has an **IP Whitelist**, add your Linux host's IP or disable filtering on a trusted LAN.
4. Check **Device -> Device List** for the inverter's Modbus **Unit ID / Slave ID** (usually `1`, sometimes another ID on multi-device/RS485 setups) and save.

### 4. Test Connectivity

Replace `192.0.2.10` with your inverter's LAN IP (and `1` with your Unit ID if different):

```bash
# Verify TCP port 502 is open
nc -zv -w 3 192.0.2.10 502

# Test reading two registers (device code and DC power)
python3 -B ~/.config/omarchy/plugins/sungrow.desk/collector/data/read_sensors.py \
  --host 192.0.2.10 --unit-id 1 sg_dev_code sg_total_dc_power
```

If `nc` succeeds but `read_sensors.py` times out or returns a Modbus exception, check `--unit-id` against the WiNet-S device list.

---

## Requirements

- **Omarchy** (`omarchy-shell` / Quickshell)
- **Python 3.10+** (standard library only)

---

## Installation

Install and enable the plugin in one command:

```bash
omarchy plugin add https://github.com/myusernameisze/sungrow-desk.git --enable
```

### Configuration

Configure your inverter parameters using the Omarchy CLI:

```bash
# Required: LAN IP of the inverter / WiNet-S module
omarchy bar set sungrow.desk host 192.0.2.10

# Optional (shown with their default values):
omarchy bar set sungrow.desk port 502 --json
omarchy bar set sungrow.desk unitId 1 --json
omarchy bar set sungrow.desk sbsUnits "5,6,7,8"
```

> If you do not have **SBS050-V11** battery packs (or have fewer packs), set `omarchy bar set sungrow.desk sbsUnits ""` or list only your active Unit IDs (e.g. `"5,6"`).

#### Alternative: `~/.config/sungrow-desk/config.env`

If you track `~/.config/omarchy/shell.json` in dotfiles and prefer to keep your local inverter IP outside `shell.json`, copy `config.env.example` to `~/.config/sungrow-desk/config.env` (`chmod 600`) and edit it:

```ini
SUNGROW_HOST=192.0.2.10
SUNGROW_PORT=502
SUNGROW_UNIT_ID=1
SUNGROW_SBS_UNITS=5,6,7,8
```

Settings passed via `omarchy bar set` override `config.env`.

### Update

```bash
omarchy plugin update sungrow.desk
```

### Troubleshooting

```bash
# Check widget status via Omarchy IPC
omarchy-shell sungrow.desk status

# Verify the collector process is running
pgrep -af "sungrow.desk/collector/collector.py"

# Inspect the live cache snapshot
jq '{updated, error, keys: (.values | length), pv: .values.sg_total_dc_power, soc: .values.sg_battery_level}' \
  ~/.cache/sungrow-desk/live.json

# List all supported inverter registers
python3 -B ~/.config/omarchy/plugins/sungrow.desk/collector/data/read_sensors.py --list
```

### Uninstall

```bash
omarchy plugin remove sungrow.desk
rm -rf ~/.cache/sungrow-desk ~/.config/sungrow-desk
```

---

## License

GNU General Public License v2.0 (GPL-2.0). See [LICENSE](LICENSE).
