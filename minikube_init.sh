#!/bin/bash
set -e

MINIKUBE_IP=192.168.200.200
MINIKUBE_CPUS=6
MINIKUBE_MEMORY=6g

echo "=== Minikube ==="
minikube status &>/dev/null || minikube start --static-ip=$MINIKUBE_IP --cpus=$MINIKUBE_CPUS --memory=$MINIKUBE_MEMORY

echo "=== Dashboard ==="
minikube addons enable dashboard &>/dev/null || true

until kubectl get svc kubernetes-dashboard -n kubernetes-dashboard &>/dev/null; do
  sleep 2
done

kubectl patch svc kubernetes-dashboard -n kubernetes-dashboard \
  -p '{"spec": {"type": "NodePort"}}' &>/dev/null || true

DASHBOARD_PORT=$(kubectl get svc kubernetes-dashboard -n kubernetes-dashboard \
  -o jsonpath='{.spec.ports[0].nodePort}')

echo "=== Redpanda ==="
helm repo add redpanda https://charts.redpanda.com --force-update
helm upgrade --install my-redpanda redpanda/redpanda \
  --namespace redpanda \
  --create-namespace \
  -f redpanda-values.yaml

echo "  Ждём pod..."
kubectl wait --for=condition=Ready pod -n redpanda -l app.kubernetes.io/name=redpanda --timeout=300s

CONSOLE_PORT=$(kubectl get svc my-redpanda-console -n redpanda \
  -o jsonpath='{.spec.ports[0].nodePort}')

echo "=== Мониторинг ==="
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  -f monitoring-values.yaml

kubectl wait --for=condition=Established crd/servicemonitors.monitoring.coreos.com --timeout=120s
kubectl apply -f redpanda-servicemonitor.yaml || true

GRAFANA_PORT=$(kubectl get svc monitoring-grafana -n monitoring \
  -o jsonpath='{.spec.ports[0].nodePort}')

echo "=== Postgres ==="
kubectl create namespace postgres --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f postgres.yaml
kubectl wait --for=condition=Available deployment/postgres -n postgres --timeout=120s

echo ""
echo "==============Всё готово!================"
echo "Kubernetes Dashboard: http://$MINIKUBE_IP:$DASHBOARD_PORT"
echo "Redpanda Console:     http://$MINIKUBE_IP:$CONSOLE_PORT"
echo "Grafana:              http://$MINIKUBE_IP:$GRAFANA_PORT"
echo "  Login:              admin / admin"
echo "PostgreSQL:           http://$MINIKUBE_IP:30432"
echo "  Внешний:            postgresql://postgres:postgres@$MINIKUBE_IP:30432/postgres"
echo "  Внутренний:         postgresql://postgres:postgres@postgres.postgres.svc.cluster.local:5432/postgres"
echo "========================================="