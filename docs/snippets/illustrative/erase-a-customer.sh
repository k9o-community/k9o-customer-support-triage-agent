#!/bin/sh
# Delete every approved triage record and ticket event of one customer. Needs PROJECT_ADMIN.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/customer-support-triage-agent/api"

curl -sS -X DELETE "$BASE/customers/cust-42/tickets" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
