"""Runtime configuration loader for Sungrow Desk (env vars + ~/.config/sungrow-desk/config.env)."""
import os
from pathlib import Path

DEFAULT_CONFIG_PATH = Path.home() / '.config' / 'sungrow-desk' / 'config.env'


def _load_env_file(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    try:
        lines = path.read_text(encoding='utf-8').splitlines()
    except OSError:
        return values
    for raw in lines:
        line = raw.strip()
        if not line or line.startswith('#') or '=' not in line:
            continue
        key, val = line.split('=', 1)
        key = key.strip()
        val = val.strip()
        if len(val) >= 2 and val[0] == val[-1] and val[0] in ("'", '"'):
            val = val[1:-1]
        if key:
            values[key] = val
    return values


def _get(name: str, file_env: dict[str, str], default: str = '') -> str:
    if name in os.environ:
        return os.environ[name].strip()
    if name in file_env:
        return file_env[name].strip()
    return default


def _parse_int(value: str, default: int, lo: int, hi: int) -> int:
    try:
        parsed = int(value)
    except ValueError:
        return default
    return parsed if lo <= parsed <= hi else default


def _parse_units(value: str) -> tuple[int, ...]:
    if not value:
        return ()
    units = []
    for part in value.split(','):
        part = part.strip()
        if not part:
            continue
        try:
            u = int(part)
        except ValueError:
            continue
        if 1 <= u <= 247 and u not in units:
            units.append(u)
    return tuple(units)


_cfg_path = Path(os.environ.get('SUNGROW_CONFIG') or DEFAULT_CONFIG_PATH)
_file_env = _load_env_file(_cfg_path)

_host = _get('SUNGROW_HOST', _file_env, '')
_port = _parse_int(_get('SUNGROW_PORT', _file_env, '502'), 502, 1, 65535)

HOST = (_host, _port)
UNIT_ID = _parse_int(_get('SUNGROW_UNIT_ID', _file_env, '1'), 1, 1, 247)
SBS_UNITS = _parse_units(_get('SUNGROW_SBS_UNITS', _file_env, '5,6,7,8'))
