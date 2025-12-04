#!/bin/bash

set -e

echo "Creating directory structure..."

mkdir -p apps/fastapi-app/app
mkdir -p apps/fastapi-app/k8s
mkdir -p apps/nodejs-worker
mkdir -p apps/helm-chart/templates
mkdir -p apps/operator
mkdir -p platform-services/rabbitmq
mkdir -p platform-services/mongodb
mkdir -p platform-services/postgresql
mkdir -p platform-services/solr
mkdir -p gitops/argo-apps
mkdir -p monitoring/prometheus
mkdir -p monitoring/grafana
mkdir -p monitoring/loki
mkdir -p monitoring/jaeger
mkdir -p scripts
mkdir -p cicd
mkdir -p docs
mkdir -p .github/workflows

########################################
# FASTAPI APP (Python)
########################################
cat << 'PY' > apps/fastapi-app/app/main.py
from fastapi import FastAPI, Depends
from pydantic import BaseModel
import os
import logging
import time

app = FastAPI(title="WWT Platform Lab - FastAPI Service")

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("fastapi-app")

class Message(BaseModel):
    message: str

@app.get("/health")
def health():
    return {"status": "ok", "service": "fastapi-app", "timestamp": time.time()}

@app.post("/publish")
def publish(msg: Message):
    # In a real system, this would publish to RabbitMQ
    logger.info(f"Received message to publish: {msg.message}")
    return {"status": "queued", "message": msg.message}

@app.get("/config")
def config():
    return {
        "mongo_uri": os.getenv("MONGO_URI", "not-set"),
        "rabbitmq_host": os.getenv("RABBITMQ_HOST", "not-set"),
        "postgres_host": os.getenv("POSTGRES_HOST", "not-set"),
        "solr_url": os.getenv("SOLR_URL", "not-set")
    }
PY

cat << 'TXT' > apps/fastapi-app/requirements.txt
fastapi
uvicorn[standard]
pydantic
TXT

cat << 'DOCKER' > apps/fastapi-app/Dockerfile
FROM python:3.11-alpine AS builder

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY app/ app/

RUN addgroup -S appgroup && adduser -S appuser -G appgroup
USER appuser

EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
DOCKER

########################################
# NODE.JS WORKER
########################################
cat << 'JS' > apps/nodejs-worker/index.js
const amqp = require("amqplib");
const process = require("process");

const RABBITMQ_URL = process.env.RABBITMQ_URL || "amqp://guest:guest@rabbitmq:5672";

async function start() {
  console.log("Node.js worker starting...");
  try {
    const conn = await amqp.connect(RABBITMQ_URL);
    const channel = await conn.createChannel();
    const queue = "wwt_jobs";

    await channel.assertQueue(queue, { durable: true });
    console.log("Waiting for messages in queue:", queue);

    channel.consume(queue, msg => {
      if (msg !== null) {
        const content = msg.content.toString();
        console.log("Processing message:", content);
        channel.ack(msg);
      }
    });
  } catch (err) {
    console.error("Worker error:", err);
    process.exit(1);
  }
}

start();
JS

cat << 'JSON' > apps/nodejs-worker/package.json
{
  "name": "wwt-nodejs-worker",
  "version": "1.0.0",
  "main": "index.js",
  "scripts": {
    "start": "node index.js"
  },
  "dependencies": {
    "amqplib": "^0.10.3"
  }
}
JSON

cat << 'DOCKER' > apps/nodejs-worker/Dockerfile
FROM node:20-alpine

WORKDIR /usr/src/app
COPY package.json package-lock.json* ./
RUN npm install --omit=dev || npm install
COPY . .

USER node
CMD ["npm", "start"]
DOCKER

########################################
# HELM CHART FOR APPS
########################################
cat << 'YAML' > apps/helm-chart/Chart.yaml
apiVersion: v2
name: wwt-platform-apps
description: Helm chart for FastAPI app and Node.js worker
type: application
version: 0.1.0
appVersion: "1.0.0"
YAML

cat << 'YAML' > apps/helm-chart/values.yaml
fastapi:
  image: "ghcr.io/your-user/fastapi-app:latest"
  replicas: 2
  resources:
    limits:
      cpu: "500m"
      memory: "256Mi"
  service:
    type: ClusterIP
    port: 8000

worker:
  image: "ghcr.io/your-user/nodejs-worker:latest"
  replicas: 1
  resources:
    limits:
      cpu: "300m"
      memory: "256Mi"

ingress:
  enabled: true
  host: "fastapi.local"
YAML

cat << 'YAML' > apps/helm-chart/templates/fastapi-deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: fastapi-app
spec:
  replicas: {{ .Values.fastapi.replicas }}
  selector:
    matchLabels:
      app: fastapi-app
  template:
    metadata:
      labels:
        app: fastapi-app
    spec:
      containers:
        - name: fastapi-app
          image: {{ .Values.fastapi.image }}
          ports:
            - containerPort: 8000
          env:
            - name: MONGO_URI
              value: "mongodb://mongo:27017/wwt"
            - name: RABBITMQ_HOST
              value: "rabbitmq"
            - name: POSTGRES_HOST
              value: "postgresql"
            - name: SOLR_URL
              value: "http://solr:8983/solr"
          resources:
{{- toYaml .Values.fastapi.resources | nindent 12 }}
YAML

cat << 'YAML' > apps/helm-chart/templates/fastapi-service.yaml
apiVersion: v1
kind: Service
metadata:
  name: fastapi-app
spec:
  type: {{ .Values.fastapi.service.type }}
  selector:
    app: fastapi-app
  ports:
    - name: http
      port: {{ .Values.fastapi.service.port }}
      targetPort: 8000
YAML

cat << 'YAML' > apps/helm-chart/templates/worker-deployment.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: nodejs-worker
spec:
  replicas: {{ .Values.worker.replicas }}
  selector:
    matchLabels:
      app: nodejs-worker
  template:
    metadata:
      labels:
        app: nodejs-worker
    spec:
      containers:
        - name: nodejs-worker
          image: {{ .Values.worker.image }}
          env:
            - name: RABBITMQ_URL
              value: "amqp://guest:guest@rabbitmq:5672"
          resources:
{{- toYaml .Values.worker.resources | nindent 12 }}
YAML

cat << 'YAML' > apps/helm-chart/templates/ingress.yaml
{{- if .Values.ingress.enabled }}
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: fastapi-app
spec:
  rules:
    - host: {{ .Values.ingress.host }}
      http:
        paths:
          - path: /
            pathType: Prefix
            backend:
              service:
                name: fastapi-app
                port:
                  number: {{ .Values.fastapi.service.port }}
{{- end }}
YAML

########################################
# SIMPLE PYTHON OPERATOR (KOPF)
########################################
cat << 'PY' > apps/operator/operator.py
import kopf
import kubernetes
import yaml
import os

@kopf.on.create('wwt.io', 'v1', 'platformapps')
def create_fn(spec, name, namespace, **kwargs):
    api = kubernetes.client.AppsV1Api()
    app_image = spec.get('image', 'nginx:alpine')
    replicas = spec.get('replicas', 1)

    deployment = {
        "apiVersion": "apps/v1",
        "kind": "Deployment",
        "metadata": {"name": name, "namespace": namespace},
        "spec": {
            "replicas": replicas,
            "selector": {"matchLabels": {"app": name}},
            "template": {
                "metadata": {"labels": {"app": name}},
                "spec": {
                    "containers": [{
                        "name": name,
                        "image": app_image,
                        "ports": [{"containerPort": 80}]
                    }]
                }
            }
        }
    }

    api.create_namespaced_deployment(namespace=namespace, body=deployment)

    kopf.info(body=deployment, reason="Created", message=f"PlatformApp {name} created")


PY

cat << 'TXT' > apps/operator/requirements.txt
kopf
kubernetes
pyyaml
TXT

cat << 'DOCKER' > apps/operator/Dockerfile
FROM python:3.11-alpine

WORKDIR /operator
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY operator.py .

CMD ["kopf", "run", "--standalone", "operator.py"]
DOCKER

cat << 'YAML' > apps/operator/crd-platformapp.yaml
apiVersion: apiextensions.k8s.io/v1
kind: CustomResourceDefinition
metadata:
  name: platformapps.wwt.io
spec:
  group: wwt.io
  versions:
    - name: v1
      served: true
      storage: true
      schema:
        openAPIV3Schema:
          type: object
          properties:
            spec:
              type: object
              properties:
                image:
                  type: string
                replicas:
                  type: integer
  scope: Namespaced
  names:
    plural: platformapps
    singular: platformapp
    kind: PlatformApp
YAML

cat << 'YAML' > apps/operator/sample-platformapp.yaml
apiVersion: wwt.io/v1
kind: PlatformApp
metadata:
  name: sample-platform-app
spec:
  image: nginx:alpine
  replicas: 1
YAML

########################################
# PLATFORM SERVICES (SIMPLE MANIFESTS)
########################################
cat << 'YAML' > platform-services/rabbitmq/rabbitmq.yaml
apiVersion: v1
kind: Service
metadata:
  name: rabbitmq
spec:
  ports:
    - port: 5672
      targetPort: 5672
  selector:
    app: rabbitmq

---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: rabbitmq
spec:
  replicas: 1
  selector:
    matchLabels:
      app: rabbitmq
  template:
    metadata:
      labels:
        app: rabbitmq
    spec:
      containers:
        - name: rabbitmq
          image: rabbitmq:3-management
          ports:
            - containerPort: 5672
            - containerPort: 15672
YAML

cat << 'YAML' > platform-services/mongodb/mongo.yaml
apiVersion: v1
kind: Service
metadata:
  name: mongo
spec:
  ports:
    - port: 27017
      targetPort: 27017
  selector:
    app: mongo

---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: mongo
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mongo
  template:
    metadata:
      labels:
        app: mongo
    spec:
      containers:
        - name: mongo
          image: mongo:6
          ports:
            - containerPort: 27017
YAML

cat << 'YAML' > platform-services/postgresql/postgres.yaml
apiVersion: v1
kind: Service
metadata:
  name: postgresql
spec:
  ports:
    - port: 5432
      targetPort: 5432
  selector:
    app: postgresql

---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: postgresql
spec:
  replicas: 1
  selector:
    matchLabels:
      app: postgresql
  template:
    metadata:
      labels:
        app: postgresql
    spec:
      containers:
        - name: postgresql
          image: postgres:15
          env:
            - name: POSTGRES_PASSWORD
              value: "wwtpassword"
            - name: POSTGRES_USER
              value: "wwtuser"
            - name: POSTGRES_DB
              value: "wwtdb"
          ports:
            - containerPort: 5432
YAML

cat << 'YAML' > platform-services/solr/solr.yaml
apiVersion: v1
kind: Service
metadata:
  name: solr
spec:
  ports:
    - port: 8983
      targetPort: 8983
  selector:
    app: solr

---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: solr
spec:
  replicas: 1
  selector:
    matchLabels:
      app: solr
  template:
    metadata:
      labels:
        app: solr
    spec:
      containers:
        - name: solr
          image: solr:9
          ports:
            - containerPort: 8983
YAML

########################################
# GITOPS / ARGOCD
########################################
cat << 'YAML' > gitops/app-of-apps.yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: wwt-platform-app-of-apps
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/your-user/wwt-platform-lab.git
    targetRevision: main
    path: gitops/argo-apps
  destination:
    server: https://kubernetes.default.svc
    namespace: wwt-platform
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
YAML

cat << 'YAML' > gitops/argo-apps/apps.yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: wwt-platform-apps
  namespace: argocd
spec:
  project: default
  source:
    repoURL: https://github.com/your-user/wwt-platform-lab.git
    targetRevision: main
    path: apps/helm-chart
  destination:
    server: https://kubernetes.default.svc
    namespace: wwt-platform
  syncPolicy:
    automated:
      prune: true
      selfHeal: true
YAML

########################################
# MONITORING PLACEHOLDERS
########################################
cat << 'YAML' > monitoring/prometheus/values.yaml
# Example values to be used with kube-prometheus-stack or Prometheus Helm chart.
alertingRules:
  - alert: HighErrorRate
    expr: rate(http_requests_total{status=~"5.."}[5m]) > 0
    for: 5m
    labels:
      severity: warning
    annotations:
      description: High error rate detected
YAML

cat << 'YAML' > monitoring/grafana/dashboards.yaml
# Placeholder for Grafana dashboards definition.
YAML

cat << 'YAML' > monitoring/loki/values.yaml
# Placeholder for Loki logging config.
YAML

cat << 'YAML' > monitoring/jaeger/values.yaml
# Placeholder for Jaeger tracing config.
YAML

########################################
# SCRIPTS
########################################
cat << 'SH' > scripts/cluster-setup.sh
#!/bin/bash
set -e
echo "This script would create namespaces, install ArgoCD, and prepare cluster..."
kubectl create namespace wwt-platform || true
SH
chmod +x scripts/cluster-setup.sh

cat << 'SH' > scripts/deploy-operator.sh
#!/bin/bash
set -e
kubectl apply -f apps/operator/crd-platformapp.yaml
echo "Apply Operator deployment using your preferred method (Helm, YAML, or OLM)."
SH
chmod +x scripts/deploy-operator.sh

cat << 'SH' > scripts/health-check.sh
#!/bin/bash
set -e
kubectl get pods -n wwt-platform
SH
chmod +x scripts/health-check.sh

########################################
# CI/CD (GitHub Actions)
########################################
cat << 'YAML' > .github/workflows/secure-ci.yaml
name: WWT Platform Lab - Secure CI

on:
  push:
    branches: [ "main" ]
  pull_request:

jobs:
  build-and-scan:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Set up Python
        uses: actions/setup-python@v4
        with:
          python-version: "3.11"

      - name: Install FastAPI deps
        run: |
          pip install --upgrade pip
          pip install -r apps/fastapi-app/requirements.txt

      - name: Run Bandit
        run: |
          pip install bandit
          bandit -r apps/fastapi-app/app || true

      - name: Set up Node
        uses: actions/setup-node@v4
        with:
          node-version: "20"

      - name: Install Node worker deps
        run: |
          cd apps/nodejs-worker
          npm install

      - name: Build Docker images (FastAPI + worker)
        run: |
          docker build -t fastapi-app:ci ./apps/fastapi-app
          docker build -t nodejs-worker:ci ./apps/nodejs-worker

      - name: Install Trivy
        run: |
          sudo apt-get update -y
          sudo apt-get install -y wget apt-transport-https gnupg lsb-release
          wget -qO - https://aquasecurity.github.io/trivy-repo/deb/public.key | sudo apt-key add -
          echo "deb https://aquasecurity.github.io/trivy-repo/deb $(lsb_release -sc) main" | sudo tee /etc/apt/sources.list.d/trivy.list
          sudo apt-get update -y
          sudo apt-get install -y trivy

      - name: Scan FastAPI image
        run: |
          trivy image --no-progress fastapi-app:ci || true

      - name: Scan worker image
        run: |
          trivy image --no-progress nodejs-worker:ci || true
YAML

########################################
# DOCS
########################################
cat << 'MD' > docs/architecture.md
# WWT Platform Engineering Lab - Architecture

This lab simulates a hybrid cloud platform aligned with responsibilities of a Senior Platform Engineer:
- FastAPI microservice
- Node.js worker for RabbitMQ
- Platform services: RabbitMQ, MongoDB, PostgreSQL, Solr
- Kubernetes/OpenShift-ready Helm chart
- GitOps using ArgoCD
- Custom Operator managing PlatformApp CRD
- Monitoring stubs for Prometheus/Grafana/Loki/Jaeger
MD

cat << 'MD' > docs/operator-design.md
# PlatformApp Operator Design

CRD: PlatformApp (wwt.io/v1)

Fields:
- spec.image
- spec.replicas

The operator reacts to create events and provisions a matching Deployment.

Future extensions:
- Service and Ingress creation
- Wiring in platform services (RabbitMQ, MongoDB, etc.)
MD

cat << 'MD' > docs/troubleshooting.md
# Troubleshooting

Common issues:
- Pods not starting: check image pull and environment variables.
- Operator not reacting: ensure CRD and permissions are applied.
- ArgoCD sync issues: verify repo URL and path in app-of-apps.
MD

########################################
# ROOT README
########################################
cat << 'MD' > README.md
# WWT Platform Engineering Lab

This repository is a hands-on lab designed to showcase platform engineering skills similar to those used at World Wide Technology:

- FastAPI microservice and Node.js worker
- RabbitMQ, MongoDB, PostgreSQL, Solr platform services
- Kubernetes/OpenShift-ready Helm chart
- Custom Kubernetes Operator (Python + Kopf)
- GitOps via ArgoCD (App-of-Apps pattern)
- Secure CI pipeline with GitHub Actions and Trivy
- Automation scripts and documentation

## How to Use

1. Run \`scripts/cluster-setup.sh\` to prep your cluster (Minikube, Kind, OpenShift Local, etc.).
2. Build and push Docker images for the FastAPI app and Node.js worker.
3. Install ArgoCD and apply \`gitops/app-of-apps.yaml\`.
4. Explore the Operator, Helm chart, and platform services.

This is an excellent portfolio project for platform/DevOps/SRE roles.

MD

echo "WWT Platform Lab project files created successfully."
