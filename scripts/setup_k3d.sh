#!/bin/bash

# Configuration variables
CLUSTER_NAME="projet-etude"
REGISTRY_NAME="registry.localhost"
REGISTRY_PORT="5000"

# Check for k3d
if ! command -v k3d &> /dev/null; then
    echo "Error: k3d is not installed."
    echo "Please install k3d using the following command (for WSL/Linux):"
    echo "wget -q -O - https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | bash"
    echo ""
    echo "After installation, verify with: k3d version"
    exit 1
fi

# 1. Create local registry if it doesn't exist
if ! k3d registry list | grep -q "$REGISTRY_NAME"; then
    echo "Creating local registry '$REGISTRY_NAME'..."
    k3d registry create "$REGISTRY_NAME" --port "$REGISTRY_PORT"
else
    echo "Registry '$REGISTRY_NAME' already exists."
fi

# 2. Create k3d cluster
if ! k3d cluster list | grep -q "$CLUSTER_NAME"; then
    echo "Creating k3d cluster '$CLUSTER_NAME'..."
    # Map port 80 and 443 for Ingress
    # Connect to local registry
    # Ensure traefik is enabled (default) or disabled based on preference
    # Using agents 2 for worker nodes
    
    k3d cluster create "$CLUSTER_NAME" \
        --api-port 6550 \
        -p "8080:80@loadbalancer" \
        -p "8443:443@loadbalancer" \
        --registry-use "k3d-$REGISTRY_NAME:$REGISTRY_PORT" \
        --agents 2
        
    echo "Cluster '$CLUSTER_NAME' created."
else
    echo "Cluster '$CLUSTER_NAME' already exists."
fi

# 3. Create Namespaces
echo "Creating Namespaces..."
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace observability --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace vault --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace boutique-dev --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace boutique-prod --dry-run=client -o yaml | kubectl apply -f -

echo "Initialization complete. Current context:"
kubectl config current-context
