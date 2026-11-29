---
name: delegate-work-efficiently
description: Use for multipart research, analysis, planning, writing, or documentation when subagents can answer independent questions or produce independent deliverables. Handle simple standalone tasks directly and use the coding skill when the primary deliverable is a code change.
---

<!-- SPDX-License-Identifier: AGPL-3.0-only -->

# Delegate work efficiently

## Weigh the costs and benefits

Minimize token use while meeting the quality requirements. First consider handling the work directly, using a targeted tool, or using a deterministic evaluation. Divide work into independently verifiable deliverables. Keep closely related work together.

Before delegating, weigh the benefits against the cost of briefing, research, coordination, review, integration, and rework. Handle the work directly when the benefit is unclear. One subagent can keep extensive research out of the main context. Evaluate the savings of parallel work each time and leave unused agent slots free. Track token use, monetary cost, and elapsed time separately. Report measured values and ground any estimates in evidence.

## Assignment and context

Start subagents with a fresh context. In Codex, explicitly pass `fork_turns="none"`. In other environments, verify how the tool handles context. If you cannot start a subagent with isolated context, do the work yourself. The environment determines system instructions and available tools. Agent contexts can still share access to files and tools.

Include only the following in each assignment.

- The objective and a verifiable completion criterion.
- Ownership, scope boundaries, and relevant user or project requirements.
- Required inputs, precise source locations, and established facts with their verification dates.
- The expected result and appropriate checks.

Share relevant findings so the subagent can build on them. The subagent may look up missing context as needed and reports unclear ownership, significant decisions, and scope changes to the lead agent. Give subagents only the subject-specific rules they need.

## Coordination

Only the lead agent starts additional agents. Tell every subagent explicitly, “Complete this assignment and report to the lead agent. Do not start any agents. You may suggest a specific task to delegate and explain the benefit. The lead agent decides whether to assign it and handles the assignment.” The lead agent still makes the assignment if it approves the suggestion.

When the environment allows it, select a model and reasoning effort from the options available for the task. Factor in the cost of rework. Use the session model when there is insufficient evidence to prefer an alternative. Select options at runtime and leave the environment configuration as-is.

Start independent assignments in parallel. Start dependent work when its prerequisites are ready. Work on other necessary tasks in the meantime and limit status polling. Send corrections to the original agent and start independent work in a fresh context. Combine or rescope work when context problems recur. If the same error recurs, change the context, scope, or model, or handle the task directly.

For longer tasks, briefly record the assignment, status, owner, result location, and dependencies in the existing workspace. After an interruption, check the actual state before reassigning work. Keep coordination records lightweight and temporary.

## Results and acceptance

Report the status (complete, partial, missing context, or blocked), result or artifact, evidence and checks, uncertainties, and blockers. Deliver lengthy results as accessible artifacts with a brief summary and precise references so the original evidence remains available. Include the evidence needed to assess the result and omit reasoning transcripts.

The lead agent verifies each result against its completion criterion. Bring in an independent reviewer when risk, uncertainty, or an explicit instruction calls for one. Give the reviewer the requirements, material, and verification evidence, and let them reach their own conclusion. Leave unverified or blocked items open. Keep delegated work within the original scope and permissions. The lead agent handles user questions and assembles the final result.

## Research and documentation

Assign distinct questions or deliverables to avoid duplicating source research. Share the intended audience, terminology, output format, and source requirements. Distinguish supported claims, inferences, and open questions, and record source dates and precise references. When combining results, check for contradictions, evidence gaps, duplication, and inconsistent style.

Coordinate writes to shared documents, spreadsheets, and external systems. Changes can conflict across agent contexts. Draft independent sections separately and assign a clear owner to combine them.

For example, agents can review three independent sets of sources separately. Weighing the findings and writing a unified recommendation should stay with one owner.

## Mixed tasks

Choose the skill for the intended deliverable. Use `delegate-coding-efficiently` for code changes and `delegate-work-efficiently` for research and documentation. Treat code used solely to produce a document as part of the documentation task. Load only the rules the assignment needs. Each skill works on its own.
