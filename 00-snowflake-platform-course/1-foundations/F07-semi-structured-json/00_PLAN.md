# F07: Semi-structured Data (Nested JSON)

**Time:** 2 hrs | **Cost:** about 0.1 credits | **Depends on:** F06 (stage and file formats)

## Ticket
> The card processor sends authorization events as nested JSON: card, merchant, location, geo, an array of
> fraud rules, and an optional wallet. The fraud team wants two clean tables: one row per event and one row per
> triggered rule. Events with no rules must not disappear. The processor is upgrading next week, so build it to
> survive their changes.

### Acceptance criteria
1. Raw events landed in `FINCORE_RAW.CARDS.CARD_EVENTS_RAW` (VARIANT + lineage).
2. You discovered the JSON structure with a query, not by opening a file.
3. View `FINCORE_CORE.CARDS.CARD_EVENTS`: one row per event, typed columns, `WALLET_TYPE` nullable, `RULES_COUNT`.
4. View `FINCORE_CORE.CARDS.CARD_EVENT_RULES`: one row per triggered rule.
5. A query that counts events with zero rules (needs `OUTER => TRUE`).
6. Break/fix: after the processor upgrade, both views return correct values for old **and** new events.
7. `03_prove.sql` returns all `PASS`.

## Skip Test (20 minutes, no docs, no AI)
Run `00_source_drop.sql`, load the files into a VARIANT table, then:
1. Write one query that lists every distinct JSON path in the data, with its type and how often it appears.
2. In one query, return event_id, network, merchant city, latitude and each triggered rule's id (one row per rule).
3. Count events that have **no** rules, using FLATTEN.
4. What's the difference between `V:amount.value::NUMBER` and `TRY_TO_NUMBER(V:amount.value::STRING)`, and when does it matter?

Pass = all 4 correct, then run `90_fast_forward.sql`. Answers: `solutions/`.

## Steps
1. [ ] Run `00_source_drop.sql`.
2. [ ] `01_lab.sql` section 1: land the raw events.
3. [ ] Section 2: discover the structure with recursive FLATTEN.
4. [ ] Section 3: path notation and casting, then the events view (`YOUR TURN 1`).
5. [ ] Section 4: FLATTEN the rules array (`YOUR TURN 2`, `YOUR TURN 3`).
6. [ ] `02_break_fix.sql`: the processor upgrade.
7. [ ] `03_prove.sql`. All `PASS`.
8. [ ] Fill in `worksheet/semi_structured_patterns.md`.

## Things to watch
- **Paths are case-sensitive.** `V:Card` is not `V:card`. A wrong path returns NULL, not an error, so a typo looks like missing data.
- **Always cast** (`::STRING`, `::NUMBER`). Without a cast you get a VARIANT, and strings come back with quotes.
- **`FLATTEN` drops rows whose array is empty or missing**, unless you use `OUTER => TRUE`.
- **Snowflake stores common VARIANT paths in columnar form**, so `V:card.network` usually prunes and scans like a real column. Very irregular JSON loses that benefit.
- **Schema drift shows up as NULLs or wrong values, not errors.** You need data checks (null rates, ranges by source file). The [data quality lesson](../../../01-metadata-driven-data-quality/) shows how to automate them.

## Stretch goals
- Build the events view as a typed table instead, then compare query time and bytes scanned for a filter on `NETWORK`.
- Use `OBJECT_KEYS`, `OBJECT_DELETE` and `OBJECT_INSERT` to strip PII (customer_id) out of the raw object before sharing it.

## Notes
(write what you learn here)
