# Sungrow Desk for Omarchy

An [Omarchy](https://omarchy.org) (Quickshell) bar plugin and local Python collector for real-time monitoring of a **Sungrow SH series** hybrid inverter (e.g. SHx.0RS / SHx.0RT) and optional **SBS050-V11** battery packs via **read-only local Modbus TCP**.

No cloud, no API keys, no external Python dependencies: all telemetry stays on your LAN.

---

## UI Preview

*(Screenshots rendered using synthetic demo telemetry.)*

### Omarchy Bar Widget

![Omarchy bar widget](docs/screenshots/bar-widget.png)

### Power Flows

![Power flows tab](docs/screenshots/01-flows.png)

### Additional Panel Tabs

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

The application consists of two components decoupled through a local JSON cache:

1. **Python Collector (`collector/collector.py`)** managed by a `systemd --user` service:
   - Maintains a single persistent, serialized TCP connection to the inverter's **WiNet-S / WiNet-S2** communication module (or LAN port) on Modbus TCP port `502`.
   - **Enforced read-only scope**: only sends Modbus **FC03** (Holding Registers) and **FC04** (Input Registers) requests, validating unit ID, register count, and response headers. No write commands are implemented.
   - **Contiguous register batching**: groups only adjacent documented registers (never spanning gaps) up to the 125-word Modbus limit; if the device rejects a block, it automatically isolates individual registers on the next cycle.
   - **Dual-rate polling**: updates foreground sensors every `500 ms` (via short-lived demand leases in `$XDG_RUNTIME_DIR/sungrow-desk`) and sweeps the remaining catalog in the background every `10 s`, with a `12 ms` gap between serialized requests to avoid overloading the WiNet-S.
   - Computes derived metrics (MPPT power, battery charge/discharge flows, grid import/export, daily and lifetime consumed energy, inverter state and device model enums) and atomically writes the snapshot to `~/.cache/sungrow-desk/live.json` (`0600` permissions inside a `0700` directory).

2. **Omarchy Plugin (`plugin/`, ID `sungrow.desk`)**:
   - **`BarWidget.qml`**: watches `~/.cache/sungrow-desk/live.json` via `FileView` (with a `2 s` fallback refresh timer) and displays a live bar summary: `PV · Home · Bat % power`. Automatically flags stale data or an unreachable inverter.
   - **`Panel.qml` + `Model.js`**: 8-tab popout panel featuring a 2D Canvas power flow diagram, individual SBS050 battery pack cards, daily/lifetime energy balance, MPPT metrics, grid/home overview, firmware diagnostics, and read-only EMS settings.
   - **Keyboard shortcuts in the panel**: `1`–`8` to jump to a tab, `h` / `l` to cycle tabs, `r` to refresh, `Esc` to close.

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
        CFG["~/.config/sungrow-desk/config.env<br/>(IP, port, Unit ID, SBS units · 0600)"]

        subgraph SVC["systemd --user · sungrow-desk.service"]
            COL["collector.py<br/>500 ms / 10 s Scheduler<br/>Contiguous batching"]
            MOD["read_sensors.py + sbs.py<br/>FC03 / FC04 only (read-only)"]
            DER["sungrow_derived.py<br/>Derived metrics & enums"]
            COL --> MOD
            MOD --> DER
        end

        CACHE["~/.cache/sungrow-desk/live.json<br/>(atomic write · 0600)"]

        subgraph SHELL["omarchy-shell (Quickshell)"]
            BAR["BarWidget.qml<br/>FileView + 2 s timer"]
            PANEL["Panel.qml + Model.js<br/>Flow Canvas + 8 tabs"]
            BAR --> PANEL
        end
    end

    CFG -. "EnvironmentFile" .-> SVC
    MOD <-- "TCP :502 (FC03/FC04)" --> INV
    DER -- "tmp + rename" --> CACHE
    CACHE -- "watchChanges" --> BAR
```

---

## Enabling Static IP and Modbus TCP on Sungrow

To poll telemetry locally, your **WiNet-S / WiNet-S2** module (or inverter Ethernet port) needs a **fixed LAN IP** and **Modbus TCP port 502** enabled (often disabled by default on recent firmware).

> **Note**: Your Omarchy host and the inverter must be on the same local network (or routable subnets with TCP port `502` allowed).

### 1. Access the WiNet-S / WiNet-S2 Local Web Interface

Connect using either method:

- **Via LAN / router (if already connected to your home network):**
  1. Look up the WiNet-S module's current IP address in your router's DHCP client list (often listed as `espressif` or `WiNet-S`).
  2. Open `http://<CURRENT_WINET_IP>` in a browser.
- **Via the WiNet-S local hotspot:**
  1. Press the multifunction button on the WiNet-S dongle **3 times quickly** to enable its local Access Point.
  2. Connect your phone or laptop to the temporary Wi-Fi network `SG-WiNet-S...` (or use the **iSolarCloud** app -> *Support / Local Access* by scanning the dongle's QR code).
  3. Open `http://11.11.11.1` in your browser (on some firmware versions `http://192.168.12.1`).

Sign in with the local admin/installer account of the WiNet-S module (default credentials vary by firmware and region; check your dongle manual or installer label if changed).

### 2. Assign a Fixed LAN IP

You have two equivalent options:

- **Recommended — DHCP reservation on your router:** bind a static IP to the WiNet-S MAC address in your router's DHCP settings. This avoids locking yourself out of the dongle if your subnet changes.
- **Alternative — Static IP on the WiNet-S:**
  1. In the WiNet-S web interface, go to **Network Settings** (*Ethernet/LAN* or *WLAN*).
  2. Switch from **DHCP** to **Static IP** and enter an IP, Subnet Mask, Gateway, and DNS matching your LAN.
  3. Save and reconnect at the new IP address.

### 3. Enable Modbus TCP (Port 502) and Check Unit ID

1. In the WiNet-S web interface, navigate to **System** -> **Port Parameters** (or **Forwarding / Transfer Configuration**, depending on firmware version).
2. Find **Modbus TCP** / **Port 502** and set it to **Enable / Open**.
   - *Alternative via the iSolarCloud app (with an installer/O&M account):* **Settings** -> **Communication Parameters** -> communication module -> enable **Modbus TCP (port 502)**.
3. **IP Whitelist (if present on your firmware):** add your Linux host's LAN IP to the allowlist, or disable IP filtering if your local network is trusted.
4. **Check the Modbus Unit ID (Slave ID):** open **Device -> Device List** in the WiNet-S UI and note the inverter's Modbus address. On most setups it is **`1`**; on some multi-device or RS485 setups it may differ (set it via `SUNGROW_UNIT_ID`).
5. Save your changes.

### 4. Verify Connectivity from Linux

Replace `192.0.2.10` with your inverter's real LAN IP:

```bash
# Check that TCP port 502 is reachable
nc -zv -w 3 192.0.2.10 502

# Test reading two read-only registers (device code & DC power)
SUNGROW_HOST=192.0.2.10 SUNGROW_UNIT_ID=1 \
  python3 collector/data/read_sensors.py sg_dev_code sg_total_dc_power
```

If `nc` succeeds but `read_sensors.py` times out or returns a Modbus exception, double-check `SUNGROW_UNIT_ID` in the WiNet-S device list.

---

## Requirements

- **Omarchy** with `omarchy-shell` (Quickshell)
- **Python 3.10+** (standard library only, zero pip packages required)
- **systemd** user instance (`systemctl --user`)

---

## Installation

### Quick Install

```bash
git clone <REPO_URL> sungrow-desk
cd sungrow-desk
./install.sh
```

The installer copies:
- the collector to `~/.local/share/sungrow-desk/collector/`
- the Omarchy plugin to `~/.config/omarchy/plugins/sungrow.desk/` (validated via `omarchy plugin validate`)
- the systemd user unit to `~/.config/systemd/user/sungrow-desk.service`
- a starter config file to `~/.config/sungrow-desk/config.env` (`0600` permissions, only if it does not already exist)

### Configuration & Startup

1. Edit `~/.config/sungrow-desk/config.env` with your inverter details:

   ```ini
   SUNGROW_HOST=192.0.2.10
   SUNGROW_PORT=502
   SUNGROW_UNIT_ID=1
   SUNGROW_SBS_UNITS=5,6,7,8
   ```

   > If you do not have **SBS050-V11** battery modules (or have a different count), set `SUNGROW_SBS_UNITS=` empty or list only your active Unit IDs (e.g. `5,6`).

2. Enable and start the collector service:

   ```bash
   systemctl --user enable --now sungrow-desk.service
   ```

3. Rescan Omarchy plugins and enable the bar widget:

   ```bash
   omarchy-shell shell rescanPlugins
   omarchy plugin enable sungrow.desk --section right
   ```

   *(Alternatively, place it with `omarchy bar put sungrow.desk --section right`.)*

### Verification & Troubleshooting

```bash
# Check collector service status
systemctl --user status sungrow-desk.service

# Stream logs (network / Modbus errors)
journalctl --user -u sungrow-desk.service -f

# Inspect the local live snapshot
jq '{updated, keys: (.values | length), pv: .values.sg_total_dc_power, soc: .values.sg_battery_level}' \
  ~/.cache/sungrow-desk/live.json

# List all supported inverter registers
python3 ~/.local/share/sungrow-desk/collector/data/read_sensors.py --list
```

### Uninstall

```bash
omarchy plugin disable sungrow.desk
systemctl --user disable --now sungrow-desk.service
rm -rf ~/.local/share/sungrow-desk \
       ~/.config/omarchy/plugins/sungrow.desk \
       ~/.config/systemd/user/sungrow-desk.service \
       ~/.cache/sungrow-desk
# Optional: remove local configuration
# rm -rf ~/.config/sungrow-desk
systemctl --user daemon-reload
```

---

## Repository Structure

```text
sungrow-desk/
├── LICENSE                         # GNU GPL v2.0 license
├── README.md
├── config.env.example              # Configuration template (no real IPs)
├── install.sh                      # User-level install script
├── docs/
│   └── screenshots/                # UI previews (synthetic demo data)
├── systemd/
│   └── sungrow-desk.service        # systemd --user service unit
├── collector/
│   ├── collector.py                # Modbus TCP daemon & dual-rate scheduler
│   ├── demand.py                   # Foreground sensor leases (500 ms)
│   ├── flow_model.py               # Catalog & cache presentation model
│   ├── overviews.py                # Summary view definitions
│   └── data/
│       ├── config.py               # Env + ~/.config/sungrow-desk/config.env loader
│       ├── read_sensors.py         # Read-only Modbus TCP client (FC03/FC04)
│       ├── sbs.py                  # SBS050-V11 battery pack reader (FC04)
│       ├── registers.json          # Sungrow register map
│       ├── sungrow_derived.py      # Derived metrics & enum decoders
│       └── derived_metadata.json   # Derived metric dependency metadata
└── plugin/
    ├── manifest.json               # Omarchy plugin manifest (id: sungrow.desk)
    ├── BarWidget.qml               # Omarchy bar widget & FileView watcher
    ├── Panel.qml                   # 8-tab popout panel & power flow Canvas
    └── Model.js                    # Pure JS formatting & UI presentation model
```

---

## Security & Privacy

- **Read-only Modbus**: `read_sensors.py` only permits function codes `3` and `4`; `sbs.py` only permits function code `4`. No write operations exist in the codebase.
- **Restricted permissions**: the systemd unit enforces `UMask=0077` and `NoNewPrivileges=true`; both `~/.cache/sungrow-desk/live.json` and `~/.config/sungrow-desk/config.env` are owner-readable only.
- **Safe QML text rendering**: all `Text` elements enforce `textFormat: Text.PlainText` to prevent rich-text/markup injection from telemetry values.
- **No secrets in git**: your inverter IP lives exclusively in `~/.config/sungrow-desk/config.env` (excluded via `.gitignore`).

---

## License

Distributed under the **GNU General Public License v2.0 (GPL-2.0)**. See [LICENSE](LICENSE) for the full text.
