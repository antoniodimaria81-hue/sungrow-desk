// Pure JS presentation model for Sungrow Desk (Omarchy / Quickshell)

var LEGS = {
    sg_total_dc_power: 1,
    sg_battery_power: 1,
    sg_load_power: -1,
    sg_battery_export_power_raw: -1
};

var MODULES = [5, 6, 7, 8];

var EMS_MODES = {
    0: "Autoconsumo",
    2: "Modalità forzata",
    3: "EMS esterno",
    4: "VPP"
};

var TABS = [
    { id: "flussi", label: "Flussi", title: "Flussi di potenza" },
    { id: "batterie", label: "Batterie", title: "Batterie individuali" },
    { id: "produzione", label: "Produzione", title: "Produzione" },
    { id: "banco", label: "Banco", title: "Banco batterie" },
    { id: "rete", label: "Rete e casa", title: "Rete e casa" },
    { id: "energia", label: "Energia", title: "Energia" },
    { id: "tecnica", label: "Tecnica", title: "Tecnica" },
    { id: "impostazioni", label: "Impostazioni", title: "Impostazioni" }
];

var UNITS = {
    sg_total_dc_power: "W",
    sg_mppt1_power: "W",
    sg_mppt1_voltage: "V",
    sg_mppt1_current: "A",
    sg_mppt2_power: "W",
    sg_mppt2_voltage: "V",
    sg_mppt2_current: "A",
    sg_battery_level: "%",
    uid_battery_capacity_high_precision: "kWh",
    sg_battery_state_of_health: "%",
    sg_battery_temperature: "°C",
    sg_battery_power: "W",
    sg_battery_voltage: "V",
    sg_battery_current: "A",
    sg_load_power: "W",
    sg_import_power: "W",
    sg_export_power: "W",
    sg_meter_active_power: "W",
    sg_battery_export_power_raw: "W",
    sg_phase_a_voltage: "V",
    sg_grid_frequency: "Hz",
    sg_power_factor: "",
    sg_inverter_temperature: "°C",
    sg_inverter_rated_output: "W",
    uid_sg_battery_min_soc: "%",
    uid_sg_battery_max_soc: "%",
    sg_battery_reserved_soc_for_backup: "%",
    sg_battery_max_charge_power: "W",
    sg_battery_max_discharge_power: "W",
    sg_export_power_limit: "W"
};

var OVERVIEW_SPECS = {
    produzione: {
        heading: "CAMPO FOTOVOLTAICO",
        primary: "sg_total_dc_power",
        caption: "Potenza in continua",
        cards: [
            {
                title: "MPPT 1",
                fields: [
                    { label: "Potenza", key: "sg_mppt1_power" },
                    { label: "Tensione", key: "sg_mppt1_voltage" },
                    { label: "Corrente", key: "sg_mppt1_current" }
                ]
            },
            {
                title: "MPPT 2",
                fields: [
                    { label: "Potenza", key: "sg_mppt2_power" },
                    { label: "Tensione", key: "sg_mppt2_voltage" },
                    { label: "Corrente", key: "sg_mppt2_current" }
                ]
            }
        ]
    },
    banco: {
        heading: "ACCUMULO",
        primary: "sg_battery_level",
        caption: "Carica riportata dall'inverter",
        cards: [
            {
                title: "Stato del banco",
                fields: [
                    { label: "Capacità", key: "uid_battery_capacity_high_precision" },
                    { label: "Salute", key: "sg_battery_state_of_health" },
                    { label: "Temperatura", key: "sg_battery_temperature" }
                ]
            },
            {
                title: "Scambio elettrico",
                fields: [
                    { label: "Potenza netta", key: "sg_battery_power" },
                    { label: "Tensione", key: "sg_battery_voltage" },
                    { label: "Corrente", key: "sg_battery_current" }
                ]
            }
        ]
    },
    rete: {
        heading: "CONSUMO ISTANTANEO",
        primary: "sg_load_power",
        caption: "Potenza dei carichi",
        cards: [
            {
                title: "Scambio con la rete",
                fields: [
                    { label: "Prelievo", key: "sg_import_power" },
                    { label: "Immissione", key: "sg_export_power" },
                    { label: "Contatore", key: "sg_meter_active_power" }
                ]
            },
            {
                title: "Qualità della rete",
                fields: [
                    { label: "Tensione", key: "sg_phase_a_voltage" },
                    { label: "Frequenza", key: "sg_grid_frequency" },
                    { label: "Fattore di potenza", key: "sg_power_factor" }
                ]
            }
        ]
    },
    tecnica: {
        heading: "IDENTITÀ INVERTER",
        primary: "sg_device_type",
        caption: "Modello rilevato",
        cards: [
            {
                title: "Funzionamento",
                fields: [
                    { label: "Stato", key: "sg_inverter_state" },
                    { label: "Temperatura", key: "sg_inverter_temperature" },
                    { label: "Potenza nominale", key: "sg_inverter_rated_output" }
                ]
            },
            {
                title: "Versioni installate",
                fields: [
                    { label: "Inverter", key: "sg_inverter_firmware_version" },
                    { label: "Comunicazione", key: "sg_communication_module_firmware_version" },
                    { label: "Protocollo", key: "sg_protocol_version" }
                ]
            }
        ]
    },
    impostazioni: {
        heading: "GESTIONE ENERGETICA",
        primary: "sg_ems_mode_selection_raw",
        caption: "Modalità EMS · sola lettura",
        cards: [
            {
                title: "Finestra di carica",
                fields: [
                    { label: "Minimo", key: "uid_sg_battery_min_soc" },
                    { label: "Massimo", key: "uid_sg_battery_max_soc" },
                    { label: "Riserva backup", key: "sg_battery_reserved_soc_for_backup" }
                ]
            },
            {
                title: "Limiti di potenza",
                fields: [
                    { label: "Carica", key: "sg_battery_max_charge_power" },
                    { label: "Scarica", key: "sg_battery_max_discharge_power" },
                    { label: "Immissione", key: "sg_export_power_limit" }
                ]
            }
        ]
    }
};

var ENERGY_ROWS = [
    { label: "Produzione fotovoltaica", daily: "sg_daily_pv_generation", total: "sg_total_pv_generation" },
    { label: "Consumo diretto", daily: "sg_daily_direct_energy_consumption", total: "sg_total_direct_energy_consumption" },
    { label: "Energia consumata", daily: "sg_daily_consumed_energy", total: "sg_total_consumed_energy" },
    { label: "Carica batteria", daily: "sg_daily_battery_charge", total: "sg_total_battery_charge" },
    { label: "Carica da FV", daily: "sg_daily_battery_charge_from_pv", total: "sg_total_battery_charge_from_pv" },
    { label: "Scarica batteria", daily: "sg_daily_battery_discharge", total: "sg_total_battery_discharge" },
    { label: "Immessa in rete", daily: "sg_daily_exported_energy", total: "sg_total_exported_energy" },
    { label: "Immissione da FV", daily: "sg_daily_exported_energy_from_PV", total: "sg_total_exported_energy_from_pv" },
    { label: "Prelevata da rete", daily: "sg_daily_imported_energy", total: "sg_total_imported_energy" }
];

function isFiniteNum(v) {
    return typeof v === "number" && isFinite(v);
}

function isFresh(t, nowSec, maxAge) {
    return isFiniteNum(t) && t > 0 && t <= nowSec + 5 && (nowSec - t) <= maxAge;
}

function sample(snapshot, key, nowSec) {
    if (!snapshot || !snapshot.values || !snapshot.times) {
        return { value: null, time: 0, state: "missing" };
    }
    var v = snapshot.values[key];
    var t = snapshot.times[key];
    var isLeg = LEGS.hasOwnProperty(key);
    var valid = isFiniteNum(v) || (!isLeg && (typeof v === "boolean" || (typeof v === "string" && v.trim().length > 0)));
    if (!valid || (key === "sg_total_dc_power" && v < 0)) {
        return { value: null, time: t || 0, state: "missing" };
    }
    if (!isFiniteNum(t) || t <= 0 || t > nowSec + 5) {
        return { value: v, time: t || 0, state: "undated" };
    }
    var maxAge = isLeg ? 60 : 720;
    return {
        value: v,
        time: t,
        state: (nowSec - t) > maxAge ? "stale" : "fresh"
    };
}

function freshVal(snapshot, key, nowSec) {
    var s = sample(snapshot, key, nowSec);
    if (!snapshot || !isFresh(snapshot.updated, nowSec, 60)) {
        return null;
    }
    return s.state === "fresh" ? s.value : null;
}

function anyVal(snapshot, key, nowSec) {
    var s = sample(snapshot, key, nowSec);
    return (s.state === "fresh" || s.state === "stale") ? s.value : null;
}

function fmtNum(v, decimals) {
    if (!isFiniteNum(v)) return "—";
    var s = decimals === 0 ? String(Math.round(v)) : v.toFixed(decimals);
    return s.replace(".", ",");
}

function fmtWatts(v) {
    if (!isFiniteNum(v)) return "—";
    if (Math.abs(v) < 1000) return Math.round(v) + " W";
    return fmtNum(v / 1000, 1) + " kW";
}

function fmtValue(key, v) {
    if (v === null || v === undefined) return "—";
    if (key === "sg_ems_mode_selection_raw" && isFiniteNum(v)) {
        return EMS_MODES[Math.round(v)] || ("Codice " + Math.round(v));
    }
    if (typeof v === "boolean") return v ? "Sì" : "No";
    if (typeof v === "string") return v.trim() || "—";
    if (!isFiniteNum(v)) return "—";
    var unit = UNITS[key] !== undefined ? UNITS[key] : "";
    if (unit === "W") return fmtWatts(v);
    if (unit === "%") return fmtNum(v, Math.abs(v - Math.round(v)) < 0.05 ? 0 : 1) + "%";
    if (unit === "Hz") return fmtNum(v, 2) + " Hz";
    if (unit === "V" || unit === "A" || unit === "°C") return fmtNum(v, 1) + " " + unit;
    if (unit === "kWh") return fmtNum(v, 2) + " kWh";
    if (key === "sg_power_factor") return fmtNum(v, 3);
    return fmtNum(v, Math.abs(v - Math.round(v)) < 0.001 ? 0 : 1) + (unit ? " " + unit : "");
}

function fmtEnergy(v) {
    if (!isFiniteNum(v)) return "—";
    if (v >= 1000) return fmtNum(v / 1000, 2) + " MWh";
    return fmtNum(v, 1) + " kWh";
}

function formatBar(snapshot, nowSec) {
    var pv = freshVal(snapshot, "sg_total_dc_power", nowSec);
    var load = freshVal(snapshot, "sg_load_power", nowSec);
    var bat = freshVal(snapshot, "sg_battery_power", nowSec);
    var soc = freshVal(snapshot, "sg_battery_level", nowSec);
    var pct = (soc !== null && soc >= 0 && soc <= 100) ? fmtNum(soc, Math.abs(soc - Math.round(soc)) < 0.05 ? 0 : 1) + "%" : "—";
    var batStr = "—";
    if (bat !== null) {
        var dir = bat < -5 ? "↓" : (bat > 5 ? "↑" : "");
        batStr = dir + fmtWatts(Math.abs(bat));
    }
    return "FV " + fmtWatts(pv) + " · Casa " + fmtWatts(load) + " · Bat " + pct + " " + batStr;
}

function overallStatus(snapshot, nowSec) {
    if (!snapshot || !snapshot.updated) {
        return { ok: false, text: "In attesa della prima lettura" };
    }
    var keys = snapshot.values ? Object.keys(snapshot.values) : [];
    if (keys.length === 0) {
        return { ok: false, text: "Inverter non raggiungibile" };
    }
    if (!isFresh(snapshot.updated, nowSec, 60)) {
        return { ok: false, text: "Dato scaduto" };
    }
    return { ok: true, text: "Aggiornato" };
}

