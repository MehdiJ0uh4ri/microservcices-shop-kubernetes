#!/bin/bash
# scripts/setup_eso.sh

# Ensure jq is installed
if ! command -v jq &> /dev/null; then
    echo "jq is required but not installed. Installing..."
    sudo apt-get update && sudo apt-get install -y jq
fi

# Get Root Token from the file created by setup_vault.sh
if [ ! -f vault-keys.json ]; then
    echo "Error: vault-keys.json not found. Run setup_vault.sh first!"
    exit 1
fi

ROOT_TOKEN=$(jq -r ".root_token" vault-keys.json)

echo "Enabling Vault to accept Kubernetes Auth from External Secrets Operator..."

# 1. Create Policy for ESO (allows reading any secret)
kubectl exec -n vault vault-0 -- /bin/sh -c "export VAULT_TOKEN=$ROOT_TOKEN; vault policy write external-secrets-policy - <<EOF
path \"secret/data/*\" {
  capabilities = [\"read\"]
}
EOF"

# 2. Create Role for ESO
# We assume ESO is installed in 'external-secrets' namespace with SA 'external-secrets'
# You can verify with: kubectl get sa -n external-secrets
kubectl exec -n vault vault-0 -- /bin/sh -c "export VAULT_TOKEN=$ROOT_TOKEN; vault write auth/kubernetes/role/external-secrets-role \
    bound_service_account_names=external-secrets \
    bound_service_account_namespaces=external-secrets \
    policies=external-secrets-policy \
    ttl=24h"

echo "ESO Configuration in Vault Complete!"
