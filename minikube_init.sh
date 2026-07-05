#!/bin/bash
set -e

MINIKUBE_IP=192.168.200.200

echo "=== Запуск minikube ==="
minikube start --static-ip=$MINIKUBE_IP --cpus=6 --memory=6g

echo "=== Включение dashboard addon ==="
minikube addons enable dashboard

echo "=== Ожидание появления сервиса dashboard ==="
until kubectl get svc kubernetes-dashboard -n kubernetes-dashboard &>/dev/null; do
  echo "  Ждём..."
  sleep 2
done

echo "=== Настройка NodePort для Dashboard ==="
kubectl patch svc kubernetes-dashboard -n kubernetes-dashboard \
  -p '{"spec": {"type": "NodePort"}}'

DASHBOARD_PORT=$(kubectl get svc kubernetes-dashboard -n kubernetes-dashboard \
  -o jsonpath='{.spec.ports[0].nodePort}')

echo "=== Установка Redpanda ==="
helm repo add redpanda https://charts.redpanda.com --force-update
helm repo update

helm upgrade --install my-redpanda redpanda/redpanda \
  --namespace redpanda \
  --create-namespace \
  -f redpanda-values.yaml

echo "=== Ожидание появления сервисов Redpanda ==="
until kubectl get svc my-redpanda-console -n redpanda &>/dev/null; do
  echo "  Ждём..."
  sleep 2
done

CONSOLE_PORT=$(kubectl get svc my-redpanda-console -n redpanda \
  -o jsonpath='{.spec.ports[0].nodePort}')

echo "=== Установка мониторинга ==="
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

helm upgrade --install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring \
  --create-namespace \
  -f monitoring-values.yaml

echo "=== Ожидание появления Grafana ==="
until kubectl get svc monitoring-grafana -n monitoring &>/dev/null; do
  echo "  Ждём..."
  sleep 2
done

echo "=== Настройка ServiceMonitor для Redpanda ==="
kubectl apply -f redpanda-servicemonitor.yaml

GRAFANA_PORT=$(kubectl get svc monitoring-grafana -n monitoring \
  -o jsonpath='{.spec.ports[0].nodePort}')

echo ""
echo "==============Всё готово!================"
echo "Kubernetes Dashboard: http://$MINIKUBE_IP:$DASHBOARD_PORT"
echo "Redpanda Console:     http://$MINIKUBE_IP:$CONSOLE_PORT"
echo "Grafana:              http://$MINIKUBE_IP:$GRAFANA_PORT"
echo "========================================="