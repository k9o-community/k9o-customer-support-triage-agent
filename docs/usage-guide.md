# Customer Support Triage Agent: usage guide

For integrators and operators. Each task starts from a project with the extension installed and ends in a result. Terms: a **proposal** is a triage result waiting in the project's Approvals queue; a **decision** is an approved record in the `ticket_triages` collection; a ticket's **events** are approved documents in the `ticket_lifecycle` collection. Reference for every field and error: [API reference](api-reference.md).

Placeholders in the snippets: `<gateway-url>` (your gateway, read from `K9O_GATEWAY_URL`), `<project-slug>` (the project, read from `K9O_PROJECT_SLUG`), and the `K9O_OPERATOR_TOKEN` environment variable (an operator token with the role each task names).

Operators reach this extension only through the extension forwarder, signed in with a Console or CLI session. A personal access token is refused.

## Create the collections

The agent uses two collections, `ticket_triages` and `ticket_lifecycle`. An operator creates both in the Console (Data > Collections) before the first ticket is sent; the extension does not create them. The agent proposes records into them, reads approved records from them and deletes a customer's records from them, and uses no other collection.

Priorities are `P1` (highest) to `P4`. Triage records written under the earlier `P0` to `P3` scale are not returned by any route, and nothing migrates or maps them: erase them per customer (task 5) or recreate `ticket_triages` before you rely on the list.

If the collection is missing, every route that reaches it answers 409 `COLLECTION_MISSING`, and `collection` in the body names it. Create the collection and call again.

## Tasks

1. [Send the first ticket and read the proposal](#1-send-the-first-ticket-and-read-the-proposal)
2. [Approve it and read the decision](#2-approve-it-and-read-the-decision)
3. [Read results back as a list](#3-read-results-back-as-a-list)
4. [Triage a ticket again](#4-triage-a-ticket-again)
5. [Erase a customer's records](#5-erase-a-customers-records)
6. [Change what the agent is told](#6-change-what-the-agent-is-told)
7. [Resolve or close a ticket](#7-resolve-or-close-a-ticket)
8. [Turn on the hourly resolution-target check](#8-turn-on-the-hourly-resolution-target-check)

## 1. Send the first ticket and read the proposal

**Goal.** Send one ticket and see the classification the agent proposes.

**Before you start.** The extension is installed. You hold an operator token with `PROJECT_EDITOR` or higher in `K9O_OPERATOR_TOKEN`. You know the ticket's id, the customer's id and email, the subject and the body.

**Steps.**

1. Call [`POST /tickets/submit`](api-reference.md#post-ticketssubmit) with the operator token in the `authorization: Bearer` header. Send `ticket_id`, `customer_id`, `customer_email`, `subject`, `body` and `source`.
2. Read the answer. It is HTTP 200 and carries `ticket_id`, `status`, `proposal_id`, `urgency`, `category`, `suggested_team`, `reasoning` and `lifecycle`; the fields are listed under the route's Output in the reference. `lifecycle` names the proposals for the ticket's `opened` and `triaged` events, the opened time used and where it came from (`created_at`, `clock`, or `existing` when the ticket already has an opened event); when your `created_at` was not used, `opened_at_note` says why.

**Check.** `status` is `queued` and `urgency`, `category` and `suggested_team` are values from the sets in the reference. The proposals (the triage and the events) are in the project's Approvals queue. No record exists yet.

**When it goes wrong.**

- 400 `K9O_VALIDATION_ERROR`: `error` names the field and its bounds. Fix the field and send again.
- 422 `CUSTOMER_SUPPORT_TRIAGE_AGENT_MODEL_OUTPUT_INVALID`: the model's answer did not pass validation. Send again; nothing was queued.
- 503 `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTINGS_UNAVAILABLE`: the install settings could not be read or one is not valid; nothing was sent to the model. Send again, or correct the setting.
- 409 `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTING_REFUSES_TRIAGE`: the default model is not in the allowed models, or no category is enabled; nothing was sent to the model. Correct the install settings.
- 409 `COLLECTION_MISSING`: `collection` in the body names the collection that has not been created (`ticket_lifecycle` is read first, before the model is called). An operator creates it, then send again.
- 502 `CUSTOMER_SUPPORT_TRIAGE_AGENT_LIFECYCLE_FAILED`: the triage proposal was made but an event proposal failed; the message says how many were made. Send again.
- 502 `CUSTOMER_SUPPORT_TRIAGE_AGENT_INFERENCE_FAILED`, `..._HISTORY_FAILED` or `..._WRITE_FAILED`: a step failed before the proposal was queued. Send again.

**Next.** Approve the proposal.

## 2. Approve it and read the decision

**Goal.** Turn the proposal into a stored decision and read it.

**Before you start.** Task 1 is done. A second project admin (not the one who sent the ticket) can open Approvals.

**Steps.**

1. Before approval, call [`GET /tickets/:ticket_id/decision`](api-reference.md#get-ticketsticket_iddecision) for the ticket. It answers 404 `CUSTOMER_SUPPORT_TRIAGE_AGENT_DECISION_NOT_FOUND`, because nothing is stored yet.
2. An admin opens the platform approval queue, finds the proposal for collection `ticket_triages`, reads the rationale (it repeats the classification and the reasoning) and approves it.
3. Read the decision again with `snippets/illustrative/read-a-decision.sh`:

Illustrative: shows the shape of the call. Replace the placeholders for your project.
```sh
#!/bin/sh
# Read the approved triage decision of one ticket. Needs PROJECT_VIEWER or higher.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/customer-support-triage-agent/api"

curl -sS "$BASE/tickets/T-1001/decision" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
```

The answer is HTTP 200 with the stored record; its fields are listed under the route's Output in the reference.

**Check.** The 200 response carries `model` and a `triaged_at` timestamp.

**When it goes wrong.**

- Still 404 after approval: the id differs from the one sent in task 1, or the proposal was rejected. Check the Approvals queue.
- 502 `CUSTOMER_SUPPORT_TRIAGE_AGENT_READ_FAILED`: the collection could not be read. Read again.

**Next.** Read results as a list.

## 3. Read results back as a list

**Goal.** Page through approved decisions, filtered by urgency, category or team.

**Before you start.** At least one decision is approved. Role `PROJECT_VIEWER` or higher.

**Steps.**

1. Run `snippets/illustrative/list-decisions.sh` (curl: `snippets/illustrative/list-decisions.sh`). It asks for urgency `P1`, 100 records a page and follows `next_cursor` until it is absent.

Illustrative: shows the shape of the call. Replace the placeholders for your project.
```sh
#!/bin/sh
# List approved decisions. Needs PROJECT_VIEWER or higher. Add &cursor=<next_cursor> for the next page.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/customer-support-triage-agent/api"

curl -sS "$BASE/tickets?urgency=P1&limit=100" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
```

2. Each page is HTTP 200 with `items` and, when more follow, `next_cursor`; the item fields are those of the decision in the reference.

**Check.** Each ticket appears once, as its latest approved decision.

**When it goes wrong.**

- 400 `K9O_VALIDATION_ERROR` with `urgency must be one of P1, P2, P3, P4` (or the matching text for `category`, `suggested_team`, `limit` or `cursor`): use a value from the sets. Values are case-sensitive.
- A page holds fewer records than `limit`: keep following `next_cursor`.

**Next.** Triage a ticket again.

## 4. Triage a ticket again

**Goal.** Get a new classification for a ticket that already has an approved opened event, because its content changed.

**Before you start.** The ticket's `opened` event from task 1 is approved (task 2). Role `PROJECT_EDITOR` or higher. You have the ticket's current subject and body: the stored decision holds no ticket text, so you send it again.

**Steps.**

1. Run `snippets/illustrative/retriage-a-ticket.sh` (curl: `snippets/illustrative/retriage-a-ticket.sh`). The ticket id is in the path and the customer id is the one on the opened event; send neither in the body.

Illustrative: shows the shape of the call. Replace the placeholders for your project.
```sh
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
```

2. The answer is HTTP 200, with the same fields as in task 1 and a new `proposal_id`; `lifecycle` carries the proposal of the new `triaged` event.
3. An admin approves the new proposals in the platform approval queue. A `triaged` event changes a ticket's priority; it can never change when the ticket ended.

**Check.** Until it is approved, `decision` still returns the earlier record. After approval it returns the new one.

**When it goes wrong.**

- 404 `CUSTOMER_SUPPORT_TRIAGE_AGENT_TICKET_NOT_FOUND`: the ticket has no approved opened event, including a first submit still waiting for approval. Approve it first.
- 400 `K9O_VALIDATION_ERROR`: a body field is missing or out of bounds. A bad body is a 400 even for a ticket that does not exist.

**Next.** Erase a customer's records when asked.

## 5. Erase a customer's records

**Goal.** Delete every triage record and ticket event the agent holds for one customer.

**Before you start.** Role `PROJECT_ADMIN`. You have the customer's id as sent in task 1.

**Steps.**

1. Run `snippets/illustrative/erase-a-customer.sh` (curl: `snippets/illustrative/erase-a-customer.sh`).

Illustrative: shows the shape of the call. Replace the placeholders for your project.
```sh
#!/bin/sh
# Delete every approved triage record and ticket event of one customer. Needs PROJECT_ADMIN.
GATEWAY_URL="<gateway-url>"
PROJECT_SLUG="<project-slug>"
: "${OPERATOR_TOKEN:?set OPERATOR_TOKEN to an operator token}"
BASE="$GATEWAY_URL/@$PROJECT_SLUG/extensions/customer-support-triage-agent/api"

curl -sS -X DELETE "$BASE/customers/cust-42/tickets" \
  -H "authorization: Bearer $OPERATOR_TOKEN"
```

2. The answer is HTTP 200 with `customer_id`, `deleted` (the number of records and events deleted) and `stores` (the count for each collection).
3. Call again. The second answer is `"deleted": 0`.
4. When the platform erases a subject, it calls the agent's erasure route (`POST /erasure`). The agent holds `customer_id`, the id your support system gives a customer, in both collections. The agent stores no email address (the customer email goes to the model in the prompt and is never written) and no platform user id, so it can match nothing to the subject and answers `deleted: 0`, `not_found: 2`; the receipt shows that answer. Run the call above for the records themselves.

**Check.** A second call returns `deleted` 0, and `GET /tickets` no longer lists the customer's tickets.

**When it goes wrong.**

- 409 `CUSTOMER_SUPPORT_TRIAGE_AGENT_ERASE_QUEUED`: a project approval policy on the collection queued the delete. Nothing changed for that record and the erasure is not complete. Approve the queued deletion or lift the policy, then call again. Records deleted before the queued one stay deleted.
- 502 `CUSTOMER_SUPPORT_TRIAGE_AGENT_ERASE_FAILED`: the delete stopped part-way. Call again to continue. A call deletes up to 5,000 records from each collection; a customer with more needs a second call.
- Proposals still in Approvals are not reachable by this route. A checker rejects them there.

**Next.** None. The route deletes only this agent's own records and never touches the tickets in another system.

## 7. Resolve or close a ticket

**Goal.** Record that a ticket is resolved or closed, so the hourly check stops watching it.

**Before you start.** The ticket's `opened` event is approved. Role `PROJECT_EDITOR` or higher.

**Steps.**

1. Call [`POST /tickets/:ticket_id/resolve`](api-reference.md#post-ticketsticket_idresolve) with `{ "status": "resolved" }` or `{ "status": "closed" }`. The end time is the clock's; you cannot send one.
2. The answer is HTTP 200 with `status` `queued`, `requested` and a `proposal_id`. An admin approves it.

**Check.** After approval the ticket reads as ended. Allowed: open to resolved, open to closed, resolved to closed. There is no reopen.

**When it goes wrong.**

- 404 `CUSTOMER_SUPPORT_TRIAGE_AGENT_TICKET_NOT_FOUND`: the ticket has no approved opened event.
- 409 `CUSTOMER_SUPPORT_TRIAGE_AGENT_TICKET_ENDED`: the ticket is already closed, or is resolved and you asked for resolved again. A proposal still waiting for its checker is not visible, so a second request before approval is accepted; an event that arrives late can never undo an end.

**Next.** Turn on the hourly check.

## 8. Turn on the hourly resolution-target check

**Goal.** Get a flag, for an admin to approve, on each open ticket that is past the resolution target of its priority.

**Before you start.** Role to change protected install settings, and a fresh step-up. Tickets are submitted through the agent so they have `opened` events.

**Steps.**

1. Set `sla_thresholds_by_priority` to the hours you want for `p1` to `p4` (each a whole number from 1 to 720; 1, 4, 24 and 72 when it is not set).
2. Turn on `sla_check_enabled`, the switch for the check. It is off until you do.
3. Each hour the platform's scheduler runs the check. It proposes one `sla_flagged` event for each open ticket that was opened in the last 45 days and is older than its priority's target, after reading the ticket's events again. An admin approves each flag.

**Check.** In Approvals, a proposal on `ticket_lifecycle` with an `event_kind` of `sla_flagged`, `flag_priority` and `flag_hours`. Its rationale names the ticket id and the priority, not the customer. The check's run summary (read, breached, proposed, skipped, failed, over cap, older open) is the response of the scheduled call.

**When it goes wrong.**

- Nothing is proposed: `skipped: disabled` (the switch is off) or `skipped: settings_unavailable` (the settings could not be read, or a target is missing, not a whole number or outside 1 to 720). The check never falls back to a guess for a bad value.
- `stopped` names the bound that ended a run early: `page_cap`, `time_budget`, `proposal_cap`, `reread_cap` or `reread_failed`. The next hourly run continues.
- A ticket is not flagged: it is resolved or closed, already flagged, opened more than 45 days ago (counted in `older_open` only, among the tickets the check read) or not yet past its target. The check flags a breach only: it reassigns, escalates, replies to and contacts no one, and calls no model.

**Next.** Back to [task 1](#1-send-the-first-ticket-and-read-the-proposal).

## 6. Change what the agent is told

**Goal.** Control what the model reads for a ticket.

**Before you start.** Tasks 1 and 4 are done. No route or request field changes the system prompt, the model or the temperature: the prompt is fixed apart from the list of categories (install setting `enabled_intent_labels`), the model is the one the `default_inference_model` install setting names (`phi-3-mini` unless changed), and a `model` field in a body is ignored.

**Steps.**

1. Choose the content you send. The model reads the subject, the first 2,000 characters of the body, the source and the customer email. Put the part that decides urgency in the first 2,000 characters.
2. Send the customer's tickets through the agent and approve them. The model also reads up to 5 of that customer's earlier approved decisions (date, urgency, category), most recent first, so approved history moves later results toward the same classification.
3. Delete a customer's records (task 5) to remove that history.

**Check.** Send a ticket for the customer and read `reasoning` in the answer; it is written by the model from what it was given.

**When it goes wrong.**

- Results ignore a long body: only its first 2,000 characters are read. Shorten the body or move the key text up.
- Earlier approvals pull a new ticket toward their classification: reject a wrong proposal in Approvals so it is never stored.

**Next.** Back to [task 1](#1-send-the-first-ticket-and-read-the-proposal).
