---
title: "Mac app as a thin wrapper over starmax"
labels: enhancement,app
---

## Proposal
Rebase `mac-app-skeleton` onto main. The SwiftUI app shells out to `bin/starmax` only (rip, rescue, status, verify) and parses a new `--json` output mode for progress and results. No logic duplicated in Swift.

## Acceptance
The app rips and rescues a disc end to end using only `starmax` commands; removing the app leaves the CLI workflow unchanged.

Depends on: `--json` output for rip/rescue/status.
