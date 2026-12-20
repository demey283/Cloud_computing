# Smart Sensor Gateway — Cloud Computing

Containergebaseerde edge/gateway-architectuur voor het verzamelen, valideren, opslaan, visualiseren en centraal beheren van gesimuleerde weerstationdata. Gebouwd voor het opleidingsonderdeel **Cloud Computing** (Bachelor Elektronica-ICT, VIVES).

---

## Inhoud

1. [Architectuur](#architectuur)
2. [Eisen van de opdracht → waar in het project](#eisen-van-de-opdracht--waar-in-het-project)
3. [Keuze van de sensor: weerstation](#keuze-van-de-sensor-weerstation)
4. [Installatie & lokaal opstarten](#installatie--lokaal-opstarten)
5. [Werking per component](#werking-per-component)
6. [Uitbreidingen (bonus)](#uitbreidingen-bonus)
7. [Inloggegevens en wachtwoorden wijzigen](#inloggegevens-en-wachtwoorden-wijzigen)
8. [CI/CD met GitHub Actions & self-hosted runner](#cicd-met-github-actions--self-hosted-runner)
9. [Screenshots](#screenshots)

---

## Architectuur

```mermaid
flowchart LR
    P["Python Weerstation<br/>(weerstation)"] -->|"MQTT (login: weerstation)"| M["Eclipse Mosquitto<br/>(mqtt5 :1883 / :9001)<br/>login + ACL"]
    M -->|"MQTT (login: nodered)"| N["Node-RED (:1880)<br/>validatie, spike-filter,<br/>afgeleide waarden, alarmen"]
    N -->|"weer/fouten, weer/alarm"| M
    N -->|"HTTP API (token)<br/>geldige metingen + measurement 'fouten'"| I["InfluxDB 2 (:8086)<br/>opslag + dashboard"]
    I -->|Flux queries| G["Grafana (:3000)<br/>dashboard"]
    PT["Portainer CE<br/>(:9443 / :9000)"] -.->|"beheer via docker.sock"| M
    PT -.-> N
    PT -.-> I
    PT -.-> G
    PT -.-> P
```

Alle containers draaien op een eigen Docker-netwerk (`mqtt5-network`) en worden georchestreerd via [docker-compose.yml](docker-compose.yml).

### Overzicht van services en poorten

| Service | Image / Build | Poorten | Functie | Login |
| :--- | :--- | :--- | :--- | :--- |
| `weerstation` | `./python` (`python:3.12-slim`) | — | Simuleert een weerstation en publiceert metingen via MQTT | MQTT-gebruiker `weerstation` |
| `mqtt5` | `eclipse-mosquitto:2.1.2-alpine` | `1883`, `9001` | Lokale MQTT-broker (TCP + WebSockets) | geen anonieme toegang, ACL per gebruiker |
| `node-red` | `nodered/node-red:5.0.9` | `1880` | Verwerkt, valideert en filtert MQTT-berichten | `NODERED_ADMIN_USER` / `NODERED_ADMIN_PASSWORD` |
| `influxdb` | `influxdb:2.10.1` | `8086` | Tijdreeksdatabase + dashboard (live, 1 u en 24 u) | `INFLUXDB_ADMIN_USER` / `INFLUXDB_ADMIN_PASSWORD` |
| `grafana` | `grafana/grafana:13.4.0` | `3000` | Uitgebreid dashboard (via Flux) | `GRAFANA_ADMIN_USER` / `GRAFANA_ADMIN_PASSWORD` |
| `portainer` | `portainer/portainer-ce:2.45.6` | `9443`, `9000` | Centraal container- en stackbeheer | `admin` / `PORTAINER_PWD` |

Alle wachtwoorden staan in [.env](.env).

De images staan op een **vaste versie** in plaats van `latest`. Zo haalt elke deploy exact dezelfde versies op, en kan een nieuwe release van een image de stack niet onverwacht breken. Een update gebeurt bewust: versie aanpassen in [docker-compose.yml](docker-compose.yml), lokaal testen en pushen.

---

## Eisen van de opdracht → waar in het project

| Eis | Uitwerking | Bestand(en) |
| :--- | :--- | :--- |
| 1. Sensorwaarden via MQTT naar een lokale broker | Python-weerstation publiceert naar Mosquitto | [python/app.py](python/app.py), [mqtt5/config/](mqtt5/config/) |
| 1. Minstens twee topics actief | 5 topics: `weer/temperatuur`, `weer/luchtvochtigheid`, `weer/wind`, `weer/regen`, `weer/status` (+ `weer/fouten`, `weer/alarm` vanuit Node-RED) | [python/app.py](python/app.py) |
| 2. Node-RED leest en verwerkt de MQTT-data | Flow "Weerstation" | [node-red/flows.json](node-red/flows.json) |
| 2. Zelfgeschreven function node (validatie, herberekening, filteren) | `Valideer weer meting` (validatie + spike-filter), `Afgeleide waarden` (herberekening), `Alarmen` | [node-red/flows.json](node-red/flows.json) |
| 2. Enkel correcte metingen naar de databank | Afgewezen metingen komen nooit in de meet-measurements; ze worden apart gelogd in measurement `fouten` (zie [Node-RED](#2-dataverwerking-node-red)) | [node-red/flows.json](node-red/flows.json) |
| 3. Opslag in InfluxDB | Bucket `weerstation`, retentie 30 dagen | [docker-compose.yml](docker-compose.yml) |
| 3/5. Dashboard met live waarden | InfluxDB-dashboard "Weerstation": meters + huidige toestand | [influxdb/templates/weerstation-dashboard.json](influxdb/templates/weerstation-dashboard.json) |
| 3. Gemiddelden over 1 uur en 24 uur | Aparte cellen per sensor (groen = 1 u, oranje = 24 u) | idem |
| 4. Alles in Docker-containers via Docker Compose, eigen netwerk | 6 services op `mqtt5-network` | [docker-compose.yml](docker-compose.yml) |
| 5/6. Beheer met Portainer, volledige stack in één compose | Portainer CE in de stack, admin-wachtwoord vooraf ingesteld | [docker-compose.yml](docker-compose.yml) |
| 7. CI/CD via GitHub Actions, deploy op studenten-VM zonder inkomende verbinding | Build & validatie op GitHub, deploy via self-hosted runner op de VM | [.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml) |
| Technische documentatie | Dit bestand | `README.md` |
| Reflectie + taakverdeling | | [REFLECTIE.md](REFLECTIE.md) |
| Bonus 1 & 2 | Grafana en beveiliging (zie [Uitbreidingen](#uitbreidingen-bonus)) | |

---

## Keuze van de sensor: weerstation

De opdracht vraagt data van "een sensor (fysiek of gesimuleerd)". Wij kozen voor een **gesimuleerd weerstation**, in Python, omdat dat aansluit bij de situering (sensoren die in het veld uitgelezen worden) en omdat weerdata een duidelijk ritme heeft: door de dag-nachtcyclus zeggen de gemiddelden over 1 uur en 24 uur echt iets. Het station levert vier soorten metingen (temperatuur, luchtvochtigheid, wind en neerslag), elk op een eigen MQTT-topic, en stuurt bewust ook foute metingen mee om de validatie in Node-RED te kunnen aantonen.

---

## Installatie & lokaal opstarten

### Vereisten
- Docker met Docker Compose **v2.23 of nieuwer** (nodig voor `configs: content`)

### Stappen
1. Clone de repository:
   ```bash
   git clone https://github.com/demey283/Cloud_computing.git
   cd Cloud_computing
   ```
2. Controleer [.env](.env). Voor de indiening staat een ingevulde `.env` in de repository (op vraag van de docent). Voor een eigen installatie kan je [.env.example](.env.example) kopiëren naar `.env` en eigen wachtwoorden invullen.
3. Start de volledige stack:
   ```bash
   docker compose up -d --build
   ```
4. Open de webinterfaces:
   - **Node-RED:** <http://localhost:1880>
   - **InfluxDB:** <http://localhost:8086> → *Dashboards → Weerstation*
   - **Grafana:** <http://localhost:3000>
   - **Portainer:** <https://localhost:9443> (of <http://localhost:9000>)

---

## Werking per component

### 1. Sensorcommunicatie (`python/app.py` + `mqtt5`)

De Python-simulator (`weerstation`) genereert elke 2 s realistische weermetingen en publiceert ze als JSON:

| Topic | Voorbeeld |
| :--- | :--- |
| `weer/temperatuur` | `{"station": "kortrijk-01", "waarde": 12.6, "eenheid": "°C", "ts": "…Z"}` |
| `weer/luchtvochtigheid` | `{"station": "kortrijk-01", "waarde": 73, "eenheid": "%", "ts": "…Z"}` |
| `weer/wind` | `{"station": "kortrijk-01", "snelheid": 7.4, "richting": 217, "eenheid": "km/h", "ts": "…Z"}` |
| `weer/regen` | `{"station": "kortrijk-01", "mm_per_uur": 0.0, "ts": "…Z"}` |
| `weer/status` | `online` / `offline` (retained, `offline` via Last Will) |

- **Dag-nachtcyclus:** de temperatuur volgt de klok (warmst rond 15 u, koudst rond 4 u) met een trage drift. Regenbuien verlagen de temperatuur en verhogen de luchtvochtigheid.
- **Foute metingen:** met kans `FOUT_KANS` (nu 0,15) wordt een meting bewust vervalst, zodat de validatie in Node-RED aantoonbaar werkt:
  - `buiten_bereik`: bv. luchtvochtigheid 140 %
  - `verkeerd_type`: bv. `"abc"`, `null` of `"NaN"` in plaats van een getal
  - `ontbrekend`: een verplicht veld ontbreekt
  - `sprong`: een waarde binnen het bereik, maar onrealistisch ver van de vorige (bv. +12 °C in 2 s)
- Instelbaar via omgevingsvariabelen in [docker-compose.yml](docker-compose.yml): `INTERVAL`, `FOUT_KANS`, `STATION_ID`, `STATION_TZ`.

### 2. Dataverwerking (`node-red/`)

```
weer/# → Soort bericht ─┬─ weer/status        → Stationstatus (groen/rood)
                        ├─ weer/fouten|alarm  → genegeerd (voorkomt een lus)
                        └─ metingen → Valideer ─┬─ geldig → Afgeleide waarden ─┬─ Alarmen → weer/alarm
                                                │                              └─ Meting naar InfluxDB
                                                └─ fout ──┬─ weer/fouten (MQTT)
                                                          └─ Fout naar InfluxDB (measurement "fouten")
```

- **Valideer weer meting** (function node, 2 uitgangen):
  1. Controleert per topic of elk verplicht veld bestaat, een getal is en binnen het bereik ligt (bv. temperatuur −50…60 °C, vocht 0…100 %).
  2. **Spike-filter:** wijst een waarde af die te ver afwijkt van de **mediaan van de laatste 5 geldige metingen**. De mediaan in plaats van de vorige waarde voorkomt dat één windstoot de controle verstoort. Komt een "sprong" 3 keer na elkaar terug, dan is het een echte verandering en wordt hij aanvaard.
  3. Toont onder de node een teller, bv. `ok 412 | fout 61 (12.9%)`.
- **Afgeleide waarden** (herberekening): dauwpunt (Magnus-formule), gevoelstemperatuur (windchill), windrichting als kompas (N, NO, …), windsnelheid in m/s, Beaufort-windkracht met omschrijving, regenintensiteit.
- **Alarmen:** bericht op `weer/alarm` bij het begin (`actief`) en einde (`voorbij`) van storm (> 60 km/h), vorst (< 0 °C) of hevige regen (> 7,6 mm/u), met hysterese tegen flikkeren.
- **Opslag:** schrijft via de HTTP-API van InfluxDB in line protocol. URL, org, bucket en token komen uit omgevingsvariabelen; er staan geen geheimen in `flows.json`.

**Enkel correcte metingen in de databank.** Geldige metingen gaan naar de measurements `temperatuur`, `luchtvochtigheid`, `wind` en `regen`. Afgewezen metingen komen daar nooit in terecht. Ze worden apart bijgehouden in measurement `fouten` (tags: sensor en reden, géén meetwaarde als getal), zodat het dashboard de datakwaliteit kan tonen zonder de meetdata te vervuilen.

**Flow als code.** `flows.json`, `flows_cred.json`, `settings.js` en `package.json` worden alleen-lezen in de container gekoppeld; de rest van `/data` staat in de volume `node-red-data`. De flow in git is dus altijd wat er draait. Een wijziging in de editor wordt daardoor niet bewaard: exporteer ze naar `node-red/flows.json` en push ze.

### 3. Opslag & visualisatie (`influxdb/`)

- Bij de eerste opstart maakt InfluxDB automatisch de organisatie (`vives`), de bucket (`weerstation`, retentie 30 d) en de API-token aan.
- [influxdb/init/01-dashboard.sh](influxdb/init/01-dashboard.sh) installeert het dashboard "Weerstation" vanuit [influxdb/templates/weerstation-dashboard.json](influxdb/templates/weerstation-dashboard.json):
  - **Live:** meters voor temperatuur, luchtvochtigheid en wind, regen nu, en een tabel "Huidige toestand" (gevoelstemperatuur, dauwpunt, windrichting, Beaufort, neerslag).
  - **Gemiddelden over 1 uur en 24 uur** voor elke sensor.
  - **Grafieken:** temperatuur met gevoelstemperatuur en dauwpunt, luchtvochtigheid, wind en neerslag.
  - **Datakwaliteit:** percentage afgewezen metingen (laatste uur), afgewezen metingen per minuut per reden, tabel per sensor en reden.
- **Live weergave:** zet rechtsboven in het dashboard *auto-refresh* op 5 s (deze instelling hoort bij de browser, niet bij het dashboard).
- Dashboard bijwerken na een wijziging aan de template (werkt het bestaande dashboard bij, maakt geen kopie):
  ```bash
  docker exec influxdb bash /docker-entrypoint-initdb.d/01-dashboard.sh
  ```

### 4. Grafana (`grafana/`)

Volledig automatisch geprovisioneerd (Infrastructure as Code):
- **Datasource** ([grafana/provisioning/datasources/influxdb.yml](grafana/provisioning/datasources/influxdb.yml)): verbindt via Flux met InfluxDB, met de token uit `.env`.
- **Dashboard** ([grafana/dashboards/weerstation.json](grafana/dashboards/weerstation.json)): wordt automatisch ingeladen en is de startpagina.

### 5. Containerbeheer (`portainer`)

Portainer CE heeft toegang tot `/var/run/docker.sock` en een eigen volume (`portainer-data`). Bij de eerste start wordt de gebruiker `admin` aangemaakt met `PORTAINER_PWD` uit `.env`. Zonder dat zou Portainer na een automatische deploy 5 minuten wachten op een manuele setup en zich daarna uit veiligheid vergrendelen.

---

## Uitbreidingen (bonus)

### Bonus 1 — Grafana

Een tweede visualisatielaag naast het InfluxDB-dashboard, volledig automatisch geprovisioneerd (datasource + dashboard als code), zie [Grafana](#4-grafana-grafana).

### Bonus 2 — Beveiliging

| Onderdeel | Zonder beveiliging | Nu |
| :--- | :--- | :--- |
| **MQTT-broker** | `allow_anonymous true`: iedereen kon metingen lezen of valse metingen publiceren | Geen anonieme toegang. Elke client heeft een eigen account (`weerstation`, `nodered`) |
| **MQTT-rechten (ACL)** | Elke client mocht alles | *Least privilege* via [mqtt5/config/acl](mqtt5/config/acl): `weerstation` mag enkel schrijven op `weer/#`; `nodered` mag `weer/#` lezen en enkel `weer/fouten` en `weer/alarm` schrijven |
| **Node-RED-editor** | Open: iedereen kon de flow wijzigen | Login verplicht (`adminAuth` in [node-red/settings.js](node-red/settings.js)) |
| **Geheimen in de flow** | | Geen wachtwoorden in `flows.json`: [node-red/flows_cred.json](node-red/flows_cred.json) bevat enkel `${MQTT_NODERED_PASSWORD}`, Node-RED vult dat in uit de omgeving |
| **Grafana** | Zelfde wachtwoord als InfluxDB | Eigen wachtwoord, bij elke deploy gesynchroniseerd |
| **Portainer** | Admin-account pas aangemaakt bij eerste bezoek | Admin-wachtwoord vooraf ingesteld vanuit `.env` |

Het wachtwoordbestand van Mosquitto wordt **bij elke start opnieuw aangemaakt** door [mqtt5/init/start.sh](mqtt5/init/start.sh) (met `mosquitto_passwd`, dus gehasht), op basis van `MQTT_WEERSTATION_PASSWORD` en `MQTT_NODERED_PASSWORD`. Er staat dus nooit een wachtwoordbestand in git, en een nieuw wachtwoord in `.env` werkt na een herstart meteen.

**Getest** (lokaal):

| Test | Resultaat |
| :--- | :--- |
| Anoniem verbinden met de broker | `Connection Refused: not authorised` |
| Verbinden met een fout wachtwoord | `Connection Refused: not authorised` |
| `weerstation` probeert `weer/#` te lezen | ontvangt niets (ACL) |
| `nodered` probeert een valse meting te publiceren | wordt niet afgeleverd (ACL) |
| Node-RED-API zonder login | `401` |
| Node-RED-login juist / fout | `200` / `403` |
| Grafana-login juist / fout | `200` / `401` |

### Extra uitwerkingen

Naast de twee bonussen bevat het project ook: een spike-filter op basis van de mediaan, afgeleide waarden, alarmen op `weer/alarm`, een datakwaliteitsoverzicht in de dashboards, en automatische installatie van het InfluxDB-dashboard.

---

## Inloggegevens en wachtwoorden wijzigen

Alle gebruikers en wachtwoorden staan in [.env](.env).

**Belangrijk:** InfluxDB, Grafana en Portainer gebruiken hun wachtwoord uit `.env` enkel bij de **allereerste start** (lege Docker-volume). Daarna staan ze opgeslagen in de volume, en een rebuild of herstart verandert daar niets aan.

| Service | Wachtwoord wijzigen na de eerste start |
| :--- | :--- |
| Mosquitto (MQTT) | Pas `.env` aan en herstart: `docker compose up -d` |
| Node-RED | Pas `.env` aan en herstart: `docker compose up -d` |
| Grafana | Pas `.env` aan; de CI/CD-deploy zet het automatisch gelijk. Lokaal: `docker exec grafana grafana cli admin reset-admin-password "<nieuw>"` |
| InfluxDB | `docker exec -it influxdb influx user password --name admin` (vraagt het nieuwe wachtwoord) en pas daarna `.env` aan |
| InfluxDB-token | Niet zomaar wijzigen: Node-RED en Grafana gebruiken hem. Alles opnieuw opzetten (verwijdert de InfluxDB-data): `docker compose down` en `docker volume rm cloud_computing_influxdb-data cloud_computing_influxdb-config` |
| Portainer | In Portainer zelf: *My account → Change user password* |

---

## CI/CD met GitHub Actions & self-hosted runner

De pipeline staat in [.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml) en heeft twee jobs:

1. **CI — Build & Validate** (`ubuntu-latest`, bij elke `push` en `pull_request` op `main`):
   - Python-syntax (`py_compile`)
   - Configuratiebestanden: `flows.json`, `flows_cred.json` en beide dashboards als geldige JSON, `settings.js` (Node.js), de shell-scripts (`sh -n` / `bash -n`)
   - `docker compose config` en `docker compose build`: build-fouten zijn meteen zichtbaar in GitHub Actions
2. **CD — Deploy to Student VM** (`self-hosted`, enkel na geslaagde CI bij een push naar `main` of manuele start):
   - Controleert of Docker Compose recent genoeg is (≥ 2.23)
   - Stelt `.env` samen: basis is de `.env` uit de repository; elke ingevulde **GitHub Secret/Variable** met dezelfde naam overschrijft die waarde (bv. `INFLUXDB_ADMIN_PASSWORD`, `INFLUXDB_TOKEN`)
   - `docker compose pull` + `docker compose up -d --build --remove-orphans`: bestaande containers worden gestopt en vervangen
   - Zet het Grafana-wachtwoord gelijk met `.env` en ruimt oude images op

> **Beveiligingsprincipe:** GitHub maakt geen inkomende verbinding naar de studenten-VM. De runner op de VM maakt zelf een uitgaande verbinding naar GitHub en haalt de jobs op.

### Instellen van de studenten-VM (eenmalig)

1. **(Optioneel) GitHub Secrets** in *Settings → Secrets and variables → Actions*. Ze overschrijven de waarden uit `.env`. Momenteel ingesteld: `INFLUXDB_ADMIN_PASSWORD` en `INFLUXDB_TOKEN`.
2. **Self-hosted runner installeren** op de VM:
   - *Settings → Actions → Runners → New self-hosted runner* (Linux) en voer de getoonde download- en `./config.sh`-commando's uit op de VM.
   - Geef de runner-gebruiker toegang tot Docker:
     ```bash
     sudo usermod -aG docker $USER
     ```
   - Installeer de runner als `systemd`-service:
     ```bash
     sudo ./svc.sh install
     sudo ./svc.sh start
     sudo ./svc.sh status
     ```
3. Controleer onder *Settings → Actions → Runners* dat de runner **Idle (Online)** staat. Vanaf dan wordt elke push naar `main` automatisch gedeployed.

---

## Screenshots

### Geslaagde CI/CD-run (build + deploy naar de studenten-VM)
![GitHub Actions run](docs/screenshots/github-actions-run.png)

### Node-RED-flow
Validatie, spike-filter, afgeleide waarden en alarmen. Onder de nodes staan de live tellers (geldig/afgewezen per reden, geschreven naar InfluxDB).

![Node-RED flow](docs/screenshots/NodeRed_flow.png)

### InfluxDB-dashboard
Live meters, gemiddelden over 1 uur (groen) en 24 uur (oranje), grafieken en datakwaliteit.

![InfluxDB dashboard](docs/screenshots/InfluxDB_dashboard.png)

### Grafana-dashboard (bonus 1)

![Grafana dashboard](docs/screenshots/grafana_dashboard.png)

### Portainer
Alle containers van de stack `cloud_computing` draaien.

![Portainer](docs/screenshots/portainer_overview.png)
