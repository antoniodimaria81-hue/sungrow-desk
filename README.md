# Sungrow Desk per Omarchy

Plugin per la barra di [Omarchy](https://omarchy.org) (Quickshell) e demone locale in Python per monitorare in tempo reale un inverter ibrido **Sungrow serie SH** (es. SHx.0RS / SHx.0RT) ed eventuali moduli batteria **SBS050-V11** tramite **Modbus TCP locale in sola lettura**.

Nessun cloud, nessuna chiave API, nessuna dipendenza Python esterna: tutta la telemetria resta nella tua LAN.

---

## Anteprima UI

*(Screenshot generati con dati telemetrici dimostrativi.)*

### Widget nella barra di Omarchy

![Widget barra Omarchy](docs/screenshots/bar-widget.png)

### Flussi di potenza

![Scheda Flussi di potenza](docs/screenshots/01-flussi.png)

### Altre schede del pannello

| Batterie individuali | Produzione (MPPT) |
| --- | --- |
| ![Batterie individuali](docs/screenshots/02-batterie.png) | ![Produzione](docs/screenshots/03-produzione.png) |

| Banco batterie | Rete e casa |
| --- | --- |
| ![Banco batterie](docs/screenshots/04-banco.png) | ![Rete e casa](docs/screenshots/05-rete.png) |

| Energia (oggi / totale) | Tecnica |
| --- | --- |
| ![Energia](docs/screenshots/06-energia.png) | ![Tecnica](docs/screenshots/07-tecnica.png) |

| Impostazioni (sola lettura) | |
| --- | --- |
| ![Impostazioni](docs/screenshots/08-impostazioni.png) | |

---

## Come funziona

L'applicazione è composta da due parti disaccoppiate tramite una cache JSON locale:

1. **Collector Python (`collector/collector.py`)** gestito da un servizio `systemd --user`:
   - Mantiene una singola connessione TCP persistente e serializzata verso il modulo **WiNet-S / WiNet-S2** (o porta LAN) dell'inverter sulla porta Modbus `502`.
   - **Sola lettura garantita via codice**: invia esclusivamente richieste Modbus **FC03** (Holding Registers) e **FC04** (Input Registers), validando unit ID, lunghezza e intestazioni. Non esegue mai scritture sull'impianto.
   - **Batching contiguo intelligente**: accorpa solo registri adiacenti e documentati (senza mai attraversare gap) fino al limite Modbus di 125 word; se il dispositivo rifiuta un blocco, lo isola automaticamente al ciclo successivo.
   - **Polling a due velocità**: aggiorna i sensori richiesti in primo piano ogni `500 ms` (tramite lease brevi in `$XDG_RUNTIME_DIR/sungrow-desk`) e completa il resto del catalogo in background ogni `10 s`, con una pausa di `12 ms` tra le transazioni per non sovraccaricare il WiNet-S.
   - Calcola i sensori derivati (potenze MPPT, flussi di carica/scarica, prelievo/immissione, energia consumata giornaliera e totale, decodifica stati inverter e modello) e scrive atomicamente lo snapshot in `~/.cache/sungrow-desk/live.json` (permessi `0600` in directory `0700`).

2. **Plugin Omarchy (`plugin/`, ID `sungrow.desk`)**:
   - **`BarWidget.qml`**: osserva `~/.cache/sungrow-desk/live.json` tramite `FileView` (con timer di refresh ogni `2 s`) e mostra in barra la sintesi live: `FV · Casa · Bat % potenza`. Segnala automaticamente dati scaduti o inverter irraggiungibile.
   - **`Panel.qml` + `Model.js`**: pannello popout a 8 schede con schema grafico dei flussi di potenza (Canvas 2D), stato dei singoli moduli batteria SBS050, bilanci energetici giornalieri/totali, dettagli MPPT, rete/casa, diagnostica firmware e parametri EMS in sola lettura.
   - **Scorciatoie da tastiera nel pannello**: `1`–`8` per cambiare scheda, `h` / `l` per scorrere le schede, `r` per forzare il refresh, `Esc` per chiudere.

---

## Architettura

```mermaid
flowchart LR
    subgraph LAN["Rete locale (LAN)"]
        INV["Inverter Sungrow (serie SH)<br/>+ WiNet-S / WiNet-S2<br/>Modbus TCP :502"]
        BAT["Moduli Batteria SBS050-V11<br/>(opzionali, FC04 reg. 10740)"]
        BAT --- INV
    end

    subgraph HOST["Host Linux con Omarchy"]
        CFG["~/.config/sungrow-desk/config.env<br/>(IP, porta, Unit ID, SBS units · 0600)"]

        subgraph SVC["systemd --user · sungrow-desk.service"]
            COL["collector.py<br/>Scheduler 500 ms / 10 s<br/>Batching contiguo"]
            MOD["read_sensors.py + sbs.py<br/>Solo FC03 / FC04 (read-only)"]
            DER["sungrow_derived.py<br/>Sensori calcolati & enum"]
            COL --> MOD
            MOD --> DER
        end

        CACHE["~/.cache/sungrow-desk/live.json<br/>(scrittura atomica · 0600)"]

        subgraph SHELL["omarchy-shell (Quickshell)"]
            BAR["BarWidget.qml<br/>FileView + timer 2 s"]
            PANEL["Panel.qml + Model.js<br/>Canvas flussi + 8 schede"]
            BAR --> PANEL
        end
    end

    CFG -. "EnvironmentFile" .-> SVC
    MOD <-- "TCP :502 (FC03/FC04)" --> INV
    DER -- "tmp + rename" --> CACHE
    CACHE -- "watchChanges" --> BAR
```

---

## Abilitare IP locale e Modbus TCP lato Sungrow

Per leggere i dati localmente, il modulo di comunicazione **WiNet-S / WiNet-S2** (o la porta Ethernet dell'inverter) deve avere un **IP fisso sulla LAN** e la porta **Modbus TCP 502** abilitata (spesso disabilitata di default sui firmware recenti).

> **Nota**: il PC con Omarchy e l'inverter devono trovarsi nella stessa rete locale (o su subnet instradate con porta TCP `502` aperta).

### 1. Accedere all'interfaccia web locale del WiNet-S / WiNet-S2

Puoi collegarti in uno di questi due modi:

- **Via LAN / router (se già connesso alla rete domestica):**
  1. Trova l'IP attuale del modulo WiNet-S dalla tabella DHCP del tuo router (spesso compare con hostname tipo `espressif` o `WiNet-S`).
  2. Apri nel browser `http://<IP_ATTUALE_WINET>`.
- **Via hotspot diretto del dongle WiNet-S:**
  1. Premi **3 volte rapidamente** il pulsante multifunzione sul modulo WiNet-S per attivare l'Access Point locale.
  2. Dal telefono o PC collegati alla rete Wi-Fi temporanea `SG-WiNet-S...` (o usa l'app **iSolarCloud** -> *Supporto / Accesso locale* scansionando il QR sul dongle).
  3. Apri nel browser `http://11.11.11.1` (su alcuni firmware `http://192.168.12.1`).

Effettua il login con l'account amministratore/installatore locale del modulo WiNet-S (le credenziali predefinite variano per versione firmware e regione; controlla il manuale del dongle o l'etichetta installatore se modificate).

### 2. Fissare l'indirizzo IP del modulo (LAN / Wi-Fi)

Hai due opzioni equivalenti:

- **Opzione consigliata — Prenotazione DHCP sul router:** assegna al MAC address del WiNet-S un IP fisso nella tabella DHCP del router. È più sicura perché non rischi di perdere l'accesso al modulo in caso di cambio subnet.
- **Opzione alternativa — IP statico sul WiNet-S:**
  1. Nell'interfaccia web del WiNet-S vai su **Impostazioni di rete** (*Network Settings* -> *Ethernet/LAN* o *WLAN*).
  2. Passa da **DHCP** a **IP Statico** e inserisci IP, Subnet Mask, Gateway e DNS coerenti con la tua rete locale.
  3. Salva e riconnettiti al nuovo indirizzo IP.

### 3. Abilitare Modbus TCP (porta 502) e verificare lo Unit ID

1. Nell'interfaccia web del WiNet-S apri **Sistema** (*System*) -> **Parametri porta** (*Port Parameters*) oppure **Configurazione inoltro / Trasferimento** (*Forwarding / Transfer Configuration*, il nome esatto dipende dalla versione firmware).
2. Individua **Modbus TCP** / **Porta 502** e impostala su **Abilitato / Aperto** (*Enable*).
   - *Alternativa via app iSolarCloud (con account installatore/O&M):* **Impostazioni** -> **Parametri di comunicazione** -> modulo comunicazione -> abilita **Modbus TCP (porta 502)**.
3. **IP Whitelist (se presente sul firmware):** se il menu mostra un filtro per indirizzi IP autorizzati, aggiungi l'IP del tuo PC Linux oppure disattiva la restrizione se la LAN è fidata.
4. **Annota il Modbus Unit ID (Slave ID):** controlla in **Dispositivi -> Elenco dispositivi** (*Device List*) l'indirizzo Modbus dell'inverter. Nella maggior parte degli impianti è **`1`**; in alcune configurazioni multi-dispositivo o RS485 può essere diverso (impostalo in `SUNGROW_UNIT_ID`).
5. Salva le impostazioni.

### 4. Verificare la raggiungibilità dalla macchina Linux

Sostituisci `192.0.2.10` con l'IP reale del tuo inverter:

```bash
# Verifica che la porta TCP 502 risponda
nc -zv -w 3 192.0.2.10 502

# Test di lettura di un singolo registro (modello inverter) senza scrivere nulla
SUNGROW_HOST=192.0.2.10 SUNGROW_UNIT_ID=1 \
  python3 collector/data/read_sensors.py sg_dev_code sg_total_dc_power
```

Se il primo comando risponde `succeeded` ma il secondo restituisce un errore Modbus o timeout, verifica `SUNGROW_UNIT_ID` nell'interfaccia del WiNet-S.

---

## Requisiti

- **Omarchy** con `omarchy-shell` (Quickshell)
- **Python 3.10+** (solo libreria standard, nessun pacchetto pip richiesto)
- **systemd** in modalità utente (`systemctl --user`)

---

## Installazione

### Installazione rapida

```bash
git clone <URL_DEL_REPO> sungrow-desk
cd sungrow-desk
./install.sh
```

Lo script copia:
- il collector in `~/.local/share/sungrow-desk/collector/`
- il plugin Omarchy in `~/.config/omarchy/plugins/sungrow.desk/` (eseguendo `omarchy plugin validate`)
- l'unità systemd in `~/.config/systemd/user/sungrow-desk.service`
- un template di configurazione in `~/.config/sungrow-desk/config.env` (permessi `0600`, solo se non già presente)

### Configurazione e avvio

1. Modifica `~/.config/sungrow-desk/config.env` inserendo i dati del tuo impianto:

   ```ini
   SUNGROW_HOST=192.0.2.10
   SUNGROW_PORT=502
   SUNGROW_UNIT_ID=1
   SUNGROW_SBS_UNITS=5,6,7,8
   ```

   > Se non possiedi moduli batteria **SBS050-V11** (o ne hai un numero diverso), imposta `SUNGROW_SBS_UNITS=` vuoto oppure elenca solo gli Unit ID presenti (es. `5,6`).

2. Avvia e abilita il servizio collector:

   ```bash
   systemctl --user enable --now sungrow-desk.service
   ```

3. Ricarica i plugin Omarchy e attiva il widget nella barra:

   ```bash
   omarchy-shell shell rescanPlugins
   omarchy plugin enable sungrow.desk --section right
   ```

   *(In alternativa puoi posizionare il widget con `omarchy bar put sungrow.desk --section right`.)*

### Verifica e diagnostica

```bash
# Stato del demone collector
systemctl --user status sungrow-desk.service

# Log in tempo reale (eventuali errori di rete/Modbus)
journalctl --user -u sungrow-desk.service -f

# Ispezione dello snapshot locale generato
jq '{updated, keys: (.values | length), pv: .values.sg_total_dc_power, soc: .values.sg_battery_level}' \
  ~/.cache/sungrow-desk/live.json

# Elenco completo dei registri letti dal collector
python3 ~/.local/share/sungrow-desk/collector/data/read_sensors.py --list
```

### Disinstallazione

```bash
omarchy plugin disable sungrow.desk
systemctl --user disable --now sungrow-desk.service
rm -rf ~/.local/share/sungrow-desk \
       ~/.config/omarchy/plugins/sungrow.desk \
       ~/.config/systemd/user/sungrow-desk.service \
       ~/.cache/sungrow-desk
# Opzionale: rimuovere anche la configurazione locale
# rm -rf ~/.config/sungrow-desk
systemctl --user daemon-reload
```

---

## Struttura del repository

```text
sungrow-desk/
├── LICENSE                         # Licenza GNU GPL v2.0
├── README.md
├── config.env.example              # Template configurazione (nessun IP reale)
├── install.sh                      # Script di installazione utente
├── docs/
│   └── screenshots/                # Anteprime UI (dati dimostrativi)
├── systemd/
│   └── sungrow-desk.service        # Servizio systemd --user
├── collector/
│   ├── collector.py                # Demone Modbus TCP + scheduler
│   ├── demand.py                   # Lease sensori in primo piano (500 ms)
│   ├── flow_model.py               # Catalogo e modello di presentazione cache
│   ├── overviews.py                # Definizioni viste riassuntive
│   └── data/
│       ├── config.py               # Caricamento env + ~/.config/sungrow-desk/config.env
│       ├── read_sensors.py         # Client Modbus TCP read-only (FC03/FC04)
│       ├── sbs.py                  # Lettura moduli batteria SBS050-V11 (FC04)
│       ├── registers.json          # Mappa registri Sungrow
│       ├── sungrow_derived.py      # Calcolo metriche derivate ed enum
│       └── derived_metadata.json   # Metadati dipendenze metriche derivate
└── plugin/
    ├── manifest.json               # Manifest Omarchy plugin (id: sungrow.desk)
    ├── BarWidget.qml               # Widget barra Omarchy + FileView
    ├── Panel.qml                   # Pannello popout 8 schede + Canvas flussi
    └── Model.js                    # Formattazione e modello UI pure JS
```

---

## Sicurezza e privacy

- **Solo lettura Modbus**: `read_sensors.py` accetta esclusivamente codici funzione `3` e `4`; `sbs.py` accetta esclusivamente codice funzione `4`. Nessun comando di scrittura è implementato.
- **Permessi ristretti**: il servizio usa `UMask=0077` e `NoNewPrivileges=true`; cache (`~/.cache/sungrow-desk/live.json`) e configurazione (`~/.config/sungrow-desk/config.env`) sono leggibili solo dal proprietario.
- **UI sicura in QML**: tutti gli elementi `Text` usano `textFormat: Text.PlainText` per evitare interpretazione di markup nei dati letti.
- **Zero segreti nel repository**: l'IP locale dell'inverter risiede esclusivamente in `~/.config/sungrow-desk/config.env` (escluso da `.gitignore`).

---

## Licenza

Distribuito sotto licenza **GNU General Public License v2.0 (GPL-2.0)**. Vedi il file [LICENSE](LICENSE) per il testo completo.
