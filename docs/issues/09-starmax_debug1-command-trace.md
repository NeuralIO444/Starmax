---
title: "STARMAX_DEBUG=1 command trace"
labels: hardening,debug
---

## Proposal
When `STARMAX_DEBUG=1`, scripts run `set -x` with `BASH_XTRACEFD` pointing at `<log>.trace`, and `PS4` showing file:line. Python helpers log their argv and timings.

## Acceptance
A debug rip leaves a `.trace` next to the log with every command; normal runs produce no trace.
