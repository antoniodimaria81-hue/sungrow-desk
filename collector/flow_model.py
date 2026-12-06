"""Read-only presentation model for the decoded Sungrow cache."""
from dataclasses import dataclass
from pathlib import Path
from datetime import datetime
import json
import math

CATALOG = Path(__file__).resolve().parent / 'data' / 'registers.json'
CACHE = Path.home() / '.cache/sungrow-desk/live.json'
# Positive direction = towards the shared node. No source/sink matching.
LEGS = {'sg_total_dc_power': 1, 'sg_battery_power': 1, 'sg_load_power': -1, 'sg_battery_export_power_raw': -1}

# Keys are exact catalog IDs (sg_ prefix omitted unless the ID starts with uid_).
SECTIONS = {
('Produzione', 'Campo fotovoltaico'): '''total_dc_power|Potenza fotovoltaica in continua
mppt1_voltage|Tensione MPPT 1
mppt1_current|Corrente MPPT 1
mppt1_power|Potenza MPPT 1
mppt2_voltage|Tensione MPPT 2
mppt2_current|Corrente MPPT 2
mppt2_power|Potenza MPPT 2
pv_generating|Produzione fotovoltaica attiva''',
('Batteria', 'Stato dell’accumulo'): '''battery_level|Stato di carica
battery_temperature|Temperatura della batteria
battery_state_of_health|Stato di salute
uid_battery_capacity_high_precision|Capacità ad alta precisione
battery_voltage|Tensione della batteria
battery_current|Corrente della batteria''',
('Batteria', 'Carica e scarica'): '''battery_power|Potenza netta della batteria
battery_charging|Carica in corso
battery_discharging|Scarica in corso
battery_charging_power|Potenza di carica
battery_discharging_power|Potenza di scarica
battery_charging_power_signed|Potenza con segno positivo in carica
battery_discharging_power_signed|Potenza con segno positivo in scarica
bms_max_charging_current|Corrente massima di carica consentita dal BMS
bms_max_discharging_current|Corrente massima di scarica consentita dal BMS''',
('Rete e casa', 'Scambio con la rete'): '''battery_export_power_raw|Scambio netto con la rete (positivo in immissione)
import_power|Potenza prelevata
export_power|Potenza immessa
importing_power|Prelievo in corso
exporting_power|Immissione in corso
meter_active_power|Potenza attiva al contatore''',
('Rete e casa', 'Carichi e lato alternata'): '''load_power|Potenza dei carichi
positive_load_power|Carico positivo attivo
negative_load_power|Carico negativo attivo
grid_frequency|Frequenza di rete
phase_a_voltage|Tensione di fase A
phase_a_current|Corrente di fase A
phase_a_power|Potenza calcolata di fase A
total_active_power|Potenza attiva totale
reactive_power|Potenza reattiva
power_factor|Fattore di potenza''',
('Tecnica', 'Inverter e diagnostica'): '''device_type|Modello dell’inverter
inverter_state|Stato operativo
inverter_temperature|Temperatura dell’inverter
inverter_rated_output|Potenza nominale di uscita
dev_code|Codice del dispositivo
uid_sg_running_state_raw|Codice dello stato operativo
uid_power_flow_status|Registro di stato dei flussi
inverter_serial|Numero di serie dell’inverter''',
('Tecnica', 'Firmware e comunicazione'): '''version_1|Versione Sungrow
protocol_version|Versione del protocollo
arm_software|Versione software ARM
dsp_software|Versione software DSP
inverter_firmware_version|Firmware dell’inverter
communication_module_firmware_version|Firmware del modulo di comunicazione''',
('Impostazioni', 'Accumulo e riserva'): '''uid_sg_battery_min_soc|Limite minimo di carica
uid_sg_battery_max_soc|Limite massimo di carica
battery_reserved_soc_for_backup|Carica riservata al backup
battery_max_charge_power|Potenza massima di carica
battery_max_discharge_power|Potenza massima di scarica
battery_forced_charge_discharge_cmd_raw|Codice del comando di carica o scarica forzata
battery_forced_charge_discharge_power|Potenza di carica o scarica forzata''',
('Impostazioni', 'Controllo della potenza'): '''ems_mode_selection_raw|Modalità di gestione energetica (codice)
load_adjustment_mode_selection_raw|Modalità di regolazione dei carichi (codice)
load_adjustment_mode_enable_raw|Abilitazione della regolazione dei carichi (codice)
export_power_limit|Limite di immissione in rete
export_power_limit_mode_raw|Modalità del limite di immissione (codice)
apl_shutdown_on_zero_raw|Arresto APL a potenza zero (codice)'''}

for period, group in [('daily', 'Oggi'), ('total', 'Dall’avvio')]:
    names = {'pv_generation': 'Produzione fotovoltaica', 'exported_energy': 'Energia immessa in rete',
             'imported_energy': 'Energia prelevata dalla rete', 'consumed_energy': 'Energia consumata',
             'battery_charge': 'Energia caricata in batteria', 'battery_discharge': 'Energia scaricata dalla batteria',
             'battery_charge_from_pv': 'Carica della batteria da fotovoltaico', 'direct_energy_consumption': 'Consumo diretto',
             'pv_gen_battery_discharge': 'Produzione FV e scarica della batteria',
             ('exported_energy_from_PV' if period == 'daily' else 'exported_energy_from_pv'): 'Immissione da fotovoltaico'}
    SECTIONS['Energia', group] = '\n'.join(f'{period}_{k}|{v}' for k, v in names.items())

@dataclass(frozen=True)
class Sensor:
    title: str
    tab: str
    group: str
    unit: str
    raw: bool
    detail: str


def load_catalog():
    data = {r['id']: r for r in json.loads(CATALOG.read_text())}
    # Localized names are keyed by identifier, never register order.
    derived = json.loads(CATALOG.with_name('derived_metadata.json').read_text())
    result = {}
    for (tab, group), lines in SECTIONS.items():
        for line in lines.splitlines():
            key, title = line.split('|')
            uid = key if key.startswith('uid_') else 'sg_' + key
            if uid in data:
                r = data[uid]
                detail = ('Registro · unità {unit} · FC{fc:02} · indirizzo {address} (base 0)\n'
                          '{type} · registri: {count} · scala: {scale} · parole invertite: ').format(**r) + ('sì' if r['swap'] else 'no')
                unit = r['uom']
            else:
                d = derived[uid]
                detail = 'Indicatore calcolato · ingressi:\n' + '\n'.join(d['dependencies'])
                unit = d['unit'] or ''
            result[uid] = Sensor(title, tab, group, unit, uid in data, detail)
    if set(result) != data.keys() | derived.keys():
        raise ValueError('Catalogo non coerente con la mappa registri')
    return result


def number(v):
    return type(v) in (float, int) and -1e300 < v < 1e300 and math.isfinite(v)


def stamp(t):
    try:
        return datetime.fromtimestamp(t).strftime('%d/%m/%Y · %H:%M:%S') if number(t) and t > 0 else '—'
    except (ValueError, OverflowError, OSError):
        return '—'


def read_cache(path=CACHE):
    try:
        d = json.loads(path.read_bytes())
        if not isinstance(d, dict) or not all(isinstance(d.get(k), dict) for k in ('values', 'times')):
            raise ValueError()
        return d, ''
    except FileNotFoundError:
        return {}, 'In attesa della prima lettura'
    except (OSError, ValueError, RecursionError):
        return {}, 'Cache non leggibile'


@dataclass(frozen=True)
class Sample:
    value: object
    time: object
    state: str


def sample(d, uid, now):
    v, t = d.get('values', {}).get(uid), d.get('times', {}).get(uid)
    valid = number(v) or (uid not in LEGS and (isinstance(v, bool) or isinstance(v, str) and v.strip()))
    if not valid or (uid == 'sg_total_dc_power' and v < 0):
        return Sample(None, t, 'missing')
    if not number(t) or not 0 < t <= now:
        return Sample(v, t, 'undated')
    return Sample(v, t, 'stale' if now-t > (60 if uid in LEGS else 720) else 'fresh')


def direction(uid, s):
    return LEGS[uid] * ((s.value > 0) - (s.value < 0)) if s.state == 'fresh' else 0
