#!/bin/bash
set -e
echo "This script would create namespaces, install ArgoCD, and prepare cluster..."
kubectl create namespace wwt-platform || true
