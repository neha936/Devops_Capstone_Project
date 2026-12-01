#!/usr/bin/env bash
# Usage: smoke-test.sh <base-url>   e.g. smoke-test.sh http://localhost:8080
set -euo pipefail
URL="${1:-http://localhost:8080}"

for path in /health /ready /api/tasks; do
  for attempt in 1 2 3 4 5; do
    if curl -fsS "$URL$path" > /dev/null; then
      echo "  OK   $path"
      continue 2
    fi
    sleep 2
  done
  echo "  FAIL $path"
  exit 1
done
echo "Smoke test passed for $URL"
