#!/bin/sh
# List approved decisions. Needs PROJECT_VIEWER or higher. Add &cursor=<next_cursor> for the next page.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/customer-support-triage-agent/api"

curl -sS "$BASE/tickets?urgency=P1&limit=100" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
