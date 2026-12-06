#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

COLLECTOR_DST="${XDG_DATA_HOME:-$HOME/.local/share}/sungrow-desk/collector"
PLUGIN_ID="sungrow.desk"
PLUGIN_DST="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/plugins/${PLUGIN_ID}"
SYSTEMD_DST="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/sungrow-desk.service"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/sungrow-desk"
CONFIG_FILE="${CONFIG_DIR}/config.env"

echo "[1/4] Installazione collector in ${COLLECTOR_DST}..."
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

echo "[2/4] Installazione plugin Omarchy in ${PLUGIN_DST}..."
mkdir -p "${PLUGIN_DST}"
cp "${REPO_DIR}/plugin/manifest.json" "${PLUGIN_DST}/"
cp "${REPO_DIR}/plugin/Model.js" "${PLUGIN_DST}/"
cp "${REPO_DIR}/plugin/BarWidget.qml" "${PLUGIN_DST}/"
cp "${REPO_DIR}/plugin/Panel.qml" "${PLUGIN_DST}/"

if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin validate "${PLUGIN_DST}"
fi

echo "[3/4] Installazione servizio systemd utente..."
mkdir -p "$(dirname -- "${SYSTEMD_DST}")"
cp "${REPO_DIR}/systemd/sungrow-desk.service" "${SYSTEMD_DST}"
systemctl --user daemon-reload

echo "[4/4] Preparazione configurazione locale..."
mkdir -p "${CONFIG_DIR}"
chmod 700 "${CONFIG_DIR}"
if [[ ! -f "${CONFIG_FILE}" ]]; then
  cp "${REPO_DIR}/config.env.example" "${CONFIG_FILE}"
  chmod 600 "${CONFIG_FILE}"
  echo "Creato ${CONFIG_FILE} — imposta SUNGROW_HOST con l'IP del tuo inverter."
else
  echo "Configurazione esistente mantenuta: ${CONFIG_FILE}"
fi

cat <<EOF

Installazione completata. Prossimi passi:
  1. Modifica ${CONFIG_FILE} impostando SUNGROW_HOST (e opzionalmente SUNGROW_UNIT_ID / SUNGROW_SBS_UNITS)
  2. Avvia il collector:
       systemctl --user enable --now sungrow-desk.service
  3. Abilita il widget nella barra di Omarchy:
       omarchy-shell shell rescanPlugins
       omarchy plugin enable ${PLUGIN_ID}
     (oppure: omarchy bar put ${PLUGIN_ID} --section right)
EOF
