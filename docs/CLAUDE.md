# CLAUDE.md: docs/

Owner: Ancung. Root rules in `/CLAUDE.md` also apply.

| File | What |
|---|---|
| `PRD-Hireling.md` | Product spec: behaviour, parameters, priorities, risks, roadmap. Source of truth |
| `interface.md` | Frozen public interface between workstreams; changes only via an `interface-change` issue |
| `THREATS.md` | Each PRD §5.2 loophole → rule → the tests that check it; untested threats say so. Written by Wikan (approved on #30); update it when a test is added or renamed |
| `gno-notes.md` | Gno.land reference for the team. Items marked "(verify)" are not confirmed yet |
| `deploy-v1.md` | Checklist for the v1 deploy to Onyx (Ancung only): measured costs, the `addpkg` calls, what to check and record |
| `superpowers/plans/` | One implementation plan per workstream (`superpowers:writing-plans`) |

When the PRD and `interface.md` disagree, stop and open a `question` issue.
