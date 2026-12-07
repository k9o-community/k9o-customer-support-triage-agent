# Customer Support Triage Agent: API reference

For operators and integrators. Every route is under `<gateway-url>/@<project-slug>/extensions/customer-support-triage-agent/api`. Every route except `POST /erasure` takes an operator token in the `authorization: Bearer` header. Placeholders: `<gateway-url>`, `<project-slug>`, and `K9O_OPERATOR_TOKEN` (an operator token).

Every failure body has the shape `{ "ok": false, "error": string, "code": string }`. The `error` text names a field and never repeats a value you sent.

A failure also carries `message` (the same text as `error`) and `context` (the other fields of the failure).

## Contents

1. [Functions](#1-functions)
2. [Routes](#2-routes)
3. [Tables](#3-tables)
4. [Settings](#4-settings)
5. [Events the extension writes](#5-events-the-extension-writes)
6. [Errors](#6-errors)

## 1. Functions

### `bff`

The one sandbox function the extension packages. It hosts the routes in section 2: an operator reaches it through the operator routes, the platform's scheduler through `POST /sla/check`, and the platform's erasure process through `POST /erasure`.

| | |
|---|---|
| Called by | operator, through a route; the platform's scheduler, through `POST /sla/check`; the platform's erasure process, through `POST /erasure` |
| Needs | the role of the route called |
| Idempotent | per route, see section 2 |
| Limits | none set by the extension |

## 2. Routes

### `POST /tickets/submit`

Triages one ticket and queues the result as a proposal, together with the ticket's events: an `opened` event unless the ticket already has an approved one, and a `triaged` event. The `ticket_lifecycle` store is read first, so a missing collection answers 409 before the model is called.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_EDITOR`, in the project of the path |
| Idempotent | no; each call asks the model again and queues a new proposal |
| Limits | `body` 1 to 20,000 characters; the first 2,000 reach the model |

**Input** (JSON body)

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `ticket_id` | string | yes | | 1 to 128 characters. Stored as `ticket_id`. |
| `customer_id` | string | yes | | 1 to 128 characters. Stored as `customer_id`. |
| `customer_email` | string | yes | | 3 to 254 characters, contains `@`. Sent to the model, not stored. |
| `subject` | string | yes | | 1 to 500 characters. Sent to the model, not stored. |
| `body` | string | yes | | 1 to 20,000 characters. |
| `source` | string | yes | | 1 to 64 characters, for example `intercom`. |
| `conversation_id` | string | no | | 1 to 128 characters. Accepted and not used. |
| `created_at` | ISO 8601 timestamp | no | | The ticket's opened time when it carries an offset, is not more than 5 minutes ahead of the clock and is not older than 90 days; otherwise the clock is used and `lifecycle.opened_at_note` says why. |

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `ticket_id` | string | The id sent. |
| `status` | string | `queued`. The proposal waits for an admin to approve it in the platform approval queue. |
| `proposal_id` | string | The id of the queued proposal. |
| `urgency` | string | The priority: `P1` (highest), `P2`, `P3` or `P4`. |
| `category` | string | `bug`, `billing`, `feature_request`, `onboarding`, `account` or `other`. |
| `suggested_team` | string | `engineering`, `success`, `sales`, `finance` or `general`. |
| `reasoning` | string | Up to 280 characters. |
| `lifecycle.proposal_ids` | array of string | The event proposals queued with the triage. |
| `lifecycle.opened_at` | ISO 8601 timestamp | The ticket's opened time. |
| `lifecycle.opened_at_source` | string | `created_at`, `clock`, or `existing` when the ticket already had an opened event. |
| `lifecycle.opened_at_note` | string | Present when `created_at` was sent and not used, with the reason. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | A field is missing or out of bounds, or the body is not an object. | Fix the field `error` names. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_HISTORY_FAILED` | 502 | The customer's earlier decisions could not be read. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTINGS_UNAVAILABLE` | 503 | The install settings could not be read or one is not valid; nothing was sent to the model. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTING_REFUSES_TRIAGE` | 409 | The default model is not in the allowed models, or no category is enabled; nothing was sent to the model. | Correct the install setting. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_INFERENCE_FAILED` | 502 | The model call failed. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_MODEL_OUTPUT_INVALID` | 422 | The model's answer was not a JSON object with valid `urgency`, `category` (one of the enabled categories), `suggested_team` and a non-empty `reasoning`. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_WRITE_FAILED` | 502 | The proposal was not queued. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_LIFECYCLE_FAILED` | 502 | The triage proposal was queued but an event proposal was not; the message says how many were. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_READ_FAILED` | 502 | The ticket's events could not be read. | Call again. |

**Example**: `snippets/illustrative/triage-a-ticket.sh`, `snippets/illustrative/triage-a-ticket.sh`

### `POST /tickets/:ticket_id/retriage`

Triages a ticket that has an approved `opened` event again, from content you send, and queues the result as a new triage proposal and a new `triaged` event.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_EDITOR` |
| Idempotent | no; each call queues a new proposal |
| Limits | as `submit` |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `ticket_id` (path) | string | yes | | 1 to 128 characters. The ticket id is the path's; a body `ticket_id` is ignored. |
| `customer_email` | string | yes | | 3 to 254 characters, contains `@`. |
| `subject` | string | yes | | 1 to 500 characters. |
| `body` | string | yes | | 1 to 20,000 characters. |
| `source` | string | yes | | 1 to 64 characters. |
| `conversation_id` | string | no | | 1 to 128 characters. Accepted and not used. |
| `created_at` | ISO 8601 timestamp | no | | Accepted and not used. |

The customer id is the one on the ticket's opened event; a body `customer_id` is ignored. `created_at` is accepted and not used.

**Output** (HTTP 200): the same fields as `submit`; `lifecycle` carries `proposal_ids` only. The approved decision does not change until an admin approves the new proposals in the platform approval queue. A `triaged` event changes a ticket's priority and never when it ended.

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The path id or a body field is invalid, or the body is not an object. Checked before the ticket is looked up. | Fix the field `error` names. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_READ_FAILED` | 502 | The ticket's events could not be read. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_TICKET_NOT_FOUND` | 404 | The ticket has no approved opened event, including a first submit still waiting for approval. | Approve the first submit, then call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_LIFECYCLE_FAILED` | 502 | The event proposal was not queued. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_HISTORY_FAILED` | 502 | The customer's earlier decisions could not be read. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTINGS_UNAVAILABLE` | 503 | The install settings could not be read or one is not valid; nothing was sent to the model. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTING_REFUSES_TRIAGE` | 409 | The default model is not in the allowed models, or no category is enabled; nothing was sent to the model. | Correct the install setting. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_INFERENCE_FAILED` | 502 | The model call failed. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_MODEL_OUTPUT_INVALID` | 422 | The model's answer failed validation. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_WRITE_FAILED` | 502 | The proposal was not queued. | Call again. |

**Example**: `snippets/illustrative/retriage-a-ticket.sh`, `snippets/illustrative/retriage-a-ticket.sh`

### `POST /tickets/:ticket_id/resolve`

Proposes that a ticket is resolved or closed, as a new `resolved` or `closed` event in `ticket_lifecycle`. Nothing is updated in place.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_EDITOR` |
| Idempotent | no; each call queues a new proposal, and a duplicate is harmless |
| Limits | the ticket's events are read in up to 5 pages of 100 |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `ticket_id` (path) | string | yes | | 1 to 128 characters. |
| `status` | string | yes | | `resolved` or `closed`. |

Allowed: open to resolved, open to closed, resolved to closed. There is no reopen. The end time is the clock's; the body cannot set it. The customer id is the one on the ticket's opened event.

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `ticket_id` | string | |
| `status` | string | `queued`. |
| `requested` | string | `resolved` or `closed`. |
| `proposal_id` | string | The queued proposal. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The path id is invalid, or `status` is not `resolved` or `closed`. | Fix the field. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_TICKET_NOT_FOUND` | 404 | The ticket has no approved opened event. | Approve the first submit, then call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_TICKET_ENDED` | 409 | The ticket is already closed, or is resolved and `resolved` was asked. | Nothing to do. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_READ_FAILED` | 502 | The ticket's events could not be read. | Call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_LIFECYCLE_FAILED` | 502 | The proposal was not queued. | Call again. |

### `POST /sla/check`

The hourly resolution-target check. The manifest declares it with `auth: "schedule"` and no role: an operator token cannot reach it, and only the platform's scheduler calls it, for the schedule `sla-breach-check` (`@hourly`). The handler refuses any other caller with 403 before it reads anything. The request body is never read.

| | |
|---|---|
| Called by | the platform's scheduler |
| Needs | nothing from you; it takes no operator role |
| Idempotent | no; a repeated fire can propose the same flag again while the first proposal is waiting for its checker |
| Limits | 5 pages of 100 events, 20 seconds, 50 proposals, 100 re-reads, a 45-day window |

**What it does.** Reads the settings first (section 4). When they are unavailable or the switch is off it does nothing. Otherwise it reads up to 500 ticket-opened events (`event_kind` opened, one per ticket; 5 pages of 100), so it checks up to 500 tickets a run, the first 500 in the store's order because the read has no ordering control. It selects the tickets opened in the last 45 days and older than the resolution target of the priority they were opened with (the clock is resolution time, from the opened time to the first `resolved` or `closed` event). For each, oldest first, it reads the ticket's events again, derives the state again, and skips the ticket if it has ended, is flagged, or is no longer past its target; otherwise it proposes one `sla_flagged` event with `flag_priority` and `flag_hours`. A failed re-read stops the run (`reread_failed`) and proposes nothing from the page copy. It flags a breach only: it reassigns, escalates, replies to and contacts no one, and calls no model.

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `skipped` | string | `disabled` or `settings_unavailable`; the only field besides `audit`. |
| `ran` | boolean | `true` when the check ran. |
| `read` | integer | Event documents read. |
| `breached` | integer | Open tickets past their target within the window, as the pages showed them. |
| `proposed` | integer | Flags proposed. |
| `skipped_tickets` | integer | Tickets skipped after the re-read. |
| `failed` | integer | Proposals that failed; the next run continues. |
| `over_cap` | integer | Breached tickets not handled because a bound ended the run. |
| `older_open` | integer | Tickets in the ticket-opened read that were opened more than 45 days ago, left alone. It counts only the tickets that read held. |
| `stopped` | string or null | `page_cap`, `time_budget`, `proposal_cap`, `reread_cap`, `reread_failed`, or null. |
| `audit` | string | `failed` when the audit emit was refused (section 5). |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_SCHEDULE_CALLER_REQUIRED` | 403 | The caller is not the scheduler for this schedule. | Nothing; only the scheduler calls it. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_READ_FAILED` | 502 | The events could not be read. | The next run is the retry. |
| `COLLECTION_MISSING` | 409 | `ticket_lifecycle` does not exist. | An operator creates it. |

### `GET /tickets/:ticket_id/decision`

Reads the latest approved triage decision of one ticket.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_VIEWER` |
| Idempotent | yes; a read |
| Limits | none set by the extension |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `ticket_id` (path) | string | yes | | 1 to 128 characters. |

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `ticket_id` | string | |
| `customer_id` | string | |
| `urgency` | string | `P1`, `P2`, `P3` or `P4`. |
| `category` | string | One of the six categories. |
| `suggested_team` | string | One of the five teams. |
| `reasoning` | string | |
| `model` | string | `phi-3-mini` or `mistral-7b`, as the install setting names it. |
| `triaged_at` | ISO 8601 timestamp | When the proposal was made. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The path id is empty or longer than 128 characters. | Send a valid id. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_DECISION_NOT_FOUND` | 404 | No approved decision has this id; the proposal may be waiting for approval. | An admin approves it in the platform approval queue. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_READ_FAILED` | 502 | The read failed. | Call again. |

**Example**: `snippets/illustrative/read-a-decision.sh`, `snippets/illustrative/read-a-decision.sh`

### `GET /tickets`

Lists approved decisions, each ticket once as its latest record, with an optional filter.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_VIEWER` |
| Idempotent | yes; a read |
| Limits | `limit` 1 to 500, default 50 |

**Input** (query string)

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `urgency` | string | no | | `P1`, `P2`, `P3` or `P4`. Case-sensitive. |
| `category` | string | no | | One of the six categories. |
| `suggested_team` | string | no | | One of the five teams. |
| `limit` | integer | no | 50 | 1 to 500. |
| `cursor` | string | no | | 1 to 1,024 characters; the `next_cursor` of the previous page. |

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `items` | array of decision | Each item has the fields of `decision`. A page can hold fewer than `limit` items. |
| `next_cursor` | string | Absent on the last page. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | A filter value is outside its set, `limit` is not an integer from 1 to 500, or `cursor` is not 1 to 1,024 characters. | Fix the parameter `error` names. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_READ_FAILED` | 502 | The read failed. | Call again. |

**Example**: `snippets/illustrative/list-decisions.sh`, `snippets/illustrative/list-decisions.sh`

### `DELETE /customers/:customer_id/tickets`

Deletes every record in `ticket_triages` and every event in `ticket_lifecycle` whose `customer_id` is the given id.

| | |
|---|---|
| Called by | operator |
| Needs | `PROJECT_ADMIN` |
| Idempotent | yes; a second call deletes 0 |
| Limits | up to 5,000 records a call from each collection (50 rounds of 100) |

**Input**

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `customer_id` (path) | string | yes | | 1 to 128 characters. |

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `customer_id` | string | The id sent. |
| `deleted` | integer | Records and events deleted by this call, across both collections. |
| `stores` | object | `ticket_triages` and `ticket_lifecycle`: the count deleted from each. |

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The path id is empty or longer than 128 characters. | Send a valid id. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_ERASE_QUEUED` | 409 | A project approval policy queued a delete; it was not applied. | Approve the queued deletion or lift the policy, then call again. |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_ERASE_FAILED` | 502 | A delete failed, or the customer has more than 5,000 records. | Call again. |

**Example**: `snippets/illustrative/erase-a-customer.sh`, `snippets/illustrative/erase-a-customer.sh`

### `POST /erasure`

The platform's subject-erasure call. The manifest declares it as the extension's `erasure_hook` with `auth: "erasure"` and no role: an operator token cannot reach it, and only the platform's erasure process calls it.

| | |
|---|---|
| Called by | the platform, when a subject is erased |
| Needs | nothing from you; it takes no operator role |
| Idempotent | yes; the answer does not depend on the delivery |
| Limits | `deliveryId`, `erasureId` and `subjectId` 1 to 128 characters |

**Input**: a JSON body. The platform sends its opaque ids and a count per collection it matched itself, never an email address.

| Field | Type | Required | Default | Notes |
|---|---|---|---|---|
| `deliveryId` | string | yes | | Stable across the platform's retries. |
| `erasureId` | string | yes | | The erasure request. |
| `subjectId` | string | yes | | The platform's opaque subject id. |
| `matches` | array of object | no | | `kind`, `name` and `count` per collection the platform matches itself. The agent does not read it. |

**What it does.** `ticket_triages` and `ticket_lifecycle` are keyed by `customer_id`, the id your support system gives a customer. The agent stores no email address (the customer email goes to the model in the prompt and is never written) and no platform user id. The platform cannot match that value to a subject, so the agent can match nothing in either collection. The call deletes nothing and says so.

**Output** (HTTP 200)

| Field | Type | Notes |
|---|---|---|
| `status` | string | `done`. |
| `outcome.deleted` | integer | Records erased for the subject: `0`. |
| `outcome.not_found` | integer | Collections the agent could not match to the subject: `2`. |
| `outcome.ticket_triages` | integer | Records deleted from `ticket_triages`: `0`. |
| `outcome.ticket_lifecycle` | integer | Events deleted from `ticket_lifecycle`: `0`. |

The erasure receipt carries these counts, so a zero reads as "could not be matched", not as "covered". To erase a customer's records, call [`DELETE /customers/:customer_id/tickets`](#delete-customerscustomer_idtickets).

**Errors**

| Code | Status | When | What to do |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | The body is not an object, or `deliveryId`, `erasureId` or `subjectId` is missing or longer than 128 characters. | Nothing: the platform counts it as a failed attempt and retries. |

## 3. Tables

Two documents collections, no tables and no migrations.

### `ticket_triages`

A documents collection in the project. The extension holds `propose`, `read` and `delete` on it and no direct write. It holds personal data about the support customer: `ticket_id` and `customer_id` are identifiers (the entry is `external`, keyed by the caller's customer id), and `triage_reasoning` is free text that can repeat what the ticket said.

| Column | Type | Nullable | Default | Meaning |
|---|---|---|---|---|
| `id` | string | no | assigned on approval | Record id. |
| `ticket_id` | string | no | | The ticket id sent. |
| `customer_id` | string | no | | The customer id sent. |
| `triage_urgency` | string | no | | `P1`, `P2`, `P3` or `P4`. A record holding `P0` to `P3` from the earlier scale is not returned. |
| `triage_category` | string | no | | One of the six categories. |
| `triage_suggested_team` | string | no | | One of the five teams. |
| `triage_reasoning` | string | no | | Up to 280 characters. |
| `triage_model` | string | no | | `phi-3-mini` or `mistral-7b`. |
| `triage_at` | ISO 8601 timestamp | no | | When the proposal was made. |

| | |
|---|---|
| Indexes | none declared by the extension |
| Written by | an admin's approval of a proposal in the platform approval queue; never directly |
| Read by | the routes `decision`, `retriage`, `list` and the history read of `submit` |
| Retention | none set; a record stays until `erase` deletes it |
| Largest read page | 500 records (`GET /tickets` `limit`); the history read takes 50 |

A ticket triaged more than once has one record per approved triage; the routes return the one with the newest `triage_at`.

### `ticket_lifecycle`

The ticket store: append-only event documents. The extension holds `propose`, `read` and `delete` on it and no direct write; `delete` is used only by the erase route. No event is ever updated: each writer proposes a new document with the ticket id, the customer id and its own fields only. The `external` personal-data entry declares `ticket_id` and `customer_id` as identifiers and every other column as content.

| Column | Type | Nullable | Meaning |
|---|---|---|---|
| `id` | string | no | Document id, assigned on approval. |
| `ticket_id` | string | no | The ticket id (identifier). |
| `customer_id` | string | no | The customer id (identifier). |
| `event_kind` | string | no | `opened`, `triaged`, `resolved`, `closed` or `sla_flagged`. |
| `event_at` | ISO 8601 timestamp | no | When the event happened. |
| `priority` | string | yes | `opened` and `triaged`: `P1` to `P4`. |
| `flag_priority` | string | yes | `sla_flagged`: the priority the breach was judged at. |
| `flag_hours` | integer | yes | `sla_flagged`: the resolution target in hours in force. |

| | |
|---|---|
| Written by | an admin's approval of a proposal; never directly |
| Read by | `submit`, `retriage`, `resolve` (the events of one ticket, up to 500) and the hourly check (pages of 100 of the ticket-opened events, up to 500) |
| Retention | none set; an event stays until `erase` or a project admin deletes it |

State is derived on read: the earliest `opened` event gives the opened time (a duplicate is ignored), the latest `triaged` event gives the priority (the opened event's priority when there is none), any `resolved` or `closed` event ends the ticket with `closed` winning over `resolved`, and any approved `sla_flagged` event marks it flagged. A late, repeated or out-of-order event can never undo an end.

## 4. Settings

Six install settings, all protected (a change needs a fresh step-up): two for the hourly check and four for triage. The extension has no feature flag. A triage reads its settings again on every request, and none is taken from a request body.

| Key | Type | Default | Range | Meaning |
|---|---|---|---|---|
| `sla_check_enabled` | boolean | `false` | | The switch for the hourly resolution-target check. While off, or while the settings cannot be read, the check does nothing. |
| `sla_thresholds_by_priority` | object | `{ p1: 1, p2: 4, p3: 24, p4: 72 }` | each of `p1` to `p4` is an integer from 1 to 720 | The resolution target in hours for each priority. The defaults apply only when the whole object is not set; a missing or invalid field stops the check. |
| `enabled_intent_labels` | list | all six categories | `bug`, `billing`, `feature_request`, `onboarding`, `account`, `other`; at most 6, no repeats | The categories the model may choose from. The prompt and the answer check use the list; an answer outside it is a 422 and nothing is proposed. An empty list refuses triage. |
| `inference_models_allowlist` | list | `["phi-3-mini"]` | `phi-3-mini`, `mistral-7b`; at most 2, no repeats | The models triage may call. An empty list refuses triage. |
| `default_inference_model` | enum | `phi-3-mini` | `phi-3-mini` or `mistral-7b` | The one model every triage uses. It must be in `inference_models_allowlist`, or triage is refused. |
| `audit_inference_execution_enabled` | boolean | `false` | | The switch for the audit of model calls. When on, each model call tries to emit one audit event. |

Triage reads `enabled_intent_labels`, `inference_models_allowlist`, `default_inference_model` and `audit_inference_execution_enabled` with the plugin token before any model call. A read that fails, or a value that is not of its declared shape (not a list of listed values without repeats, not one of the two models, not a boolean), answers 503 `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTINGS_UNAVAILABLE`; a default model outside the allowed models, or an empty category list, answers 409 `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTING_REFUSES_TRIAGE`. In both cases nothing is sent to the model, and the agent never falls back to another model or to all categories.

The check reads its settings first on every run, with the plugin token: a read that fails, an enable that is not a boolean, or a target that is missing, not a whole number or outside 1 to 720 is a no-op (`skipped: settings_unavailable`), which is distinct from off (`skipped: disabled`).

Model: `llm.default` is `phi-3-mini`; `llm.compatibility` is `phi-3-mini` and `mistral-7b`. The extension asks for the model `default_inference_model` names (`phi-3-mini` unless changed), and only when `inference_models_allowlist` lists it; the request cannot change it.

## 5. Events the extension writes

The extension emits no audit event of its own today. When `audit_inference_execution_enabled` is on, each model call tries to emit `extension.customer-support-triage-agent.inference_executed` (the model, the outcome `ok`, `parse_failed` or `inference_failed`, and `tokens_used`; never a ticket, customer or text); it is best effort in the same way, and the answer then says `audit: failed`. The hourly check tries to emit one run summary per run (`extension.customer-support-triage-agent.sla_check_run`: the schedule name, the outcome and the counts read, breached, proposed, skipped, failed and over_cap; never a ticket id, priority, hours or customer). The platform does not accept extension audit events yet, so the emit is best effort: no event is written until the platform accepts them, a refused emit never changes a run, and the response says `audit: failed`. The ticket events of section 3 are documents in `ticket_lifecycle`, not audit events. Each triage proposal carries a rationale string, `AI triage classifier inferred urgency=<value>, category=<value>, team=<value>. Reasoning: <reasoning>`, which the approver reads in Approvals. An event proposal carries a one-line rationale naming the ticket id and the priority (for example `Ticket <id> triaged at priority <P>.`), never the customer id.

## 6. Errors

Retry column: whether a second identical call can succeed. The agent returns no `reason` field; the `error` text is a constant sentence.

| Code | Status | Meaning | Retry |
|---|---|---|---|
| `K9O_VALIDATION_ERROR` | 400 | A path, query or body value is missing or out of bounds. | no, fix the input |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_DECISION_NOT_FOUND` | 404 | No approved decision for the ticket. | yes, once approved |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_TICKET_NOT_FOUND` | 404 | The ticket has no approved opened event. | yes, once approved |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_TICKET_ENDED` | 409 | The ticket is already ended (closed, or resolved and `resolved` asked). | no |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_LIFECYCLE_FAILED` | 502 | An event proposal was not queued. | yes |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_SCHEDULE_CALLER_REQUIRED` | 403 | `POST /sla/check` was called by something other than the platform's scheduler. | no |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_MODEL_OUTPUT_INVALID` | 422 | The model's answer failed validation. | yes |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTINGS_UNAVAILABLE` | 503 | The install settings could not be read or one is not valid; nothing was sent to the model. | yes |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_SETTING_REFUSES_TRIAGE` | 409 | The default model is not in the allowed models, or no category is enabled; nothing was sent to the model. | after the setting is corrected |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_INFERENCE_FAILED` | 502 | The model call failed. | yes |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_WRITE_FAILED` | 502 | The proposal was not queued. | yes |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_HISTORY_FAILED` | 502 | The customer's earlier decisions could not be read. | yes |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_READ_FAILED` | 502 | The collection could not be read. | yes |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_ERASE_FAILED` | 502 | The delete failed, or more than 5,000 records matched in a collection. | yes |
| `CUSTOMER_SUPPORT_TRIAGE_AGENT_ERASE_QUEUED` | 409 | A project approval policy queued the delete; nothing was applied. | yes, after approval or lifting the policy |
| `COLLECTION_MISSING` | 409 | The `ticket_triages` or `ticket_lifecycle` collection does not exist in the project. The body also carries `collection`, the collection's name. Any route that reads, proposes into or deletes from it can answer this. | yes, after an operator creates the collection (Console, Data > Collections) |
