#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

COLLECTOR_DST="${XDG_DATA_HOME:-$HOME/.local/share}/sungrow-desk/collector"
PLUGIN_ID="sungrow.desk"
PLUGIN_DST="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/${PLUGIN_ID}"
SYSTEMD_DST="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/sungrow-desk.service"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/sungrow-desk"
CONFIG_FILE="${CONFIG_DIR}/config.env"

echo "[1/4] Installing collector to ${COLLECTOR_DST}..."
mkdir -p "${COLLECTOR_DST}/data"
cp "${REPO_DIR}/collector/__init__.py" "${COLLECTOR_DST}/"
cp "${REPO_DIR}/collector/collector.py" "${COLLECTOR_DST}/"
cp "${REPO_DIR}/collector/demand.py" "${COLLECTOR_DST}/"
cp "${REPO_DIR}/collector/flow_model.py" "${COLLECTOR_DST}/"
cp "${REPO_DIR}/collector/overviews.py" "${COLLECTOR_DST}/"
cp "${REPO_DIR}/collector/data/__init__.py" "${COLLECTOR_DST}/data/"
cp "${REPO_DIR}/collector/data/config.py" "${COLLECTOR_DST}/data/"
cp "${REPO_DIR}/collector/data/read_sensors.py" "${COLLECTOR_DST}/data/"
cp "${REPO_DIR}/collector/data/sbs.py" "${COLLECTOR_DST}/data/"
cp "${REPO_DIR}/collector/data/sungrow_derived.py" "${COLLECTOR_DST}/data/"
cp "${REPO_DIR}/collector/data/registers.json" "${COLLECTOR_DST}/data/"
cp "${REPO_DIR}/collector/data/derived_metadata.json" "${COLLECTOR_DST}/data/"

echo "[2/4] Installing Omarchy plugin to ${PLUGIN_DST}..."
mkdir -p "${PLUGIN_DST}"
cp "${REPO_DIR}/plugin/manifest.json" "${PLUGIN_DST}/"
cp "${REPO_DIR}/plugin/Model.js" "${PLUGIN_DST}/"
cp "${REPO_DIR}/plugin/BarWidget.qml" "${PLUGIN_DST}/"
cp "${REPO_DIR}/plugin/Panel.qml" "${PLUGIN_DST}/"

if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin validate "${PLUGIN_DST}"
fi

echo "[3/4] Installing systemd user service..."
mkdir -p "$(dirname -- "${SYSTEMD_DST}")"
cp "${REPO_DIR}/systemd/sungrow-desk.service" "${SYSTEMD_DST}"
systemctl --user daemon-reload

echo "[4/4] Preparing local configuration..."
mkdir -p "${CONFIG_DIR}"
chmod 700 "${CONFIG_DIR}"
if [[ ! -f "${CONFIG_FILE}" ]]; then
  cp "${REPO_DIR}/config.env.example" "${CONFIG_FILE}"
  chmod 600 "${CONFIG_FILE}"
  echo "Created ${CONFIG_FILE} — set SUNGROW_HOST to your inverter's LAN IP."
else
  echo "Keeping existing configuration: ${CONFIG_FILE}"
fi

cat <<EOF

Installation complete. Next steps:
  1. Edit ${CONFIG_FILE} to set SUNGROW_HOST (and optionally SUNGROW_UNIT_ID / SUNGROW_SBS_UNITS)
  2. Start the collector service:
       systemctl --user enable --now sungrow-desk.service
  3. Enable the widget in the Omarchy bar:
       omarchy-shell shell rescanPlugins
       omarchy plugin enable ${PLUGIN_ID} --section right
     (or: omarchy bar put ${PLUGIN_ID} --section right)
EOF
