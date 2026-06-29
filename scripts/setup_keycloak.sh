#!/bin/bash
# scripts/setup_keycloak.sh
# Run ONCE after deploying infrastructure/auth/keycloak/*.yaml

set -e

echo "=== Keycloak Setup ==="
echo "Waiting for Keycloak to be ready..."
kubectl wait --for=condition=ready pod -n keycloak -l app=keycloak --timeout=180s

KC_POD=$(kubectl get pod -n keycloak -l app=keycloak -o jsonpath='{.items[0].metadata.name}')
echo "Using pod: $KC_POD"

echo "1. Logging in as admin..."
kubectl exec -n keycloak $KC_POD -- /opt/keycloak/bin/kcadm.sh config credentials \
  --server http://localhost:8080 --realm master --user admin --password admin

echo "2. Creating 'boutique' realm..."
kubectl exec -n keycloak $KC_POD -- /opt/keycloak/bin/kcadm.sh create realms \
  -s realm=boutique -s enabled=true 2>/dev/null || echo "  (realm already exists)"

echo "3. Creating OIDC client 'boutique-frontend'..."
kubectl exec -n keycloak $KC_POD -- /opt/keycloak/bin/kcadm.sh create clients -r boutique \
  -s clientId=boutique-frontend \
  -s enabled=true \
  -s protocol=openid-connect \
  -s publicClient=false \
  -s secret=boutique-secret \
  -s 'redirectUris=["http://boutique.local:8080/oauth2/callback"]' \
  -s 'webOrigins=["*"]' \
  -s standardFlowEnabled=true 2>/dev/null || echo "  (client already exists)"

echo "4. Creating test user 'sven' (password: svenpass)..."
kubectl exec -n keycloak $KC_POD -- /opt/keycloak/bin/kcadm.sh create users -r boutique \
  -s username=sven -s enabled=true 2>/dev/null || echo "  (user already exists)"
kubectl exec -n keycloak $KC_POD -- /opt/keycloak/bin/kcadm.sh set-password -r boutique \
  --username sven --new-password svenpass

echo ""
echo "=== Setup Complete! ==="
echo ""
echo "Access:"
echo "  - Boutique:        http://boutique.local:8080/"
echo "  - Keycloak Admin:  http://auth.local:8080/"
echo "  - Login:           sven / svenpass"
echo ""
echo "REMINDER: Make sure /etc/hosts contains:"
echo "  127.0.0.1 boutique.local auth.local audit.local ocr.local grafana.local"
