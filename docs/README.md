# Customer Support Triage Agent

Customer Support Triage Agent reads one support ticket that you send it, asks a language model for a priority (P1 to P4, P1 highest), a category and a suggested team, and queues that result as a proposal that an admin approves in the platform approval queue before it is stored. It also keeps a small ticket store of its own (when a ticket was opened, triaged, resolved or closed) and, when you turn it on, checks every hour for open tickets that are past the resolution target of their priority. It connects to no ticketing system: you send the ticket in the request body.

For evaluators and integrators. Operators also need the [API reference](api-reference.md).

## Contents

1. [Quick start](#1-quick-start)
2. [What it does and does not do](#2-what-it-does-and-does-not-do)
3. [Requirements](#3-requirements)
4. [Install and configure](#4-install-and-configure)
5. [Troubleshooting](#5-troubleshooting)
6. [What it stores and where it sends data](#6-what-it-stores-and-where-it-sends-data)
7. [Limits](#7-limits)
8. [Placeholders](#8-placeholders)
9. [Where to go next](#9-where-to-go-next)

## 1. Quick start

You need these in place before the first request:

- The extension is installed and enabled in the project.
- An operator token with `PROJECT_EDITOR` to send a ticket, kept in the `K9O_OPERATOR_TOKEN` environment variable.
- A second project admin who can open the project's Approvals queue. Nothing is stored until that admin approves the proposal, so the first result you can read back is the one after approval.
- The `ticket_triages` and `ticket_lifecycle` collections in the project, which the agent proposes into.
- The environment variables `K9O_GATEWAY_URL`, `K9O_PROJECT_SLUG` and `K9O_OPERATOR_TOKEN` ([section 8](#8-placeholders)) set.

The first route you call is `POST /tickets/submit`. It requires `ticket_id`, `customer_id`, `customer_email`, `subject`, `body` and `source`; see [`POST /tickets/submit`](api-reference.md#post-ticketssubmit) in the API reference for their bounds. The answer is `queued` with a `proposal_id`. After approval, read the stored record with [`GET /tickets/:ticket_id/decision`](api-reference.md#get-ticketsticket_iddecision). The [usage guide](usage-guide.md#1-send-the-first-ticket-and-read-the-proposal) walks through both calls.

Make the first call:

Illustrative: shows the shape of the call. Replace the placeholders for your project.

```sh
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
```

The [usage guide](usage-guide.md) walks through each task, and [snippets/illustrative/triage-a-ticket.sh](snippets/illustrative/triage-a-ticket.sh) is the complete script for this call.

## 2. What it does and does not do

**It does**

- Classifies one ticket per call into priority (`urgency` in the API) `P1`, `P2`, `P3` or `P4`, where `P1` is the highest, category `bug`, `billing`, `feature_request`, `onboarding`, `account` or `other`, and suggested team `engineering`, `success`, `sales`, `finance` or `general`, with a reasoning of up to 280 characters.
- Reads the customer's earlier approved triage decisions (up to the 5 most recent) and gives them to the model as context.
- Queues every result as a proposal. The answer to a triage call is always `queued`. An admin approves the proposal in the platform approval queue, and only then is the record stored.
- Reads approved decisions back by ticket, or as a filtered list by urgency, category and team. A ticket triaged more than once reads as its latest approved record.
- Triages a ticket again (`retriage`) from content you send again, and queues the new result as another proposal.
- Keeps an append-only ticket store in its own collection `ticket_lifecycle`. Each of `opened`, `triaged`, `resolved`, `closed` and `sla_flagged` is a new event document proposed through the approval queue; nothing is updated in place, and a ticket's state (opened time, current priority, open, resolved or closed, flagged) is worked out from its events when it is read. `submit` proposes the `opened` and `triaged` events, `retriage` a `triaged` event, and `POST /tickets/:ticket_id/resolve` a `resolved` or `closed` event. There is no reopen.
- Runs an optional hourly check for resolution targets (section 4). The switch for it is the install setting `sla_check_enabled`, off until you turn it on. The clock is resolution time: the hours from when a ticket was opened to when it is resolved or closed. The check flags a ticket by proposing an `sla_flagged` event, once per ticket, and does nothing else.
- Deletes every record and event it holds for one customer from both collections (`erase`), directly, with role `PROJECT_ADMIN`.
- Answers the platform when a subject is erased (`POST /erasure`, called by the platform, no operator role). `ticket_triages` and `ticket_lifecycle` are keyed by `customer_id`, the id your support system gives a customer. The agent stores no email address (the customer email goes to the model in the prompt and is never written) and no platform user id, so the agent matches nothing to the subject, deletes nothing, and reports that it could not match either collection. A customer's records are erased with `DELETE /customers/:customer_id/tickets`.

**It does not**

- Receive tickets or webhooks. It takes the ticket in the request body of `POST /tickets/submit`; it does not pull tickets from Intercom, Zendesk, Linear, Slack or email.
- Change, assign, reply to or close a ticket in your support system. It never reads or writes another extension's data. `resolve` records a resolved or closed event in the agent's own store only.
- Route to queues, apply routing rules, merge duplicates, draft a reply or send an alert. The hourly check does not reassign, escalate, reply, send or call a model; it proposes a flag.
- Measure the time to a first response. The targets are resolution targets.
- Raise an event.
- Approve its own proposals. No triage is stored without an admin's approval.
- Take the model from the request. It uses the model the `default_inference_model` install setting names (`phi-3-mini` unless you change it); a `model` field in a body is ignored.
- Provide a Console page. Its only surfaces are the routes in the [API reference](api-reference.md) and the hourly check, which only the platform's scheduler calls.
- Read triage records written under the earlier `P0` to `P3` scale. Those records are not returned: no data is migrated or mapped. Erase them with the erase route, or recreate the collection, before relying on the list.

## 3. Requirements

| Need | Detail |
|---|---|
| Project | A project with the extension installed. |
| Roles | An operator token with `PROJECT_EDITOR` to triage, `PROJECT_VIEWER` to read, `PROJECT_ADMIN` to erase. |
| Approver | A second project admin to approve each proposal in Approvals. |
| Model | `phi-3-mini` from the curated model library by default. The extension declares `mistral-7b` as compatible; you select it with the `inference_models_allowlist` and `default_inference_model` install settings. |
| Credentials | None in the Vault. The extension calls no external service. |
| To run the snippets | `curl`. |

## 4. Install and configure

Install the extension from the catalogue into the project. It has six install settings, all protected (a change needs a fresh step-up). Two are for the hourly check and four govern triage; every triage reads them again on the request, and none is ever taken from a request body:

| Setting | Type | Default | Meaning |
|---|---|---|---|
| `sla_check_enabled` | boolean | off | The switch for the hourly resolution-target check. While it is off, or while the settings cannot be read, the check does nothing. |
| `sla_thresholds_by_priority` | object `{ p1, p2, p3, p4 }` | `p1` 1, `p2` 4, `p3` 24, `p4` 72 | The resolution target in hours for each priority, a whole number from 1 to 720 each. When the whole setting is not set the defaults apply. A field that is missing, not a whole number or outside 1 to 720 stops the check until it is corrected; the agent never replaces it with a guess. |
| `enabled_intent_labels` | list of categories | all six | The categories the model may choose from: `bug`, `billing`, `feature_request`, `onboarding`, `account`, `other`. The prompt and the answer check use this list; an answer outside it is refused (422) and nothing is proposed. |
| `inference_models_allowlist` | list of models | `phi-3-mini` | The models triage may call: `phi-3-mini` and `mistral-7b`. |
| `default_inference_model` | one of `phi-3-mini`, `mistral-7b` | `phi-3-mini` | The one model every triage uses. It must be in the allowed models. |
| `audit_inference_execution_enabled` | boolean | off | The switch for the audit of model calls. When on, each model call tries to emit one audit event with the model, the outcome and the tokens used, and no ticket content. |

Triage is refused, and nothing is sent to the model, when a setting cannot be read or is not valid (503 `..._SETTINGS_UNAVAILABLE`), when the default model is not in the allowed models, or when no category is enabled (409 `..._SETTING_REFUSES_TRIAGE`). The agent never falls back to a different model or to all categories. The audit is best effort: no event is written until the platform accepts extension audit events, a refused emit never changes the triage, and the answer then carries `audit: failed`.

The check runs every hour (the schedule `sla-breach-check`, called by the platform's scheduler only). When on, it reads up to 500 ticket-opened events (the `opened` event of each ticket: 5 pages of 100, within 20 seconds), so it checks up to 500 tickets a run. The read has no ordering control, so these are the first 500 in the store's order. A ticket is flagged when it is not resolved or closed, was opened in the last 45 days, and is older than the resolution target of its priority. For each ticket in that read opened in the last 45 days and past the target of the priority it was opened with it reads the ticket's events again, and if the ticket is still open, not yet flagged and still past its target it proposes one `sla_flagged` event. It proposes at most 50 flags and makes at most 100 re-reads a run; the oldest tickets come first. A ticket is flagged once: after an approved flag it is left alone. A ticket opened more than 45 days ago is only counted in the run's summary (`older_open`); the count covers only the tickets in that read. A flag still waiting for its checker cannot be seen, so a later hourly run can propose the same flag again until it is approved; the cap bounds that.

The check tries to emit one audit event per run with counts only (read, breached, proposed, skipped, failed, over cap); no ticket id, priority, hours or customer is in it. No event is written until the platform accepts extension audit events; a refused emit never changes the run.

What the agent is told is fixed in the code: the system prompt names the three closed sets, the model answers in a JSON object, the temperature is 0.2 and the answer is capped at 256 tokens.

## 5. Troubleshooting

| You see | Cause | Fix |
|---|---|---|
| 400 `K9O_VALIDATION_ERROR` | A field is missing or outside its bounds. `error` names the field. | Correct the field named; see section 7. |
| `decision` answers 404 right after a triage | The proposal is not approved yet. | An admin approves it in the platform approval queue. |
| `retriage` or `resolve` answers 404 | The ticket has no approved `opened` event. | Approve the proposals from the first `submit`, then call again. |
| `resolve` answers 409 `..._TICKET_ENDED` | The ticket is already closed, or resolved and asked to be resolved again. | Nothing to do; there is no reopen. |
| The check does nothing (`skipped`) | `skipped: disabled` means `sla_check_enabled` is off; `skipped: settings_unavailable` means the settings could not be read or a target is missing, not a whole number or outside 1 to 720. | Turn the switch on, or correct the setting. |
| Old triage records are not listed | They were written under the `P0` to `P3` scale. | Erase them and triage again. |
| 422 `CUSTOMER_SUPPORT_TRIAGE_AGENT_MODEL_OUTPUT_INVALID` | The model's answer was not JSON or held a value outside the sets. | Call again; the call is not stored. |
| 503 `..._SETTINGS_UNAVAILABLE` | The install settings could not be read, or one is not valid. Nothing was sent to the model. | Call again; if it stays, correct the setting in the Console. |
| 409 `..._SETTING_REFUSES_TRIAGE` | The default model is not in the allowed models, or no category is enabled. Nothing was sent to the model. | Correct the install settings. |
| 502 `..._INFERENCE_FAILED` | The model call failed. | Call again. |
| 502 `..._WRITE_FAILED` | The proposal was not queued. | Call again. |
| 502 `..._HISTORY_FAILED` or `..._READ_FAILED` | The collection could not be read. | Call again. |
| 409 `..._ERASE_QUEUED` | A project approval policy queued the delete. Nothing was deleted by that call. | Approve the queued deletion or lift the policy, then call again. |
| A list page has fewer records than `limit` | Records that are not the latest of their ticket are skipped. | Follow `next_cursor` until it is absent. |

## 6. What it stores and where it sends data

**Stored.** Two collections in the project's documents. `ticket_triages` holds one record per approved triage:

| Field | Holds |
|---|---|
| `ticket_id`, `customer_id` | The ids you sent. |
| `triage_urgency`, `triage_category`, `triage_suggested_team` | The classification. |
| `triage_reasoning` | The model's reasoning, up to 280 characters. |
| `triage_model` | The model asked for: `phi-3-mini` or `mistral-7b`, as the install setting names it. |
| `triage_at` | The time the proposal was made, ISO 8601. |

The ticket's subject, body and customer email are not stored. They are used for the one model call. A pending proposal carries the same fields and a rationale string that repeats the classification and the reasoning. `ticket_lifecycle` holds one document per approved event:

| Field | Holds |
|---|---|
| `ticket_id`, `customer_id` | The ids you sent (identifiers). |
| `event_kind` | `opened`, `triaged`, `resolved`, `closed` or `sla_flagged`. |
| `event_at` | When the event happened, ISO 8601. For `opened` it is the ticket's opened time: your `created_at` when it is a valid ISO 8601 date-time with an offset, not more than 5 minutes ahead of the clock and not older than 90 days; otherwise the clock, and the `submit` answer says so. |
| `priority` | `opened` and `triaged` events: `P1` to `P4`. |
| `flag_priority`, `flag_hours` | `sla_flagged` events: the priority and the resolution target in hours the breach was judged at. |

A ticket's state is derived from its events: the earliest `opened` event gives the opened time (a duplicate is ignored), the latest `triaged` event gives the priority, any `resolved` or `closed` event ends the ticket (`closed` wins over `resolved`), and any approved `sla_flagged` event marks it flagged. A late, repeated or out-of-order event cannot undo an end.

The agent sets no retention period and deletes nothing by itself: a record or event stays until `erase` or a project admin deletes it. **Subject erasure.** The platform's erasure of a subject does not reach either collection: the agent answers its erasure call with `deleted: 0` and `not_found: 2`, and the receipt shows it. Erase a customer's records and events with `DELETE /customers/:customer_id/tickets`.

**Sent.** The subject, the first 2,000 characters of the body, the source, the customer email and up to 5 earlier decisions of the customer (date, urgency, category) go to the model through the platform's model call (`k9o.ai.generate`). The extension calls no other host.

**Permissions held.** `documents` propose, read and delete on `ticket_triages` and on `ticket_lifecycle` only (delete is used by erase), and `ai` generate. It holds no write grant on either collection: every write is a proposal. The hourly check uses read and propose on `ticket_lifecycle` and nothing else.

## 7. Limits

| Limit | Value |
|---|---|
| `ticket_id`, `customer_id`, `conversation_id` | 1 to 128 characters |
| `customer_email` | 3 to 254 characters, contains `@` |
| `subject` | 1 to 500 characters |
| `body` | 1 to 20,000 characters; the first 2,000 reach the model |
| `source` | 1 to 64 characters |
| Model answer | up to 256 tokens; `reasoning` up to 280 characters |
| List page | default 50, maximum 500 records; `cursor` 1 to 1,024 characters |
| Prior decisions given to the model | the 5 most recent of up to 50 read |
| One erase call | up to 5,000 records in each collection (50 rounds of 100) |
| Hourly check | 5 pages of 100 events, 20 seconds, 50 proposals, 100 re-reads, a 45-day window; resolution targets 1 to 720 hours |
| `created_at` as the opened time | not more than 5 minutes ahead of the clock, not older than 90 days |
| Rate limit | none set by the extension |

## 8. Placeholders

| Placeholder | Meaning |
|---|---|
| `<gateway-url>` | The base address of your gateway. |
| `<project-slug>` | The slug of the project the extension is installed in. |
| `<operator-token>` | An operator token. The snippets read it from `K9O_OPERATOR_TOKEN`. It is the access token from a Console sign-in or from CLI device login. A personal access token is refused. |

The snippets read these environment variables:

| Variable | Value |
|---|---|
| `K9O_GATEWAY_URL` | `<gateway-url>` |
| `K9O_PROJECT_SLUG` | `<project-slug>` |
| `K9O_OPERATOR_TOKEN` | The operator token. |

Every route is under `<gateway-url>/@<project-slug>/extensions/customer-support-triage-agent/api`.

## 9. Where to go next

- [Usage guide](usage-guide.md): send a first ticket, approve it, read results, triage again, erase a customer, and what the agent is told.
- [API reference](api-reference.md): every route, the collections, the settings and the errors.
