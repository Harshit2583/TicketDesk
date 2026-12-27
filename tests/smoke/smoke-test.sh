#!/usr/bin/env bash
# =============================================================================
# Post-Deployment Smoke Test Suite for Project TicketDesk
# =============================================================================
# Verifies live CloudFront/ALB routing, database connectivity, and all core
# REST endpoints end-to-end after deployment.
#
# Usage:
#   ./tests/smoke/smoke-test.sh https://<cloudfront-domain>
# =============================================================================
set -euo pipefail

BASE_URL="${1:-${TARGET_URL:-}}"
if [[ -z "${BASE_URL}" ]]; then
  echo "Usage: $0 <base-url>  (e.g. https://d1234567890.cloudfront.net)"
  exit 1
fi
BASE_URL="${BASE_URL%/}"

PASS_COUNT=0
FAIL_COUNT=0

check() {
  local name="$1"
  shift
  if "$@"; then
    echo "  [PASS] ${name}"
    PASS_COUNT=$((PASS_COUNT + 1))
  else
    echo "  [FAIL] ${name}"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

json_get() {
  python3 -c "import json,sys; d=json.load(sys.stdin); print(eval(sys.argv[1], {'d': d}))" "$1"
}

echo "============================================================"
echo "Running TicketDesk smoke tests against: ${BASE_URL}"
echo "============================================================"

# 1. Frontend SPA root returns HTTP 200 and contains React mount node
FRONTEND_HTML="$(curl -fsS -m 15 "${BASE_URL}/")"
check "Frontend / serves React SPA HTML" grep -q '<div id="root"></div>' <<< "${FRONTEND_HTML}"

# 2. Health check verifies live PostgreSQL connectivity
HEALTH_RESP="$(curl -fsS -m 15 "${BASE_URL}/api/health")"
HEALTH_STATUS="$(echo "${HEALTH_RESP}" | json_get "d.get('status')")"
DB_STATUS="$(echo "${HEALTH_RESP}" | json_get "d.get('database')")"
check "GET /api/health returns status=UP" test "${HEALTH_STATUS}" = "UP"
check "GET /api/health returns database=UP" test "${DB_STATUS}" = "UP"

# 3. Dashboard endpoint returns grouped counts
DASH_RESP="$(curl -fsS -m 15 "${BASE_URL}/api/dashboard")"
HAS_OPEN="$(echo "${DASH_RESP}" | json_get "'OPEN' in d.get('byStatus', {})")"
HAS_HIGH="$(echo "${DASH_RESP}" | json_get "'HIGH' in d.get('byPriority', {})")"
check "GET /api/dashboard contains status & priority groups" test "${HAS_OPEN}" = "True" -a "${HAS_HIGH}" = "True"

# 4. Create ticket (POST /api/tickets)
CREATE_PAYLOAD='{"title":"Smoke test ticket","description":"Automated post-deploy verification","category":"Cloud / AWS","priority":"LOW"}'
CREATE_RESP="$(curl -fsS -m 15 -X POST -H "Content-Type: application/json" -d "${CREATE_PAYLOAD}" "${BASE_URL}/api/tickets")"
TICKET_ID="$(echo "${CREATE_RESP}" | json_get "d.get('id', '')")"
check "POST /api/tickets creates ticket" test -n "${TICKET_ID}"

# 5. List & filter tickets (GET /api/tickets?status=OPEN)
LIST_RESP="$(curl -fsS -m 15 "${BASE_URL}/api/tickets?status=OPEN&priority=LOW")"
FOUND_TICKET="$(echo "${LIST_RESP}" | json_get "any(str(t.get('id'))=='${TICKET_ID}' for t in d)")"
check "GET /api/tickets?status=OPEN&priority=LOW finds created ticket" test "${FOUND_TICKET}" = "True"

# 6. Get ticket detail (GET /api/tickets/{id})
DETAIL_RESP="$(curl -fsS -m 15 "${BASE_URL}/api/tickets/${TICKET_ID}")"
DETAIL_ID="$(echo "${DETAIL_RESP}" | json_get "str(d.get('id', ''))")"
check "GET /api/tickets/${TICKET_ID} returns detail" test "${DETAIL_ID}" = "${TICKET_ID}"

# 7. Update status (PATCH /api/tickets/{id}/status)
PATCH_RESP="$(curl -fsS -m 15 -X PATCH -H "Content-Type: application/json" -d '{"status":"RESOLVED"}' "${BASE_URL}/api/tickets/${TICKET_ID}/status")"
PATCHED_STATUS="$(echo "${PATCH_RESP}" | json_get "d.get('status')")"
check "PATCH /api/tickets/${TICKET_ID}/status sets RESOLVED" test "${PATCHED_STATUS}" = "RESOLVED"

# 8. Add comment (POST /api/tickets/{id}/comments)
COMMENT_PAYLOAD='{"authorName":"SmokeBot","body":"Smoke test note verified"}'
COMMENT_RESP="$(curl -fsS -m 15 -X POST -H "Content-Type: application/json" -d "${COMMENT_PAYLOAD}" "${BASE_URL}/api/tickets/${TICKET_ID}/comments")"
COMMENT_ID="$(echo "${COMMENT_RESP}" | json_get "d.get('id', '')")"
check "POST /api/tickets/${TICKET_ID}/comments creates note" test -n "${COMMENT_ID}"

# 9. Request S3 presigned upload URL (POST /api/tickets/{id}/attachments/presign)
PRESIGN_PAYLOAD='{"filename":"smoke.png","contentType":"image/png","fileSize":1024}'
PRESIGN_RESP="$(curl -fsS -m 15 -X POST -H "Content-Type: application/json" -d "${PRESIGN_PAYLOAD}" "${BASE_URL}/api/tickets/${TICKET_ID}/attachments/presign")"
UPLOAD_URL="$(echo "${PRESIGN_RESP}" | json_get "d.get('uploadUrl', '')")"
check "POST /api/tickets/${TICKET_ID}/attachments/presign returns HTTPS S3 URL" grep -qE '^https://.*\.amazonaws\.com/' <<< "${UPLOAD_URL}"

# Close out the smoke test ticket so dashboard reflects clean state
curl -fsS -m 15 -X PATCH -H "Content-Type: application/json" -d '{"status":"CLOSED"}' "${BASE_URL}/api/tickets/${TICKET_ID}/status" > /dev/null

echo "============================================================"
echo "Smoke Test Summary: ${PASS_COUNT} passed, ${FAIL_COUNT} failed"
echo "============================================================"

if [[ "${FAIL_COUNT}" -gt 0 ]]; then
  exit 1
fi
