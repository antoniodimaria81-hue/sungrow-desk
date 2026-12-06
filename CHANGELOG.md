# Changelog

## 1.0

- Self-contained Omarchy shell plugin (`service` + `bar-widget`) installable via `omarchy plugin add`.
- Read-only local Modbus TCP collector (`FC03` / `FC04`) for Sungrow SH series inverters and optional SBS050-V11 battery packs, with `omarchy bar set` and `config.env` configuration support.
- Live bar summary (`PV · Home · Bat`) and 8-tab keyboard-driven popout panel (`Flows`, `Batteries`, `Production`, `Bank`, `Grid & Home`, `Energy`, `Technical`, `Settings`).
- Graphical cumulative `Energy` flow view (`Today` / `Lifetime`) with PV allocation, home supply mix, self-sufficiency, self-consumption, and net grid balance.
- Panel header showing release version (`v1.0`) and elapsed seconds since the last data update.
