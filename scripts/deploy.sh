#!/usr/bin/env bash
# Blue-green deployment to Kubernetes.
# Usage: deploy.sh <image> [version]
#   1. Deploys the new version to the IDLE colour (blue or green)
#   2. Waits for it to be ready and smoke-tests it
#   3. Switches the Service to the new colour (zero downtime)
#   4. Smoke-tests the live Service; if it fails, switches traffic back (auto rollback)
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="${1:?usage: deploy.sh <image> [version]}"
VERSION="${2:-1.0.0}"
NS=capstone

echo "==> Base setup (namespace, monitoring)"
kubectl apply -f k8s/namespace.yaml
kubectl -n $NS create secret generic grafana-admin \
  --from-literal=password="${GRAFANA_PASSWORD:-admin}" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n $NS create configmap prometheus-config \
  --from-file=prometheus.yml=monitoring/prometheus-k8s.yml \
  --from-file=alert-rules.yml=monitoring/alert-rules.yml --dry-run=client -o yaml | kubectl apply -f -
kubectl -n $NS create configmap grafana-datasource \
  --from-file=monitoring/grafana/datasource.yml --dry-run=client -o yaml | kubectl apply -f -
kubectl -n $NS create configmap grafana-dashboard-provider \
  --from-file=monitoring/grafana/dashboard-provider.yml --dry-run=client -o yaml | kubectl apply -f -
kubectl -n $NS create configmap grafana-dashboards \
  --from-file=monitoring/grafana/app-dashboard.json --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f k8s/monitoring/

ACTIVE=$(kubectl -n $NS get svc task-api -o jsonpath='{.spec.selector.color}' 2>/dev/null || true)
if [ "$ACTIVE" = "blue" ]; then TARGET=green; else TARGET=blue; fi
echo "==> Live colour: ${ACTIVE:-none}  ->  deploying $IMAGE (v$VERSION) to: $TARGET"

sed -e "s|__COLOR__|$TARGET|g" -e "s|__IMAGE__|$IMAGE|g" -e "s|__VERSION__|$VERSION|g" \
  k8s/deployment.yaml | kubectl apply -f -
kubectl -n $NS rollout status deployment/task-api-$TARGET --timeout=180s

echo "==> Smoke test on the new ($TARGET) pods before switching traffic"
kubectl -n $NS port-forward deployment/task-api-$TARGET 18080:5000 > /dev/null 2>&1 &
PF=$!; sleep 3
if ! scripts/smoke-test.sh http://localhost:18080; then
  kill $PF; echo "New version failed. Traffic stays on ${ACTIVE:-none}."; exit 1
fi
kill $PF

echo "==> Switching live traffic to $TARGET"
sed "s|__COLOR__|$TARGET|g" k8s/service.yaml | kubectl apply -f -

echo "==> Smoke test on the live service"
kubectl -n $NS port-forward svc/task-api 18081:80 > /dev/null 2>&1 &
PF=$!; sleep 3
if ! scripts/smoke-test.sh http://localhost:18081; then
  kill $PF
  if [ -n "$ACTIVE" ]; then
    echo "Live check failed - rolling back to $ACTIVE"
    kubectl -n $NS patch svc task-api -p "{\"spec\":{\"selector\":{\"app\":\"task-api\",\"color\":\"$ACTIVE\"}}}"
  fi
  exit 1
fi
kill $PF

echo "==> Deployment complete. Live colour is now: $TARGET (previous colour is kept running for instant rollback)"
kubectl -n $NS get deployments,pods,svc
