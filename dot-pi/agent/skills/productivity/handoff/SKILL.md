---
name: handoff
description: Compact the current conversation into a handoff document for another agent to pick up.
argument-hint: "What will the next session be used for?"
disable-model-invocation: true
---

Write a handoff document summarising the current conversation so a fresh agent can continue the work.

## Destination

1.  Identify the active or target Aven task reference (check `aven list -A --status active` or the task reference discussed in the current session).
2.  When a target Aven task exists, record the handoff document as a durable note on that task via `aven note <task-ref> --stdin`.
3.  If no Aven task applies to the conversation, ask whether to attach the handoff to an existing/new task or save it to the OS temporary directory (`$TMPDIR`, else `/tmp`; `%TEMP%` on Windows) - never the current workspace.

## Content Rules

-   Structure the handoff with clear sections:
    -   `## Handoff Summary`: completed work, key decisions, and current state.
    -   `## Artifacts & References`: paths, commits, diffs, specs, or URLs. Do not duplicate content already captured in other artifacts (specs, plans, ADRs, issues, commits, diffs); reference them by path or URL instead.
    -   `## Next Session Focus`: remaining work, blockers, and next steps. If the user passed arguments, treat them as a description of what the next session will focus on and tailor the doc accordingly.
    -   `## Suggested Skills`: name which skills the next agent should load.
-   Redact any sensitive information, such as API keys, passwords, or personally identifiable information.
