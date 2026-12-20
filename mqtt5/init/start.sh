#!/bin/sh
# Startscript van de Mosquitto-container.
# Maakt het wachtwoordbestand en de ACL aan vanuit de omgevingsvariabelen (.env)
# en start daarna Mosquitto via het originele entrypoint van het image.
set -e
: "${MQTT_WEERSTATION_PASSWORD:?MQTT_WEERSTATION_PASSWORD ontbreekt (zie .env)}"
: "${MQTT_NODERED_PASSWORD:?MQTT_NODERED_PASSWORD ontbreekt (zie .env)}"

PWFILE=/mosquitto/data/pwfile
ACLFILE=/mosquitto/data/acl

rm -f "$PWFILE"
mosquitto_passwd -c -b "$PWFILE" weerstation "$MQTT_WEERSTATION_PASSWORD"
mosquitto_passwd -b "$PWFILE" nodered "$MQTT_NODERED_PASSWORD"
cp /mosquitto/config/acl "$ACLFILE"

# Mosquitto weigert (in toekomstige versies) bestanden die voor iedereen leesbaar zijn.
chown mosquitto:mosquitto "$PWFILE" "$ACLFILE"
chmod 0700 "$PWFILE" "$ACLFILE"
echo "start.sh: wachtwoordbestand en ACL aangemaakt voor weerstation en nodered"

exec /docker-entrypoint.sh /usr/sbin/mosquitto -c /mosquitto/config/mosquitto.conf
