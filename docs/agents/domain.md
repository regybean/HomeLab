# Domain docs

How skills use this repo's domain docs. Single context: one glossary, one ADR directory.

## Before exploring, read

- `GLOSSARY.md` (repo root): domain terms (Hub, Service, Gateway, ...).
- `docs/adr/`: decisions that touch the area you are about to change.

If a file you'd expect is missing, carry on. Don't flag it or create it upfront; `/domain-modeling` adds terms and ADRs when they get resolved.

## ADRs

- Files `docs/adr/NNNN-<slug>.md`, numbered in sequence from `0001`. Gaps are fine; never renumber.
- Cite by path, e.g. `docs/adr/0001-gateway-proxies-ha-as-admin.md`, not a bare number.
- A decision changes: edit the ADR in place. A superseded ADR is deleted (git keeps the history).

## GLOSSARY.md

Terms only: `## Language` entries (definition + `_Avoid_:` synonyms), relationships if any. No design-decision text; that goes in an ADR.

## Use the vocabulary

Name concepts with glossary terms in issues, tests, commits and code. A concept with no term means either invented language (reconsider) or a real gap (note it for `/domain-modeling`).

## Flag ADR conflicts

If your change contradicts an ADR, say so explicitly rather than silently overriding:

> _Contradicts `docs/adr/0001-gateway-proxies-ha-as-admin.md`, but worth reopening because ..._
