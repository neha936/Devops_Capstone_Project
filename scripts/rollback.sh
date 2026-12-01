#!/usr/bin/env bash
# Instant rollback: point the Service back to the other (previous) colour.
set -euo pipefail
NS=capstone

ACTIVE=$(kubectl -n $NS get svc task-api -o jsonpath='{.spec.selector.color}')
if [ "$ACTIVE" = "blue" ]; then PREVIOUS=green; else PREVIOUS=blue; fi

if ! kubectl -n $NS get deployment task-api-$PREVIOUS > /dev/null 2>&1; then
  echo "No $PREVIOUS deployment exists - nothing to roll back to."; exit 1
fi

kubectl -n $NS patch svc task-api -p "{\"spec\":{\"selector\":{\"app\":\"task-api\",\"color\":\"$PREVIOUS\"}}}"
echo "Rolled back: live traffic moved from $ACTIVE to $PREVIOUS"
