# Reflectiedocument en taakverdeling: Cloud Computing

## Groepsleden

- **Naam 1:** Dries Vandenbroucke;
- **Naam 2:** Warre Demey.

---

## Taakverdeling

| Onderdeel | Verantwoordelijke(n) | Toelichting |
| :--- | :--- | :--- |
| Python-weerstationsimulator | Dries | Genereren van realistische weermetingen en bewust foute metingen via MQTT |
| MQTT-broker (Mosquitto) | Dries | Configuratie van de broker en de topics binnen het Docker-netwerk |
| Node-RED-dataverwerking | Warre | Inlezen van de MQTT-data, validatie en filtering via function nodes |
| InfluxDB en dashboard | Dries | Opslag en automatische dashboard-template (live, 1 u en 24 u) |
| Docker Compose en Portainer | Warre | Orchestratie van de volledige stack en containerbeheer |
| CI/CD (GitHub Actions + runner op de VM) | Warre | Automatische build, validatie en deployment op de studenten-VM |
| Grafana (bonus 1) | Warre | Geprovisioneerde datasource en dashboard |
| Beveiliging (bonus 2) | Dries | MQTT-login met ACL, login op de Node-RED-editor, wachtwoorden via `.env` |
| Documentatie en reflectie | Dries en Warre | Technische documentatie (`README.md`) en dit reflectiedocument |

Hoewel iedereen eigen onderdelen had, werkten we voor het geheel nauw samen. Een wijziging aan de generator had bv. meteen gevolgen voor de validatie in Node-RED en voor het dashboard, waardoor we elkaars werk telkens mee moesten testen.

---

## Reflectie

### Wat liep goed?

- De volledige stack start met één commando (`docker compose up -d --build`). Ook de InfluxDB-organisatie, de bucket, beide dashboards en de Grafana-datasource worden automatisch aangemaakt, zodat er na een nieuwe installatie niets manueel ingesteld moet worden;
- De CI/CD-pipeline werkte vrij snel. Na een push naar `main` wordt de stack eerst op GitHub gebouwd en gecontroleerd, en daarna via de runner automatisch op de studenten-VM uitgerold;
- Doordat het weerstation bewust foute metingen meestuurt, konden we de validatie in Node-RED echt aantonen. We vergeleken de fouten die de generator meldde met wat Node-RED afwees, en die kwamen één op één overeen;
- Het werk verdelen via GitHub-issues gaf een duidelijk overzicht van wie waarmee bezig was.

### Welke uitdagingen kwamen we tegen en hoe hebben we ze opgelost?

- **Docker Hub niet bereikbaar.** Bij de eerste build kon Docker de images niet ophalen (`failed to fetch anonymous token`), terwijl Docker Hub vanuit Windows zelf wel bereikbaar was. Het probleem zat in de interne proxy van Docker Desktop. Na een herstart van Docker Desktop en een nieuwe poging lukte het wel;
- **Docker Desktop opende niet meer.** De containers draaiden, maar het venster en het pictogram verschenen niet. In de logbestanden vonden we de oorzaak: een beschadigd programmabestand (`Integrity check failed for asar archive`), waarschijnlijk door een onderbroken update. Een herinstallatie over de bestaande installatie heen loste dit op, zonder dat we images of data verloren;
- **Wachtwoord van InfluxDB werkte niet.** Na een aanpassing van het wachtwoord in `.env` en een rebuild konden we niet meer inloggen. InfluxDB gebruikt die instellingen echter enkel bij de allereerste start en bewaart ze daarna in de Docker-volume. Daarom pasten we het wachtwoord in InfluxDB zelf aan. We documenteerden dit gedrag ook in de README, omdat Grafana en Portainer op dezelfde manier werken;
- **Spike-filter wees correcte metingen af.** Onze eerste spike-filter vergeleek elke meting met de vorige. Na een natuurlijke windstoot werd daardoor een gewone meting als "sprong" afgewezen, en een echte sprong net doorgelaten. We vergelijken nu met de mediaan van de laatste vijf geldige metingen, die door één uitschieter niet verstoord wordt;
- **Een lus in Node-RED.** Node-RED abonneert op `weer/#` en publiceert zelf op `weer/fouten` en `weer/alarm`. Die berichten kwamen dus opnieuw binnen. Een switch-node sorteert ze nu vooraf uit;
- **Rechten op de studenten-VM.** De runner had geen schrijfrechten op de mappen die we rechtstreeks in de containers koppelden (bind mounts). Voor Mosquitto stapten we over op Docker-volumes, en Node-RED laten we als root draaien;
- **Geheimen buiten de code houden.** De InfluxDB-token en het MQTT-wachtwoord mochten niet in `flows.json` staan. Node-RED leest ze nu uit omgevingsvariabelen, zodat alle wachtwoorden op één plaats staan, namelijk in `.env`.

### Belangrijkste leerpunten

- We leerden het verschil tussen wat in een image zit, wat in een volume bewaard wordt en wat via een omgevingsvariabele binnenkomt. Veel van onze problemen kwamen voort uit een instelling die op een andere plaats bewaard werd dan we dachten;
- Configuratie als code (dashboards, datasources, broker-instellingen) maakt een systeem reproduceerbaar. Wat in de repository staat, wordt bij elke deploy op dezelfde manier opgebouwd;
- Bij CI/CD hoeft de server niet bereikbaar te zijn vanaf het internet. De runner op de VM legt zelf de verbinding met GitHub en haalt zijn opdrachten op;
- Beveiliging bestaat uit kleine, concrete stappen: geen anonieme toegang tot de broker, per gebruiker enkel de rechten die nodig zijn (least privilege) en een login op elke beheerinterface;
- Een validatie bouw je het best samen met de foute data om ze te testen. Pas door bewust foute metingen te genereren, zagen we waar onze eerste versie tekortschoot.

Al bij al zijn we tevreden over het resultaat. We hebben niet alleen de afzonderlijke onderdelen leren gebruiken, maar ook ervaren hoe ze op elkaar inwerken.
