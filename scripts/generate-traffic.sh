#!/usr/bin/env bash
# Sends a mix of requests so the metrics, logs and traces have something to show.
# Usage: ./scripts/generate-traffic.sh [base_url] [rounds]
BASE=${1:-http://localhost:8000}
ROUNDS=${2:-30}
for i in $(seq 1 "$ROUNDS"); do
  curl -s -o /dev/null -X POST "$BASE/tasks" -H "Content-Type: application/json" -d "{\"title\":\"task $i\"}"
  curl -s -o /dev/null "$BASE/tasks"
  curl -s -o /dev/null "$BASE/tasks/$i"
  curl -s -o /dev/null -X PUT "$BASE/tasks/$i" -H "Content-Type: application/json" -d "{\"title\":\"task $i\",\"done\":true}"
  curl -s -o /dev/null "$BASE/tasks/9999"          # 404 on purpose (error metrics + warning logs)
  [ $((i % 3)) -eq 0 ] && curl -s -o /dev/null -X DELETE "$BASE/tasks/$i"
  sleep 0.2
done
echo "Done: $ROUNDS rounds sent to $BASE"
