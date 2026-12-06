# Changelog

## 1.1

- **Fast 500 ms polling while open**: connected panel demand leases (`500 ms` active polling while the panel is open, returning to `10 s` when closed), toggleable from Settings.
- **Dynamic SBS battery modules (`0..N`)**: automatically detects connected SBS050 packs from telemetry; hides the module grid and `Batt` tab when no packs are present.
- **Dedicated `24h` history tab**: 5-minute rolling 24-hour ring buffer (`~/.cache/sungrow-desk/history.json`) with interactive `PV` / `Home` / `Bat %` series toggles and summary cards.
- **Desktop notifications**: native Omarchy notifications for inverter fault/derating, off-grid/blackout transitions, and low battery threshold, each with its own toggle.
- **Single-row tab bar & unified `Settings` tab**: concise tabs (`Flows`, `24h`, `Batt`, `Prod`, `Bank`, `Grid`, `Energy`, `Settings`) with in-UI IP/Port editor, polling/notification toggles, and collapsed Inverter + EMS read-only details.

## 1.0

- Self-contained Omarchy shell plugin (`service` + `bar-widget`) installable via `omarchy plugin add`.
- Read-only local Modbus TCP collector (`FC03` / `FC04`) for Sungrow SH series inverters and optional SBS050-V11 battery packs, with `omarchy bar set` and `config.env` configuration support.
- Live bar summary (`PV · Home · Bat`) and 8-tab keyboard-driven popout panel (`Flows`, `Batteries`, `Production`, `Bank`, `Grid & Home`, `Energy`, `Technical`, `Settings`).
- Graphical cumulative `Energy` flow view (`Today` / `Lifetime`) with PV allocation, home supply mix, self-sufficiency, self-consumption, and net grid balance.
- Panel header showing release version (`v1.0`) and elapsed seconds since the last data update.
