#!/bin/bash
# scripts/setup_vault.sh

echo "Waiting for Vault pod to be ready..."
kubectl wait --for=condition=Ready pod/vault-0 -n vault --timeout=300s

echo "Initializing Vault..."
# init and save keys to file
kubectl exec -n vault vault-0 -- vault operator init -key-shares=1 -key-threshold=1 -format=json > vault-keys.json

UNSEAL_KEY=$(jq -r ".unseal_keys_b64[0]" vault-keys.json)
ROOT_TOKEN=$(jq -r ".root_token" vault-keys.json)

echo "Unseal Key: $UNSEAL_KEY"
echo "Root Token: $ROOT_TOKEN"

echo "Unsealing Vault..."
kubectl exec -n vault vault-0 -- vault operator unseal $UNSEAL_KEY

echo "Enabling KV secret engine..."
kubectl exec -n vault vault-0 -- /bin/sh -c "export VAULT_TOKEN=$ROOT_TOKEN; vault secrets enable -path=secret kv-v2"

echo "Creating Audit DB Secret in Vault..."
kubectl exec -n vault vault-0 -- /bin/sh -c "export VAULT_TOKEN=$ROOT_TOKEN; vault kv put secret/audit-service db_password=auditpassword db_user=audituser"

echo "Enable Kubernetes Auth..."
kubectl exec -n vault vault-0 -- /bin/sh -c "export VAULT_TOKEN=$ROOT_TOKEN; vault auth enable kubernetes"
kubectl exec -n vault vault-0 -- /bin/sh -c "export VAULT_TOKEN=$ROOT_TOKEN; vault write auth/kubernetes/config \
    kubernetes_host=\"https://\$KUBERNETES_PORT_443_TCP_ADDR:443\""

echo "Create Policy for Audit Service..."
kubectl exec -n vault vault-0 -- /bin/sh -c "export VAULT_TOKEN=$ROOT_TOKEN; vault policy write audit-policy - <<EOF
path \"secret/data/audit-service\" {
  capabilities = [\"read\"]
}
EOF"

echo "Create Role for Audit Service..."
kubectl exec -n vault vault-0 -- /bin/sh -c "export VAULT_TOKEN=$ROOT_TOKEN; vault write auth/kubernetes/role/audit-role \
    bound_service_account_names=audit-service \
    bound_service_account_namespaces=boutique-dev \
    policies=audit-policy \
    ttl=24h"

echo "Vault Setup Complete!"
echo "Keys saved in vault-keys.json (DO NOT COMMIT THIS FILE)"
