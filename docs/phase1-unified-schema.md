# Phase 1 — Unified Metric Schema & Capture Design

Goal: gather the fine-grained metrics each source exposes, in near-realtime, and
present them in one pane. This doc fixes the data model that makes that possible
and the plan to migrate the three existing services onto it.

## The core decision: two axes, one envelope

Every source is normalized to `MetricSample` (see
[MetricSample.swift](../AIUsageDash/Models/MetricSample.swift)). A sample carries
exactly one of two measurement axes, and **they are never flattened together**:

| Axis | Question it answers | Shape | Time |
|---|---|---|---|
| `.cost` | How many tokens / how many dollars? | flow, aggregatable by day/model | provider's bucket clock |
| `.context` | What is filling the model's window? | per-session snapshot | our read clock (`capturedAt`) |

These were conflated by the old `ProviderSummary` (one `totalTokens`, one
`costUSD`) and `CursorSummary` (`includedTokens`/`onDemandTokens`). Neither could
express the per-category context breakdown, and neither carried real time-series.

## Source → schema mapping

| Source | Local? Realtime? | Produces | Notes |
|---|---|---|---|
| Claude Code `~/.claude/usage_log.jsonl` | yes / file-watch | `.cost` per session | already parsed; richest local cost signal |
| OpenAI Usage/Costs API | no / poll | `.cost` per model/day | **migrate off legacy `/v1/usage`** to `/v1/organization/usage/*` + `/costs`; needs admin key |
| Cursor billing dashboard (WKWebView) | no / scrape | `.cost` (quota tokens, no $) | keep existing scrape; included/on-demand → `cachedTokens`-style split TBD |
| Cursor `state.vscdb` `promptTokenBreakdown` | yes / watch `-wal` | `.context` per composer | proven by `Tools/extract_cursor_context.swift` |

Note the asymmetry: only Cursor currently exposes a `.context` breakdown. Claude
Code transcripts carry per-message input/output/cache token counts (a `.cost`
signal), not a category breakdown — so the context axis is Cursor-only until/if
another source exposes one. The schema is ready for it regardless.

## Persistence: the app owns the time-series

The snapshot-vs-history problem is the crux. Cursor overwrites
`promptTokenBreakdown` per composer; OpenAI's legacy endpoint and the Cursor
dashboard are recomputed each call. **No source keeps history for us.**

Plan: an append-only store the app owns, in Application Support, written as
newline-delimited `MetricSample` JSON (consistent with how we already read JSONL
sources). Each capture cycle appends only samples whose `id` is new — the dedupe
identity in `MetricSample.makeID` ensures identical re-reads collapse while real
changes accumulate. This is what turns three snapshot sources into trends.

(If query needs outgrow JSONL — filtering by source/axis/time across a long
history — the migration target is a small local SQLite via GRDB. JSONL first;
it's enough to ship the trend views and validate the dedupe behavior.)

## Realtime strategy

- **Local files** (`usage_log.jsonl`, `state.vscdb-wal`): `DispatchSource`
  file-system watches → re-read only the changed source → append new samples.
  This is the genuine near-realtime win and it's entirely offline.
- **Network** (OpenAI): can't watch; poll on an interval (start 60s, backoff).
- `UsageStore.refresh()` evolves from a one-shot fan-out into a coordinator that
  owns the watchers + poller and publishes a rolling `[MetricSample]`.

## CursorService rewrite

Split responsibilities rather than overload one type:

- `CursorBillingService` — today's WKWebView dashboard scrape → `.cost` samples.
- `CursorContextService` — **new**, the extractor's logic promoted into the app:
  safe-copy `state.vscdb` (+ `-wal`/`-shm`), open read-only, query
  `composerData:%` rows with `promptTokenBreakdown`, emit `.context` samples.
  Read-only/copy discipline is mandatory — the DB is live and ~216 MB.

The standalone `Tools/extract_cursor_context.swift` stays as a fixture/oracle:
the in-app service must produce the same samples it does.

## Open questions before build

1. **OpenAI admin key** — the fine-grained Usage/Costs API needs an org admin
   key, not the `sk-proj-` key we store today. Acceptable to ask the user for one
   (Keychain), or stay on the coarse legacy endpoint for now?
2. **Cursor billing mapping** — included vs on-demand quota tokens don't have a
   dollar figure; represent as two `.cost` samples tagged by a plan dimension, or
   model a dedicated quota field?
3. **Retention** — how long does the owned time-series keep samples before
   rolling off?
