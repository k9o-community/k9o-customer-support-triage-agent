#!/bin/sh
# Triage an existing ticket again. Needs PROJECT_EDITOR or higher.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/customer-support-triage-agent/api"

curl -sS -X POST "$BASE/tickets/T-1001/retriage" \
  -H "authorization: Bearer $OPERATOR_TOKEN" \
  -H "content-type: application/json" \
  -d '{
    "customer_email": "ana@example.com",
    "subject": "Charged twice again",
    "body": "Charged twice again and I will dispute with my bank.",
    "source": "intercom"
  }'
