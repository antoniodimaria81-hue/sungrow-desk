# Sungrow Desk for Omarchy

An [Omarchy](https://omarchy.org) (Quickshell) bar plugin and local Python collector for real-time monitoring of a **Sungrow SH series** hybrid inverter (e.g. SHx.0RS / SHx.0RT) and optional **SBS050-V11** battery packs via **read-only local Modbus TCP**.

Fully local: no cloud connection and no external Python dependencies.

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

Sungrow Desk splits polling and UI into two components connected via a local JSON snapshot (`~/.cache/sungrow-desk/live.json`):

1. **Python collector (`systemd --user` service)**
   - Keeps a single persistent, serialized Modbus TCP connection to the inverter's **WiNet-S / WiNet-S2** module (or Ethernet port) on port `502`.
   - **Read-only**: sends only Modbus `FC03` (Holding Registers) and `FC04` (Input Registers); never writes to the inverter.
   - **Contiguous register batching**: groups adjacent registers (up to 125 words) and falls back to single-register reads if a block is rejected.
   - **Dual-rate polling**: updates active foreground sensors every `500 ms` and sweeps the full register map in the background every `10 s`, with a `12 ms` spacing between requests to avoid overloading the WiNet-S.
   - Computes derived metrics (MPPT power, battery charge/discharge, grid import/export, consumed energy, inverter state and model labels) and updates `~/.cache/sungrow-desk/live.json` atomically.

2. **Omarchy shell plugin (`sungrow.desk`)**
   - **`BarWidget.qml`**: watches `live.json` and displays `PV · Home · Bat % power` in the bar, flagging stale data or connection loss.
   - **`Panel.qml`**: 8-tab popout panel with a live power flow diagram, individual SBS050 pack telemetry, daily/lifetime energy table, MPPT, grid, diagnostics, and read-only EMS settings.
   - **Keyboard shortcuts**: `1`–`8` switch tabs, `h` / `l` cycle tabs, `r` refreshes, `Esc` closes.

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
        CFG["~/.config/sungrow-desk/config.env<br/>(IP, port, Unit ID, SBS units)"]

        subgraph SVC["systemd --user · sungrow-desk.service"]
            COL["collector.py<br/>500 ms / 10 s Scheduler<br/>Contiguous batching"]
            MOD["read_sensors.py + sbs.py<br/>FC03 / FC04 only (read-only)"]
            DER["sungrow_derived.py<br/>Derived metrics & enums"]
            COL --> MOD
            MOD --> DER
        end

        CACHE["~/.cache/sungrow-desk/live.json<br/>(atomic snapshot)"]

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

Replace `192.0.2.10` with your inverter's LAN IP:

```bash
# Verify TCP port 502 is open
nc -zv -w 3 192.0.2.10 502

# Test reading two registers (device code and DC power)
SUNGROW_HOST=192.0.2.10 SUNGROW_UNIT_ID=1 \
  python3 collector/data/read_sensors.py sg_dev_code sg_total_dc_power
```

If `nc` succeeds but `read_sensors.py` times out or returns a Modbus exception, verify `SUNGROW_UNIT_ID` in the WiNet-S device list.

---

## Requirements

- **Omarchy** (`omarchy-shell` / Quickshell)
- **Python 3.10+** (standard library only)
- **systemd** user instance (`systemctl --user`)

---

## Installation

```bash
git clone https://github.com/myusernameisze/sungrow-desk.git
cd sungrow-desk
./install.sh
```

`install.sh` installs the collector (`~/.local/share/sungrow-desk/collector`), the Omarchy plugin (`~/.config/omarchy/plugins/sungrow.desk`), the systemd user service (`~/.config/systemd/user/sungrow-desk.service`), and a starter `~/.config/sungrow-desk/config.env`.

### Configure and Start

1. Edit `~/.config/sungrow-desk/config.env`:

   ```ini
   SUNGROW_HOST=192.0.2.10
   SUNGROW_PORT=502
   SUNGROW_UNIT_ID=1
   SUNGROW_SBS_UNITS=5,6,7,8
   ```

   > If you do not have **SBS050-V11** battery modules (or have fewer packs), set `SUNGROW_SBS_UNITS=` empty or list only your active Unit IDs (e.g. `5,6`).

2. Start the collector service:

   ```bash
   systemctl --user enable --now sungrow-desk.service
   ```

3. Enable the widget in the Omarchy bar:

   ```bash
   omarchy-shell shell rescanPlugins
   omarchy plugin enable sungrow.desk --section right
   ```

   *(Or place it directly with `omarchy bar put sungrow.desk --section right`.)*

### Troubleshooting

```bash
# Service status and logs
systemctl --user status sungrow-desk.service
journalctl --user -u sungrow-desk.service -f

# Inspect the live cache snapshot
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
# Optional: also remove local config
# rm -rf ~/.config/sungrow-desk
systemctl --user daemon-reload
```

---

## License

GNU General Public License v2.0 (GPL-2.0). See [LICENSE](LICENSE).
