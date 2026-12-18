---
title: "Rescue: warn when --src is missing instead of breaking automations"
labels: compat,rescue
---

## Problem
`--src` became required. Shortcuts or Automator actions that called rescue without it now fail.

## Proposal
Audit the Shortcuts/Automator docs on `features-next` and update the examples to pass `--src`. Error text points to the README section.

## Acceptance
Every documented one-click path passes `--src`.
