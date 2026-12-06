"""CLI control helper for Sungrow Desk (demand leases and local config updates)."""
import os
from pathlib import Path
import re
import sys

from data.config import DEFAULT_CONFIG_PATH, SBS_UNITS
from demand import PANEL, declare

_HOST_RE = re.compile(r'^[A-Za-z0-9.:_-]{0,253}$')


def _tab_keys(tab: str) -> frozenset[str]:
    packs = {f'sbs_{u}' for u in SBS_UNITS}
    mapping = {
        'flows': PANEL | {'sg_mppt1_power', 'sg_mppt2_power', 'sg_battery_export_power_raw', 'sg_phase_a_voltage', 'sg_grid_frequency', 'sg_inverter_temperature'} | packs,
        'batt': PANEL | packs,
        'prod': PANEL | {'sg_mppt1_power', 'sg_mppt2_power'},
        'bank': PANEL | {'sg_battery_voltage', 'sg_battery_current', 'sg_battery_temperature', 'sg_battery_state_of_health', 'uid_battery_capacity_high_precision'},
        'grid': PANEL | {'sg_import_power', 'sg_export_power', 'sg_meter_active_power', 'sg_phase_a_voltage', 'sg_grid_frequency', 'sg_power_factor'},
        'energy': PANEL | {'sg_daily_pv_generation', 'sg_daily_direct_energy_consumption', 'sg_daily_consumed_energy', 'sg_daily_battery_charge', 'sg_daily_battery_discharge', 'sg_daily_exported_energy', 'sg_daily_imported_energy'},
    }
    return frozenset(mapping.get(tab, PANEL | {'sg_inverter_temperature', 'uid_sg_running_state_raw'}))


def _parse_set_args(args: list[str]) -> dict[str, str]:
    flag_map = {
        '--host': 'SUNGROW_HOST',
        '--port': 'SUNGROW_PORT',
        '--fast-polling': 'SUNGROW_FAST_POLLING',
        '--notify-fault': 'SUNGROW_NOTIFY_FAULT',
        '--notify-offgrid': 'SUNGROW_NOTIFY_OFFGRID',
        '--notify-low-bat': 'SUNGROW_NOTIFY_LOW_BATTERY',
    }
    updates: dict[str, str] = {}
    i = 0
    while i < len(args):
        arg = args[i]
        if '=' in arg and arg.split('=', 1)[0] in flag_map:
            flag, val = arg.split('=', 1)
            key = flag_map[flag]
        elif arg in flag_map and i + 1 < len(args):
            key = flag_map[arg]
            val = args[i + 1]
            i += 1
        else:
            sys.exit(f'Unknown or incomplete argument: {arg}')
        val = val.strip()
        if key == 'SUNGROW_HOST':
            if not _HOST_RE.match(val):
                sys.exit('Invalid host format')
        elif key == 'SUNGROW_PORT':
            if val == '':
                val = '502'
            else:
                try:
                    port_num = int(val)
                except ValueError:
                    sys.exit('Invalid port number')
                if not 1 <= port_num <= 65535:
                    sys.exit('Port out of range (1-65535)')
                val = str(port_num)
        else:
            if val not in ('0', '1'):
                sys.exit(f'Invalid boolean flag value for {key}: {val}')
        updates[key] = val
        i += 1
    return updates


def update_config_file(updates: dict[str, str], path: Path = DEFAULT_CONFIG_PATH):
    if not updates:
        return
    try:
        lines = path.read_text(encoding='utf-8').splitlines()
    except FileNotFoundError:
        lines = []

    seen: set[str] = set()
    out: list[str] = []
    for raw in lines:
        stripped = raw.strip()
        if stripped and not stripped.startswith('#') and '=' in stripped:
            key = stripped.split('=', 1)[0].strip()
            if key in updates:
                out.append(f'{key}={updates[key]}')
                seen.add(key)
                continue
        out.append(raw)

    for key, val in updates.items():
        if key not in seen:
            out.append(f'{key}={val}')

    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    os.chmod(path.parent, 0o700)
    tmp = path.with_suffix(f'.{os.getpid()}.tmp')
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, 'w', encoding='utf-8') as f:
        f.write('\n'.join(out) + '\n')
    os.chmod(tmp, 0o600)
    tmp.replace(path)


def main():
    args = sys.argv[1:]
    if not args:
        sys.exit('Usage: ctl.py <lease <tab>|unlease|set ...>')
    cmd = args[0]
    if cmd == 'lease':
        tab = args[1] if len(args) > 1 else 'flows'
        declare('panel', _tab_keys(tab))
    elif cmd == 'unlease':
        declare('panel', ())
    elif cmd == 'set':
        updates = _parse_set_args(args[1:])
        cfg_path = Path(os.environ.get('SUNGROW_CONFIG') or DEFAULT_CONFIG_PATH)
        update_config_file(updates, cfg_path)
    else:
        sys.exit(f'Unknown command: {cmd}')


if __name__ == '__main__':
    main()
