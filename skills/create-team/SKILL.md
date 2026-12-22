---
name: create-team
description: Spawns a team of named agents for a task, within the agent spawn cap. Use when the user says "create a team".
argument-hint: [agent descriptions and task]
---

# Create Team Skill

Spawn each teammate with the `Agent` tool, giving it a `name` and, where one fits, a `subagent_type`. There is no separate step that creates the team, and Claude Code names the team itself.

Named agents become teammates only when `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` is set. Without it they run as ordinary subagents, which you can still message by name; tell the user which of the two they got.

Agents run in the background. Wait for their results before you report on the task.

Use `$ARGUMENTS` to determine the agent configuration. If the user hasn't provided enough detail, ask for:
1. Agent roles/names and their responsibilities
2. The task the team should work on

**Team size cap**: every teammate is a spawned agent and counts toward the delegation policy of at most **2 agents per session without explicit approval**. Before creating a team of more than 2 agents (or a team of any size when agents were already spawned this session), list the proposed roster with one line per role and wait for the user's explicit approval. Do not create the team or spawn teammates until it is given. When the `limit-agent-spawns` hook is installed it enforces this cap and its denial message tells you how the user can raise it.
