# Context Delivery in Claude Code: CLAUDE.md, Skills, Subagents, and MCP Servers

Claude Code has four mechanisms for extending what Claude knows and can do. They serve different purposes, but their capabilities overlap enough that choosing between them requires understanding the ergonomic differences. This guide covers when each mechanism is the right tool, where they compose, and where the auto-invocation reliability problem affects your choice.

## The four mechanisms

**CLAUDE.md** is a markdown file loaded into context at the start of every session. Whatever you put in it is available on every turn without Claude needing to decide to retrieve it.

**Skills** are SKILL.md files (with optional supporting files) that Claude can load on demand or that you invoke via `/skill-name`. By default, skills run in your main conversation context. With `context: fork`, they run in an isolated subagent context.

**Subagents** are markdown files in `.claude/agents/` that run in their own context window with a custom system prompt, scoped tool access, and optional persistent memory. They return a summary to your main conversation when finished.

**MCP servers** are external processes that expose tools, resources, and prompts to Claude via the Model Context Protocol. They run outside Claude's context entirely and communicate through structured tool calls.

## Where the mechanisms differ

### Context isolation

**CLAUDE.md** content is always in context. No isolation.

**Skills run in your main conversation by default.** With `context: fork`, they run in an isolated subagent context but lose access to conversation history.

**Subagents always run in a separate context window.** Only the final summary returns.

**MCP servers run outside Claude's context entirely.** Tool definitions are deferred by default via Tool Search. Tool results enter context, but internal state stays external.

### Invocation reliability

**None of the auto-invocation mechanisms are reliable for knowledge retrieval.** Vercel's Next.js agent evals (January 2026) found that skills with default auto-invocation produced zero improvement over no documentation, with the agent failing to invoke in 56% of cases. An 8KB compressed docs index embedded in AGENTS.md achieved 100%.

The underlying pattern: any approach requiring the agent to decide "should I look this up?" introduces a decision point that fails silently. Passive context (always loaded) currently outperforms on-demand retrieval for reference knowledge.

### Persistent memory

**Subagents** can accumulate knowledge across sessions via the `memory` field. **MCP servers** can maintain their own state (more flexible but requires building and hosting a server). **Skills and CLAUDE.md** are static unless manually updated.

### System prompt control

**Subagents** receive only their own markdown as a system prompt (full replacement). **Skills** layer on top of Claude's default behavior. **CLAUDE.md** augments the default. **MCP servers** have no system prompt control.

### Deterministic execution

**MCP servers** provide truly deterministic execution. **Hooks** provide deterministic execution at lifecycle boundaries. **Skills and subagents** contain instructions that Claude interprets (may follow imprecisely or skip steps).

### Composability

**Skills** can be preloaded into subagents via the `skills` field. **MCP servers** can be scoped to subagents via the `mcpServers` field. **Subagents** cannot spawn other subagents. **CLAUDE.md** composes with everything.

## Decision guide

**Consider CLAUDE.md first** for domain knowledge the model lacks, when content can be compressed to fit always-loaded context.

**Use a skill** for task-specific workflows benefiting from `/slash-command` invocation, conversational iteration, or progressive disclosure of large content.

**Use a subagent** for tasks producing verbose output, requiring persistent memory, strict tool restrictions, different model routing, or complete system prompt control.

**Use a custom MCP server** for deterministic execution, large knowledge bases, cross-session state you control, or organizational governance.

**Combine mechanisms** for the strongest results: CLAUDE.md for compressed indexes, MCP for validation, subagents for isolation with memory, skills as reusable knowledge packages.

## Summary table

| Dimension | CLAUDE.md | Skill (default) | Skill (`context: fork`) | Subagent | Custom MCP server |
|---|---|---|---|---|---|
| Context isolation | No | No | Yes | Yes | Yes (external) |
| Auto-invocation | N/A (always present) | Unreliable | Same | Unreliable | Unreliable |
| Explicit invocation | N/A | `/skill-name` | `/skill-name` | `@agent-name` | Ask or @-mention |
| Interactive iteration | Yes | Yes | No | No | No |
| Persistent memory | Manual | No | No | Yes (built-in) | Yes (you build it) |
| System prompt control | Augments | Augments | Inherits agent type | Full replacement | None |
| Deterministic execution | No | No | No | No | Yes |
| Org governance | Managed settings | Managed settings | Managed settings | Managed settings | managed-mcp.json |
| Setup complexity | Edit a file | Single SKILL.md | Single SKILL.md | `.claude/agents/` file | Build a server |
| Composable with agents | Auto-loaded | `skills` field | N/A | Can preload skills | `mcpServers` field |

## What doesn't matter for the decision (skills vs. subagents)

File format, scope options, hook support, tool restrictions, MCP server access, plugin distribution, model selection, and effort level are functionally equivalent between skills and subagents.
