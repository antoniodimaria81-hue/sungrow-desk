// Pure JS presentation model for Sungrow Desk (Omarchy / Quickshell)

var VERSION = "1.0";

var LEGS = {
    sg_total_dc_power: 1,
    sg_battery_power: 1,
    sg_load_power: -1,
    sg_battery_export_power_raw: -1
};

var MODULES = [5, 6, 7, 8];

var EMS_MODES = {
    0: "Self-consumption",
    2: "Forced mode",
    3: "External EMS",
    4: "VPP"
};

var TABS = [
    { id: "flows", label: "Flows", title: "Power flows" },
    { id: "batteries", label: "Batteries", title: "Individual batteries" },
    { id: "production", label: "Production", title: "Production" },
    { id: "bank", label: "Bank", title: "Battery bank" },
    { id: "grid", label: "Grid & Home", title: "Grid & Home" },
    { id: "energy", label: "Energy", title: "Energy" },
    { id: "technical", label: "Technical", title: "Technical" },
    { id: "settings", label: "Settings", title: "Settings" }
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
    production: {
        heading: "PV ARRAY",
        primary: "sg_total_dc_power",
        caption: "Total DC power",
        cards: [
            {
                title: "MPPT 1",
                fields: [
                    { label: "Power", key: "sg_mppt1_power" },
                    { label: "Voltage", key: "sg_mppt1_voltage" },
                    { label: "Current", key: "sg_mppt1_current" }
                ]
            },
            {
                title: "MPPT 2",
                fields: [
                    { label: "Power", key: "sg_mppt2_power" },
                    { label: "Voltage", key: "sg_mppt2_voltage" },
                    { label: "Current", key: "sg_mppt2_current" }
                ]
            }
        ]
    },
    bank: {
        heading: "STORAGE",
        primary: "sg_battery_level",
        caption: "State of charge reported by inverter",
        cards: [
            {
                title: "Bank status",
                fields: [
                    { label: "Capacity", key: "uid_battery_capacity_high_precision" },
                    { label: "Health", key: "sg_battery_state_of_health" },
                    { label: "Temperature", key: "sg_battery_temperature" }
                ]
            },
            {
                title: "Electrical exchange",
                fields: [
                    { label: "Net power", key: "sg_battery_power" },
                    { label: "Voltage", key: "sg_battery_voltage" },
                    { label: "Current", key: "sg_battery_current" }
                ]
            }
        ]
    },
    grid: {
        heading: "INSTANTANEOUS LOAD",
        primary: "sg_load_power",
        caption: "Home load power",
        cards: [
            {
                title: "Grid exchange",
                fields: [
                    { label: "Import", key: "sg_import_power" },
                    { label: "Export", key: "sg_export_power" },
                    { label: "Meter", key: "sg_meter_active_power" }
                ]
            },
            {
                title: "Grid quality",
                fields: [
                    { label: "Voltage", key: "sg_phase_a_voltage" },
                    { label: "Frequency", key: "sg_grid_frequency" },
                    { label: "Power factor", key: "sg_power_factor" }
                ]
            }
        ]
    },
    technical: {
        heading: "INVERTER IDENTITY",
        primary: "sg_device_type",
        caption: "Detected model",
        cards: [
            {
                title: "Operation",
                fields: [
                    { label: "State", key: "sg_inverter_state" },
                    { label: "Temperature", key: "sg_inverter_temperature" },
                    { label: "Rated output", key: "sg_inverter_rated_output" }
                ]
            },
            {
                title: "Installed versions",
                fields: [
                    { label: "Inverter", key: "sg_inverter_firmware_version" },
                    { label: "Communication", key: "sg_communication_module_firmware_version" },
                    { label: "Protocol", key: "sg_protocol_version" }
                ]
            }
        ]
    },
    settings: {
        heading: "ENERGY MANAGEMENT",
        primary: "sg_ems_mode_selection_raw",
        caption: "EMS mode · read-only",
        cards: [
            {
                title: "Charge window",
                fields: [
                    { label: "Minimum", key: "uid_sg_battery_min_soc" },
                    { label: "Maximum", key: "uid_sg_battery_max_soc" },
                    { label: "Backup reserve", key: "sg_battery_reserved_soc_for_backup" }
                ]
            },
            {
                title: "Power limits",
                fields: [
                    { label: "Charge", key: "sg_battery_max_charge_power" },
                    { label: "Discharge", key: "sg_battery_max_discharge_power" },
                    { label: "Export limit", key: "sg_export_power_limit" }
                ]
            }
        ]
    }
};

var ENERGY_ROWS = [
    { label: "PV generation", daily: "sg_daily_pv_generation", total: "sg_total_pv_generation" },
    { label: "Direct consumption", daily: "sg_daily_direct_energy_consumption", total: "sg_total_direct_energy_consumption" },
    { label: "Total consumed", daily: "sg_daily_consumed_energy", total: "sg_total_consumed_energy" },
    { label: "Battery charge", daily: "sg_daily_battery_charge", total: "sg_total_battery_charge" },
    { label: "Battery charge from PV", daily: "sg_daily_battery_charge_from_pv", total: "sg_total_battery_charge_from_pv" },
    { label: "Battery discharge", daily: "sg_daily_battery_discharge", total: "sg_total_battery_discharge" },
    { label: "Exported to grid", daily: "sg_daily_exported_energy", total: "sg_total_exported_energy" },
    { label: "Exported from PV", daily: "sg_daily_exported_energy_from_PV", total: "sg_total_exported_energy_from_pv" },
    { label: "Imported from grid", daily: "sg_daily_imported_energy", total: "sg_total_imported_energy" }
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
    return decimals === 0 ? String(Math.round(v)) : v.toFixed(decimals);
}

function fmtWatts(v) {
    if (!isFiniteNum(v)) return "—";
    if (Math.abs(v) < 1000) return Math.round(v) + " W";
    return fmtNum(v / 1000, 1) + " kW";
}

function fmtValue(key, v) {
    if (v === null || v === undefined) return "—";
    if (key === "sg_ems_mode_selection_raw" && isFiniteNum(v)) {
        return EMS_MODES[Math.round(v)] || ("Code " + Math.round(v));
    }
    if (typeof v === "boolean") return v ? "Yes" : "No";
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
    return "PV " + fmtWatts(pv) + " · Home " + fmtWatts(load) + " · Bat " + pct + " " + batStr;
}

function overallStatus(snapshot, nowSec) {
    if (snapshot && snapshot.error === "unconfigured") {
        return { ok: false, text: "Set inverter IP" };
    }
    if (!snapshot || !snapshot.updated) {
        return { ok: false, text: "Waiting for first reading" };
    }
    var keys = snapshot.values ? Object.keys(snapshot.values) : [];
    if (keys.length === 0) {
        return { ok: false, text: "Inverter unreachable" };
    }
    if (!isFresh(snapshot.updated, nowSec, 60)) {
        return { ok: false, text: "Stale data" };
    }
    return { ok: true, text: "Updated" };
}

function makeMix(aVal, bVal, cVal, aLabel, bLabel, cLabel) {
    var a = isFiniteNum(aVal) && aVal > 0 ? aVal : 0;
    var b = isFiniteNum(bVal) && bVal > 0 ? bVal : 0;
    var c = isFiniteNum(cVal) && cVal > 0 ? cVal : 0;
    var sum = a + b + c;
    if (sum <= 0.01) {
        return {
            active: false,
            a: 0, b: 0, c: 0,
            aText: aLabel + " —",
            bText: bLabel + " —",
            cText: cLabel + " —"
        };
    }
    var rA = a / sum;
    var rB = b / sum;
    var rC = c / sum;
    return {
        active: true,
        a: rA, b: rB, c: rC,
        aText: aLabel + " " + Math.round(rA * 100) + "%",
        bText: bLabel + " " + Math.round(rB * 100) + "%",
        cText: cLabel + " " + Math.round(rC * 100) + "%"
    };
}

function energyView(snapshot, nowSec, period) {
    var total = period === "total";
    var pfx = total ? "sg_total_" : "sg_daily_";
    var pv = anyVal(snapshot, pfx + "pv_generation", nowSec);
    var direct = anyVal(snapshot, pfx + "direct_energy_consumption", nowSec);
    var consumed = anyVal(snapshot, pfx + "consumed_energy", nowSec);
    var batCharge = anyVal(snapshot, pfx + "battery_charge", nowSec);
    var batChargePv = anyVal(snapshot, pfx + "battery_charge_from_pv", nowSec);
    var batDischarge = anyVal(snapshot, pfx + "battery_discharge", nowSec);
    var gridExport = anyVal(snapshot, pfx + "exported_energy", nowSec);
    var gridExportPv = anyVal(snapshot, total ? "sg_total_exported_energy_from_pv" : "sg_daily_exported_energy_from_PV", nowSec);
    var gridImport = anyVal(snapshot, pfx + "imported_energy", nowSec);

    var selfSuffPct = "—";
    var selfSuffSub = "—";
    if (isFiniteNum(consumed) && consumed > 0.01 && isFiniteNum(gridImport)) {
        var suff = Math.max(0, Math.min(100, (1 - Math.max(0, gridImport) / consumed) * 100));
        selfSuffPct = Math.round(suff) + "%";
        selfSuffSub = Math.round(suff) + "% self";
    }

    var selfConsPct = "—";
    if (isFiniteNum(pv) && pv > 0.01 && isFiniteNum(gridExport)) {
        var cons = Math.max(0, Math.min(100, (1 - Math.max(0, gridExport) / pv) * 100));
        selfConsPct = Math.round(cons) + "%";
    }

    var netGridText = "—";
    if (isFiniteNum(gridExport) && isFiniteNum(gridImport)) {
        var d = gridExport - gridImport;
        var sign = d > 0.05 ? "+" : (d < -0.05 ? "−" : "");
        netGridText = sign + fmtEnergy(Math.abs(d));
    }

    return {
        pv: pv,
        direct: direct,
        consumed: consumed,
        batCharge: batCharge,
        batChargePv: batChargePv,
        batDischarge: batDischarge,
        gridExport: gridExport,
        gridExportPv: gridExportPv,
        gridImport: gridImport,
        selfSufficiencyPct: selfSuffPct,
        selfSufficiencySub: selfSuffSub,
        selfConsumptionPct: selfConsPct,
        netGridText: netGridText,
        pvSplit: makeMix(direct, batChargePv, gridExportPv, "Home", "Bat", "Grid"),
        homeSplit: makeMix(direct, batDischarge, gridImport, "PV", "Bat", "Grid")
    };
}

function formatUpdatedStatus(statusInfo, snapshot, nowSec) {
    var base = statusInfo && statusInfo.text ? statusInfo.text : "Waiting";
    if (snapshot && isFiniteNum(snapshot.updated) && snapshot.updated > 0 && isFiniteNum(nowSec)) {
        var sec = Math.max(0, Math.floor(nowSec - snapshot.updated));
        return base + " · " + sec + "s ago";
    }
    return base;
}
