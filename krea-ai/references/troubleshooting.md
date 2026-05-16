# Troubleshooting

## MCP tool missing

```
ToolError: mcp__krea-public-api__... is not available
```

The Krea public-API MCP server isn't installed. Point the user to [`../../INSTALL_MCP.md`](../../INSTALL_MCP.md) at the repo root — one-minute setup (key from <https://www.krea.ai/settings/api-keys>, one register-command per client). Pause until they confirm the tools are visible. Don't fall back to the REST API directly from this skill — that's what `scripts/` is for, and only for batch pipelines or LoRA training.

If the user has `search_krea` / `query_docs_filesystem_krea` but not `list_models`, they installed `docs.krea.ai/mcp` (Mintlify docs search) by mistake instead of `api.krea.ai/mcp` (the public-API MCP). Have them remove the docs one and install the public-API one.

## Authentication

The MCP server uses `Authorization: Bearer ${KREA_API_KEY}` against `https://api.krea.ai/mcp`. The client config handles this — the agent doesn't pass auth per-call. If you see an explicit auth error from a tool call:

- `401 Unauthorized` → key missing, expired, or revoked. Have the user re-issue at <https://www.krea.ai/settings/api-keys> and update their MCP config.
- `403 Forbidden` → key valid but lacks permission for that model/operation.

Don't try to work around auth errors — surface them.

## Validation errors

- **`Missing required params: prompt`** — the model needs a prompt; ask the user.
- **`Invalid values: aspectRatio=...`** — call `get_model_schema(model=<id>)` to see allowed values; pick one.
- **`Unknown params: <name>`** — the schema doesn't accept that field. Don't guess what the right name is; run `get_model_schema` first.

## Job lifecycle errors

When polling `get_job(jobId=...)`:

- **`status: "failed"`** — server-side failure. The `result` field often has the reason. Common causes:
  - Content moderation (`nsfw`, `ip_detected`) — rephrase
  - Internal model error — retry once; if it fails again, switch model
  - Bad reference image (corrupted, unreadable) — re-upload
- **`status: "cancelled"`** — user or system aborted. Don't auto-retry.
- **`status: "queued"` for >5 minutes** — system capacity issue. Don't resubmit silently; ask the user whether to wait or cancel.

## Cost / quota

- **HTTP 402 "Insufficient credits"** — top up at https://krea.ai/settings/billing.
- **HTTP 402 "Plan required"** — the model is on a higher tier. Surface the upgrade link without judgment.
- **HTTP 429 "Too many requests"** — concurrent job limit. Back off for 10–30s and retry. The MCP retries internally; the agent should not loop on this manually.

## Polling / network

- **Network error on `get_job`** — retry up to 3× with backoff (5s, 15s, 45s). If still failing, surface to user.
- **Timeout exceeded on sync call** — for video, this just means it's still rendering. Switch to async + poll (see `async-polling.md`).

## Quality issues

If you `Read` the output with vision and the result doesn't match the brief:

- **Reference was ignored** (asked for image-to-image, got generic text-to-image) — the reference may be too small; try ≥ 1024px on the long side.
- **Wrong subject** — prompt may be ambiguous. Refine with more specificity.
- **Missing details / generic** — the user probably wants a higher-fidelity model. Suggest one quietly: "want me to try with a higher-quality model?"
- **Garbled text** — model not strong at typography. Switch to an image archetype that explicitly handles text (see `model-catalog.md`).
- **Wrong style** — describe the style more concretely (medium, era, palette, reference).

Don't pretend a bad output is fine. Saying "here it is" when the result is clearly off is worse than saying "this didn't land — retry?"

## Local file issues

- **`upload_asset` fails with file too large** — files >50 MB often reject. Re-encode at lower bitrate / dimensions.
- **MIME type rejected** — use exact strings (`image/jpeg` not `image/jpg`; `audio/mpeg` not `audio/mp3`).
- **Base64 encoding wrong** — `fileData` must be the raw base64 string, no data-URL prefix unless the schema specifies. When in doubt, send just the base64 payload.
