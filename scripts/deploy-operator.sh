#!/bin/bash
set -e
kubectl apply -f apps/operator/crd-platformapp.yaml
echo "Apply Operator deployment using your preferred method (Helm, YAML, or OLM)."
