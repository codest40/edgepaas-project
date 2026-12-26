#!/bin/bash
set -euo pipefail

TOKEN="${DUCKDNS_TOKEN:?❌ DUCKDNS_TOKEN is required}"

APP_DOMAIN="edgepaas"
MONITORING_DOMAIN="edgepaas-monitoring"

IP=$(curl -fsS https://checkip.amazonaws.com)

for DOMAIN in "$APP_DOMAIN" "$MONITORING_DOMAIN"; do
    echo "Updating DuckDNS: $DOMAIN -> $IP"

    RESPONSE=$(curl -fsS \
        "https://www.duckdns.org/update?domains=$DOMAIN&token=$TOKEN&ip=$IP")

    if [[ "$RESPONSE" != "OK" ]]; then
        echo "❌ DuckDNS update failed for $DOMAIN: $RESPONSE"
        exit 1
    fi

    echo "✅ DuckDNS updated: $DOMAIN"
done

echo "✅ All DuckDNS domains updated successfully"
