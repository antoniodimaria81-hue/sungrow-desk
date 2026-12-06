// Pure JS presentation model for Sungrow Desk (Omarchy / Quickshell)

var VERSION = "1.1";

var LEGS = {
    sg_total_dc_power: 1,
    sg_battery_power: 1,
    sg_load_power: -1,
    sg_battery_export_power_raw: -1
};

var EMS_MODES = {
    0: "Self-consumption",
    2: "Forced mode",
    3: "External EMS",
    4: "VPP"
};

var TABS = [
    { id: "flows", label: "Flows", title: "Power flows" },
    { id: "history", label: "24h", title: "Last 24 hours" },
    { id: "batt", label: "Batt", title: "Individual batteries" },
    { id: "prod", label: "Prod", title: "Production" },
    { id: "bank", label: "Bank", title: "Battery bank" },
    { id: "grid", label: "Grid", title: "Grid & Home" },
    { id: "energy", label: "Energy", title: "Energy" },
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
    prod: {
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
    }
};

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

function formatBarVertical(snapshot, nowSec) {
    var soc = freshVal(snapshot, "sg_battery_level", nowSec);
    if (soc !== null && soc >= 0 && soc <= 100) {
        return fmtNum(soc, 0) + "%";
    }
    var pv = freshVal(snapshot, "sg_total_dc_power", nowSec);
    return pv !== null ? fmtNum(pv / 1000, 1) + "k" : "—";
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

function detectModules(snapshot) {
    if (!snapshot || !snapshot.values) return [];
    var seen = {};
    var units = [];
    var keys = Object.keys(snapshot.values);
    for (var i = 0; i < keys.length; i++) {
        var k = keys[i];
        var m = /^sbs_(\d+)_(soc|voltage|current|temperature|soh)$/.exec(k);
        if (!m) continue;
        var v = snapshot.values[k];
        if (v === null || v === undefined) continue;
        var u = parseInt(m[1], 10);
        if (!seen[u]) {
            seen[u] = true;
            units.push(u);
        }
    }
    units.sort(function(a, b) { return a - b; });
    return units;
}

function visibleTabs(snapshot) {
    var hasBatt = detectModules(snapshot).length > 0;
    var out = [];
    for (var i = 0; i < TABS.length; i++) {
        if (TABS[i].id !== "batt" || hasBatt) out.push(TABS[i]);
    }
    return out;
}

function _parseBoolEnv(val, defVal) {
    if (val === undefined || val === null || val === "") return defVal;
    var s = String(val).trim().toLowerCase();
    return !(s === "0" || s === "false");
}

function parseConfigEnv(rawText) {
    var map = {};
    var lines = String(rawText || "").split(/\r?\n/);
    for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim();
        if (!line || line.charAt(0) === "#") continue;
        var eq = line.indexOf("=");
        if (eq <= 0) continue;
        var key = line.slice(0, eq).trim();
        var val = line.slice(eq + 1).trim();
        if (val.length >= 2 && ((val.charAt(0) === '"' && val.charAt(val.length - 1) === '"') || (val.charAt(0) === "'" && val.charAt(val.length - 1) === "'"))) {
            val = val.slice(1, -1);
        }
        map[key] = val;
    }
    return {
        host: map.SUNGROW_HOST || "",
        port: map.SUNGROW_PORT || "502",
        unitId: map.SUNGROW_UNIT_ID || "",
        sbsUnits: map.SUNGROW_SBS_UNITS !== undefined ? map.SUNGROW_SBS_UNITS : "",
        hasUnitId: map.SUNGROW_UNIT_ID !== undefined,
        hasSbsUnits: map.SUNGROW_SBS_UNITS !== undefined,
        fastPolling: _parseBoolEnv(map.SUNGROW_FAST_POLLING, true),
        notifyFault: _parseBoolEnv(map.SUNGROW_NOTIFY_FAULT, true),
        notifyOffGrid: _parseBoolEnv(map.SUNGROW_NOTIFY_OFFGRID, true),
        notifyLowBattery: _parseBoolEnv(map.SUNGROW_NOTIFY_LOW_BATTERY, true)
    };
}

function historyStats(historyData, nowSec) {
    var raw = historyData && Array.isArray(historyData.points) ? historyData.points : [];
    var refEnd = isFiniteNum(nowSec) && nowSec > 0 ? nowSec : (Date.now() / 1000);
    if (raw.length > 0 && isFiniteNum(raw[raw.length - 1].t)) {
        refEnd = Math.max(refEnd, raw[raw.length - 1].t);
    }
    var startT = refEnd - 86400;
    var pts = [];
    var maxPv = null;
    var maxLoad = null;
    var minSoc = null;
    var maxSoc = null;
    var rawMaxP = 0;

    for (var i = 0; i < raw.length; i++) {
        var p = raw[i];
        if (!p || !isFiniteNum(p.t) || p.t < startT || p.t > refEnd + 60) continue;
        pts.push(p);
        if (isFiniteNum(p.pv) && p.pv >= 0) {
            if (maxPv === null || p.pv > maxPv) maxPv = p.pv;
            if (p.pv > rawMaxP) rawMaxP = p.pv;
        }
        if (isFiniteNum(p.load) && p.load >= 0) {
            if (maxLoad === null || p.load > maxLoad) maxLoad = p.load;
            if (p.load > rawMaxP) rawMaxP = p.load;
        }
        if (isFiniteNum(p.soc) && p.soc >= 0 && p.soc <= 100) {
            if (minSoc === null || p.soc < minSoc) minSoc = p.soc;
            if (maxSoc === null || p.soc > maxSoc) maxSoc = p.soc;
        }
    }

    var maxPower = Math.max(1000, Math.ceil((rawMaxP * 1.1) / 1000) * 1000);
    return {
        points: pts,
        startT: startT,
        endT: refEnd,
        maxPower: maxPower,
        peakPv: maxPv !== null ? fmtWatts(maxPv) : "—",
        peakLoad: maxLoad !== null ? fmtWatts(maxLoad) : "—",
        socRange: (minSoc !== null && maxSoc !== null) ? (fmtNum(minSoc, 0) + "% – " + fmtNum(maxSoc, 0) + "%") : "—",
        samplesText: pts.length + " / 288"
    };
}

function stripMarkup(s) {
    return String(s || "").replace(/[<>&"'\r\n]/g, "").slice(0, 80);
}
