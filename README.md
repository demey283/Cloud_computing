# Smart Sensor Gateway — Cloud Computing

Containergebaseerde edge/gateway-architectuur voor het verzamelen, valideren, opslaan, visualiseren en centraal beheren van gesimuleerde weerstationdata. Gebouwd voor het opleidingsonderdeel **Cloud Computing** (Bachelor Elektronica-ICT, VIVES).

---

## Architectuur

```mermaid
flowchart LR
    P["Python Weerstation<br/>(weerstation)"] -->|MQTT| M["Eclipse Mosquitto<br/>(mqtt5 :1883 / :9001)"]
    M -->|Subscribe| N["Node-RED<br/>(:1880)<br/>Validatie & Filtering"]
    N -->|Enkel geldige metingen| I["InfluxDB 2<br/>(:8086)<br/>Opslag & Dashboard"]
    I -->|Flux queries| G["Grafana<br/>(:3000)<br/>Geavanceerd Dashboard"]
    PT["Portainer CE<br/>(:9443 / :9000)"] -.->|Beheer via docker.sock| M
    PT -.-> N
    PT -.-> I
    PT -.-> G
    PT -.-> P
```

Alle containers draaien op een gedeeld Docker-netwerk (`mqtt5-network`) en worden georchestreerd via [docker-compose.yml](docker-compose.yml).

### Overzicht van services en poorten

| Service | Image / Build | Poorten | Functie |
| :--- | :--- | :--- | :--- |
| `weerstation` | `./python` (`python:3.12-slim`) | — | Simuleert een weerstation en publiceert metingen via MQTT |
| `mqtt5` | `eclipse-mosquitto:2` | `1883`, `9001` | Lokale MQTT-broker (TCP + WebSockets) |
| `node-red` | `nodered/node-red:latest` | `1880` | Verwerkt, valideert en filtert MQTT-berichten voor opslag |
| `influxdb` | `influxdb:2` | `8086` | Tijdreeksdatabase + dashboard (live, 1u en 24u gemiddelden) |
| `grafana` | `grafana/grafana:latest` | `3000` | Geautomatiseerd monitoring- en weerstationdashboard (via Flux) |
| `portainer` | `portainer/portainer-ce:latest` | `9443`, `9000` | Centraal container- en stackbeheer |

---

## Installatie & Lokaal opstarten

### Vereisten
- Docker & Docker Compose v2

### Stappen
1. Clone de repository:
   ```bash
   git clone https://github.com/demey283/Cloud_computing.git
   cd Cloud_computing
   ```
2. Kopieer `.env.example` naar `.env` en vul sterke waarden in:
   ```bash
   cp .env.example .env
   ```
   > `.env` staat in `.gitignore` en wordt nooit gecommit.
3. Start de volledige stack op:
   ```bash
   docker compose up -d --build
   ```
4. Open de webinterfaces:
   - **Node-RED:** `http://localhost:1880`
   - **InfluxDB:** `http://localhost:8086`
   - **Grafana:** `http://localhost:3000`
   - **Portainer:** `https://localhost:9443` (of `http://localhost:9000`)

---

## Werking per component

### 1. Sensorcommunicatie (`python/app.py` + `mqtt5`)
De Python-simulator (`weerstation`) genereert realistische weermetingen volgens een dag-nachtcyclus en publiceert naar meerdere MQTT-topics onder prefix `weer`:
- `weer/temperatuur` (`°C`)
- `weer/luchtvochtigheid` (`%`)
- `weer/wind` (`snelheid` in `km/h`, `richting` in graden)
- `weer/regen` (`mm_per_uur`)
- `weer/status` (`online` / `offline`, retained met Last Will)

Met een instelbare foutkans (`FOUT_KANS=0.15`) worden bewust ongeldige metingen (buiten bereik, verkeerd type, ontbrekend veld of onrealistische sprong) meegestuurd om de validatie in Node-RED te testen.

### 2. Dataverwerking (`node-red/`)
Node-RED abonneert op de MQTT-topics van Mosquitto, valideert elke meting via zelfgeschreven function nodes (bereikcontrole, typecontrole en spike-filtering) en stuurt enkel geldige metingen door naar InfluxDB.

### 3. Opslag & Visualisatie (`influxdb/`)
- Bij de eerste opstart initialiseert InfluxDB automatisch de organisatie (`vives`), bucket (`weerstation`) en retentie (`30d`).
- Het init-script `influxdb/init/01-dashboard.sh` installeert automatisch het dashboard vanuit `influxdb/templates/weerstation-dashboard.json`.
- Het dashboard toont live sensorwaarden en gemiddelden over **1 uur** en **24 uur**.
- Dashboard handmatig bijwerken na een template-wijziging:
  ```bash
  docker exec influxdb bash /docker-entrypoint-initdb.d/01-dashboard.sh
  ```

### 4. Geavanceerde visualisatie (`grafana/`)
- Grafana wordt volledig automatisch geprovisioneerd via `grafana/provisioning/` (Infrastructure as Code):
  - **Datasource** (`grafana/provisioning/datasources/influxdb.yml`): verbindt automatisch met InfluxDB 2 via Flux met de omgevingsvariabelen uit `.env`.
  - **Dashboard** (`grafana/dashboards/weerstation.json`): wordt automatisch ingeladen en ingesteld als standaard startpagina, inclusief live meters, 1u/24u gemiddelden, tijdreeksen en datakwaliteit (afgewezen metingen).
- Inloggen kan met `GRAFANA_ADMIN_USER` (standaard `admin`) en `GRAFANA_ADMIN_PASSWORD` (valt terug op `INFLUXDB_ADMIN_PASSWORD`).

### 5. Containerbeheer (`portainer`)
Portainer CE draait mee in `docker-compose.yml` met toegang tot `/var/run/docker.sock` en een persistent volume (`portainer-data`), zodat alle containers, logs, volumes en netwerken centraal beheerd kunnen worden.

---

## CI/CD met GitHub Actions & Self-Hosted Runner

De automatisering staat in [.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml) en bestaat uit twee opeenvolgende jobs:

1. **CI (`ci` op `ubuntu-latest`)** — draait bij elke `push` en `pull_request` op `main`:
   - Controleert Python-syntax (`py_compile`)
   - Valideert `docker-compose.yml` (`docker compose config --quiet`)
   - Bouwt de Docker images (`docker compose build`) zodat buildfouten direct zichtbaar zijn in GitHub Actions
2. **CD (`deploy` op `self-hosted`)** — draait na een geslaagde CI op een `push` naar `main` (of manuele `workflow_dispatch`):
   - Maakt `.env` aan op basis van GitHub Repository Secrets
   - Haalt de nieuwste base images op en vervangt/herstart de containers zonder manuele tussenkomst (`docker compose up -d --build --remove-orphans`)

> **Beveiligingsprincipe:** GitHub maakt geen inkomende verbinding naar de studenten-VM. De self-hosted runner op de studenten-VM maakt enkel een uitgaande verbinding naar GitHub.

### Instellen van de studenten-VM (eenmalig)

1. **GitHub Secrets aanmaken** in de repository (*Settings → Secrets and variables → Actions*):
   - `INFLUXDB_ADMIN_PASSWORD` (min. 8 tekens)
   - `INFLUXDB_TOKEN` (lange willekeurige token)
2. **Self-hosted runner installeren op de studenten-VM**:
   - Ga op GitHub naar *Settings → Actions → Runners → New self-hosted runner* (Linux) en voer de getoonde download- en `./config.sh`-commando's uit op de VM.
   - Zorg dat de runner-gebruiker Docker mag aansturen:
     ```bash
     sudo usermod -aG docker $USER
     ```
   - Installeer en start de runner als `systemd`-service zodat hij actief blijft:
     ```bash
     sudo ./svc.sh install
     sudo ./svc.sh start
     sudo ./svc.sh status
     ```
3. Controleer op GitHub onder *Settings → Actions → Runners* dat de runner **Idle (Online)** staat. Vanaf dat moment wordt elke push naar `main` automatisch gedeployed.

---

## Screenshots *(optioneel)*

Voeg hier eventueel screenshots toe van:
- Het InfluxDB dashboard (live, 1u en 24u gemiddelden)
- De Node-RED flow
- Portainer met de draaiende containers
- Een geslaagde GitHub Actions CI/CD-run
