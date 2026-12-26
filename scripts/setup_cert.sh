
#!/bin/bash
set -euo pipefail

DOMAIN="${DOMAIN:-edgepaas.duckdns.org}"
MONITORING_DOMAIN="${MONITORING_DOMAIN:-edgepaas-monitoring.duckdns.org}"
EMAIL=${EMAIL_TO:-}
CERTBOT_BIN=$(which certbot || echo "/usr/local/bin/certbot")
CERT_FILE="/etc/letsencrypt/live/$DOMAIN/fullchain.pem"
DUCKDNS_TOKEN=${DUCKDNS_TOKEN:-}

# -----------------------------
# Validate environment
# -----------------------------
if [[ -z "$EMAIL" ]]; then
    echo "❌ No email provided. Please set EMAIL_TO environment variable."
    exit 1
fi

if [[ -z "$DUCKDNS_TOKEN" ]]; then
    echo "❌ No DuckDNS token provided. Please set DUCKDNS_TOKEN environment variable."
    exit 1
fi

if [[ ! -x "$CERTBOT_BIN" ]]; then
    echo "❌ Certbot not found at $CERTBOT_BIN"
    exit 1
fi

sudo mkdir -p /opt/edgepaas

# -----------------------------
# Prepare DuckDNS credentials for Certbot DNS plugin
# -----------------------------
DUCKDNS_INI=/opt/edgepaas/duckdns.ini

sudo tee "$DUCKDNS_INI" > /dev/null <<EOF
dns_duckdns_token = $DUCKDNS_TOKEN
EOF

sudo chmod 600 "$DUCKDNS_INI"

# -----------------------------
# Ensure certificate exists and covers both domains
# -----------------------------
if [[ -f "$CERT_FILE" ]] \
    && sudo openssl x509 -checkend 0 -noout -in "$CERT_FILE" \
    && sudo openssl x509 -checkhost "$DOMAIN" -noout -in "$CERT_FILE" \
    && sudo openssl x509 -checkhost "$MONITORING_DOMAIN" -noout -in "$CERT_FILE"; then

    echo "✅ Certificate already exists, is valid, and covers both domains. Skipping issuance."

else
    echo "❌ Certificate missing, expired, or missing a required domain. Issuing via DuckDNS DNS-01..."

    sudo "$CERTBOT_BIN" certonly \
        --authenticator dns-duckdns \
        --dns-duckdns-credentials "$DUCKDNS_INI" \
        --dns-duckdns-propagation-seconds 30 \
        -d "$DOMAIN" \
        -d "$MONITORING_DOMAIN" \
        --non-interactive \
        --agree-tos \
        -m "$EMAIL"
fi

echo "✅ SSL setup complete for $DOMAIN and $MONITORING_DOMAIN"
