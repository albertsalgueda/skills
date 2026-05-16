# Install the Krea MCP

The four Krea skills (`krea-ai`, `krea-archviz`, `krea-marketing`, `krea-build`) all generate output through the **Krea public-API MCP server**. The skills assume the MCP is already registered with your agent. If it isn't, the `mcp__krea-public-api__*` tools won't be available and nothing in the skills will work.

This is a one-minute setup: get a key, register the MCP with your client, run the probe.

> Disambiguation: there are **two** Krea-branded MCP servers in the wild.
> - `https://api.krea.ai/mcp` — the **public-API MCP** (`krea-public-api`). Image/video generation, model catalog. **This is the one the skills need.**
> - `https://docs.krea.ai/mcp` — Mintlify's **docs search MCP**. Useful for reading the Krea docs, but does not expose generation tools. Do not install this by mistake.

## 1. Get an API key

1. Go to <https://www.krea.ai/settings/api-keys>.
2. Create a key.
3. Export it in your shell (and add it to your shell rc so future sessions inherit it):

   ```bash
   export KREA_API_KEY="krea_..."
   ```

The MCP uses `Authorization: Bearer ${KREA_API_KEY}`. The same key works for the standalone Python scripts in `krea-ai/scripts/`.

## 2. Register the MCP with your client

Pick the section for your agent. Endpoint is the same everywhere: `https://api.krea.ai/mcp`, transport is **streamable HTTP**, server name is `krea-public-api`.

### Codex CLI

```bash
codex mcp add krea-public-api \
  --url https://api.krea.ai/mcp \
  --bearer-token-env-var KREA_API_KEY
```

Verify with `codex mcp list` — the entry should show `enabled` with auth `Bearer token`.

> Known issue: `codex 0.128.0` registers the MCP successfully but may fail to invoke its tools at runtime (bearer-token threading bug). The MCP endpoint itself is fine — verified via curl below. Track the upstream Codex fix; in the meantime drive generation from Claude Code or OpenClaw.

### Claude Code / Claude Desktop

Add to `~/.config/claude-code/mcp.json` (Claude Code) or `claude_desktop_config.json` (Claude Desktop):

```jsonc
{
  "mcpServers": {
    "krea-public-api": {
      "url": "https://api.krea.ai/mcp",
      "headers": { "Authorization": "Bearer ${KREA_API_KEY}" }
    }
  }
}
```

Restart the app. Tools should appear as `mcp__krea-public-api__list_models`, `mcp__krea-public-api__generate_image`, etc.

### Cursor

Add to `~/.cursor/mcp.json`:

```jsonc
{
  "mcpServers": {
    "krea-public-api": {
      "url": "https://api.krea.ai/mcp",
      "headers": { "Authorization": "Bearer ${KREA_API_KEY}" }
    }
  }
}
```

Restart Cursor.

### Cline

In Cline's MCP settings UI, add a new HTTP server:

- Name: `krea-public-api`
- URL: `https://api.krea.ai/mcp`
- Header: `Authorization: Bearer ${KREA_API_KEY}`

### Windsurf

Add to `~/.codeium/windsurf/mcp_config.json`:

```jsonc
{
  "mcpServers": {
    "krea-public-api": {
      "url": "https://api.krea.ai/mcp",
      "headers": { "Authorization": "Bearer ${KREA_API_KEY}" }
    }
  }
}
```

### OpenClaw

```bash
openclaw mcp add krea-public-api \
  --url https://api.krea.ai/mcp \
  --header "Authorization: Bearer ${KREA_API_KEY}"
```

### Other clients

Any MCP client that supports streamable HTTP works. Point it at `https://api.krea.ai/mcp` with header `Authorization: Bearer <key>`. Consult your agent's MCP registration docs for exact syntax.

## 3. Verify

From any shell where `KREA_API_KEY` is set:

```bash
curl -sS -X POST https://api.krea.ai/mcp \
  -H "Authorization: Bearer $KREA_API_KEY" \
  -H "Content-Type: application/json" \
  -H "Accept: application/json, text/event-stream" \
  -H "MCP-Protocol-Version: 2025-11-25" \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"verify","version":"1.0"}}}'
```

Expect a response whose `result.serverInfo.name` is `"krea-public-api"`. If you get a 401, the key is missing or wrong. If you get a 404, you hit the wrong URL — the endpoint is exactly `https://api.krea.ai/mcp` with no `/v1` prefix and no trailing slash variants.

Then, from inside your agent, confirm these tools are visible:

- `mcp__krea-public-api__list_models`
- `mcp__krea-public-api__get_model_schema`
- `mcp__krea-public-api__generate_image`
- `mcp__krea-public-api__generate_video`
- `mcp__krea-public-api__enhance_image`
- `mcp__krea-public-api__get_job`
- `mcp__krea-public-api__upload_asset`

Once all seven are available, the Krea skills are unblocked.

## Troubleshooting

- **`401 Unauthorized`** — `KREA_API_KEY` is unset, expired, or revoked. Re-issue at <https://www.krea.ai/settings/api-keys>.
- **`404 Not Found`** — wrong URL. The endpoint is exactly `https://api.krea.ai/mcp`.
- **Tools missing inside the agent** — the agent process was started **before** the MCP registration. Fully restart the agent / IDE.
- **You installed the wrong MCP** — if `list_models` is missing but you see `search_krea` or `query_docs_filesystem_krea`, you have the docs MCP (`docs.krea.ai/mcp`). Remove it and install the public-API one above.

## Skill autoload (Codex)

`codex skill install` / `codex skill add` do not exist as of Codex 0.128.0. There is no documented Codex mechanism for loading external `SKILL.md` files, so Codex gets MCP access but not the routing playbooks or prompt rules. If you want the playbooks inside a Codex session, copy the relevant sections from `krea-ai/SKILL.md` into your project's `AGENTS.md`. For Claude Code, Cursor, OpenClaw, etc., follow the install commands in the main [README](./README.md#install) — those load the full skills automatically.
