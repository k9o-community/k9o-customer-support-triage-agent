#!/bin/sh
# Read the approved triage decision of one ticket. Needs PROJECT_VIEWER or higher.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/customer-support-triage-agent/api"

curl -sS "$BASE/tickets/T-1001/decision" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
