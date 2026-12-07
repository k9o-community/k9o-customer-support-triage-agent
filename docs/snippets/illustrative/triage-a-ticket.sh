#!/bin/sh
# Triage one ticket. Needs an operator token with role PROJECT_EDITOR or higher.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/customer-support-triage-agent/api"

curl -sS -X POST "$BASE/tickets/submit" \
  -H "authorization: Bearer $OPERATOR_TOKEN" \
  -H "content-type: application/json" \
  -d '{
    "ticket_id": "T-1001",
    "customer_id": "cust-42",
    "customer_email": "ana@example.com",
    "subject": "Charged twice this month",
    "body": "My card was charged twice for the March invoice. Please refund one charge.",
    "source": "intercom"
  }'
