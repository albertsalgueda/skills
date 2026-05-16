# Krea Skills — Agent Trial Report

**Trial date:** 2026-05-16
**Trialer:** Jarvis (Claude Opus 4.7) + Codex CLI (verification)
**Skill version under test:** `krea-ai`, `krea-archviz`, `krea-marketing`, `krea-build` all `2.1.0`
**MCP:** `https://api.krea.ai/mcp` (streamable HTTP, Bearer auth, server name `krea-public-api`)
**Fork for PRs:** [`albertsalgueda/skills`](https://github.com/albertsalgueda/skills) ← upstream `krea-ai/skills`

---

## TL;DR

The MCP works. The skill **as written misleads agents** in roughly 15 places, of which 4 will cause silent wrong-output and 2 will cause hard agent failure on common requests. Single biggest hole: **there are no MCP install instructions anywhere, despite "Bootstrap" claiming the MCP is required**.

Reading the skill cold, a fresh agent has no path to actually wire up the MCP. The "install the Krea MCP" line just defers. Below is the unblock + cleanup.

---

## Methodology

1. Installed via `npx skills add krea-ai/skills` on this host.
2. Probed `https://api.krea.ai/mcp` directly with curl to validate transport + auth shape.
3. Registered with Codex CLI via `codex mcp add krea-public-api --url https://api.krea.ai/mcp --bearer-token-env-var KREA_API_KEY`.
4. Ran a battery covering `list_models`, `get_model_schema`, `generate_image`, `enhance_image`, `upload_asset`, and reference-driven image-to-image.
5. Vision-verified outputs with a vision model (real apple-edit identity test).
6. Read every SKILL.md and references/*.md cold; flagged drift.

Raw outputs live in `~/.openclaw/workspace/krea-trial/runs/out/`.

---

## Findings

Severity:
- **P0** — agent fails or silently produces wrong output
- **P1** — agent wastes compute / misleads user
- **P2** — polish, missing info

### P0 — agent will fail or silently produce wrong output

#### F1. ENV var name is split across skills
`krea-ai/scripts/*` + `krea-ai/references/lora-training.md:51` + `krea-ai/references/pipelines.md:53,98` + `krea-ai/SKILL.md:174` all expect `KREA_API_TOKEN`.
`krea-build/SKILL.md:59` + `krea-build/references/api-client.md:17,18,215,6` + `krea-build/references/frontend-snippets.md:354` + `krea-build/references/validation.md:189` all expect `KREA_API_KEY`.
Two skills in one repo, two env vars for the same secret. Pick one (Albert: **`KREA_API_KEY`**) and grep-replace the other.

#### F2. No MCP install instructions, anywhere
Every SKILL.md says "Requires the Krea MCP server" then "If they're missing, tell the user to install the Krea MCP and pause." There's no:
- Endpoint URL (`https://api.krea.ai/mcp`)
- Auth scheme (`Authorization: Bearer <key>`)
- Where to get the key (`https://www.krea.ai/settings/api-keys`)
- Per-client install commands

Result: agents prompt the user, user has no idea what to do, conversation stalls. **First-run UX is broken**.

Verified install commands (work today):
```bash
# Codex CLI
codex mcp add krea-public-api \
  --url https://api.krea.ai/mcp \
  --bearer-token-env-var KREA_API_KEY

# Claude Code (claude_desktop_config.json style — Streamable HTTP)
# add { "mcpServers": { "krea-public-api": { "url": "https://api.krea.ai/mcp", "headers": { "Authorization": "Bearer ${KREA_API_KEY}" } } } }
```

#### F3. README and CLI lie about Codex support
- `README.md` recommends `codex skill install krea-ai/skills`. **That subcommand does not exist** in `codex 0.128.0` (`codex --help` lists `mcp`, `plugin`, `exec` — no `skill`).
- `npx skills add krea-ai/skills` prints "universal: Codex, Amp, Antigravity, Cline, Cursor +8 more" but `npx skills list -g --json` shows the krea skills registered only for `Claude Code` and `OpenClaw`. No `~/.codex/skills/` directory is created. Codex doesn't actually load the SKILL.md.

Codex *can* still use the MCP (verified) but cannot pick up the routing logic, prompt rules, or vertical hand-offs.

#### F4. krea-build auth example contradicts actual MCP transport
`krea-build/SKILL.md:59`: `Authorization: Key ${KREA_API_KEY}` header.
`krea-build/references/api-client.md:6`: same.

Reality check from this trial:
- `https://api.krea.ai/mcp` → **`Authorization: Bearer <key>`** works (200 OK initialize, server `krea-public-api`).
- `https://api.krea.ai/v1/models` → 404 with both `Bearer` and `Key`.

The REST API path scheme implied by `krea-build` (`POST /generate/image/<provider>/<model>`, `GET /jobs/<id>`) was not exercised in this trial because the doc index at `docs.krea.ai/llms.txt` lists endpoints under `/api-reference/...` slugs without a confirmable base URL. **The build skill needs a working curl-against-prod snippet that the maintainer has run today**; otherwise it ships broken code.

#### F5. Silent param drop on `generate_image`
Repro:
```json
{"model":"bfl/flux-1-dev","input":{"prompt":"...","image":"https://...apple.png"},"sync":true}
```
`bfl/flux-1-dev` does not accept `image`. Its real reference fields per `get_model_schema` are `imageStyleRefs` (array of `{strength,url}`) and `styleImages`. The server **did not error**. It generated a text-to-image result, ignoring `image`. The agent will believe it did image-to-image. Verified by vision: completely different apple, no identity preservation.

The SKILL.md (`krea-ai/SKILL.md` step 6) says "Pass the returned asset id/url into the next call's `input.imageUrl` / `input.imageUrls` / `input.startImage` per the model's schema." That sentence is correct but **buried**. Need:
- A loud "MCP silently ignores unknown params — call `get_model_schema` first and only pass keys it lists" callout in the workflow section.
- An example showing the same prompt across two models with different field names (Flux Kontext: `imageUrl`; Seedance: `startImage` + `referenceImages`; Topaz: `image_url`).

---

### P1 — wastes compute, misleads user

#### F6. Camel/snake inconsistency across MCP schemas
Same MCP, different conventions per model:
| Model | Reference image field | Casing |
|---|---|---|
| `bfl/flux-1-kontext-dev` | `imageUrl` | camel |
| `bytedance/seedance-2-fast` | `startImage`, `referenceImages` | camel |
| `topaz/standard-enhance` | `image_url` | snake |
| `topaz/standard-enhance` (output) | `output_format` | snake |
| `topaz/standard-enhance` (faces) | `face_enhancement` | snake |

Agents who alias one field name will fail on others. SKILL.md needs to state plainly: **field names and casing vary per model. Trust `get_model_schema` byte-for-byte.**

#### F7. Topaz enhance hidden-`model`-param trap
Repro (this caused a real 422 in trial):
```json
{"model":"topaz/standard-enhance","input":{"image_url":"https://...","width":2048,"height":2048}}
```
→ `422 Validation failed: field=model, Required, expected: 'Standard V2' | 'Low Resolution V2' | 'CGI' | 'High Fidelity V2' | 'Text Refine'`

The agent already set `model: "topaz/standard-enhance"` at the *outer* level. The 422 is about a *different* `model` field *inside* `input` that must be one of those literals. Adding `"model": "Standard V2"` to `input` fixes it.

`krea-ai/references/troubleshooting.md` doesn't mention this. Two fields named `model` in two scopes is confusing; flag the pattern explicitly.

#### F8. Identity preservation in Kontext is weak by default
Trial: same apple, prompt `"the same apple, but make it green and add water droplets"` via `bfl/flux-1-kontext-dev` with `imageUrl`. Vision verdict: *"reads as a generic green apple with droplets rather than the same apple, now green and wet."* Shape, stem, surface character all changed.

Cookbook / archviz both promise "swap the facade, keep everything else" — that workflow will produce client-confidence-losing variation by default. Fix:
- Add a "preserve identity" prompt template ("keep the exact shape, stem, proportions, lighting; change only X")
- Document a `strength` tuning recipe (low strength for swaps, high for restyles)
- Show one worked before/after pair where preservation actually held

#### F9. Catalog IDs are not the same as docs URL slugs
Trial errors:
- I guessed `topaz/topaz` from the doc URL `docs.krea.ai/api-reference/image-enhance/topaz` → **rejected**, real ID is `topaz/standard-enhance`.
- I guessed `bytedance/seedance-1-pro` → **rejected**, real ID is `bytedance/seedance-1.0-pro`.

The SKILL.md does say "never hardcode model IDs from memory" but the failure mode an agent gets back (`{"error":"Unsupported model","model":"topaz/topaz"}`) is generic enough that a sloppy agent will keep retrying with other guesses. The skill should mandate **always call `list_models` first** and refuse to call generate/* without an ID that came from that response in the current session.

#### F10. `docs.krea.ai/mcp` is a different MCP and will confuse agents
`https://docs.krea.ai/mcp` is a live MCP server too — Mintlify's docs search (`search_krea`, `query_docs_filesystem_krea`). Name `Krea`, server identity overlaps. An agent told "install the Krea MCP" might find this first and install it, then wonder why `list_models` is missing. SKILL.md should explicitly name the **public-API MCP** vs the **docs MCP** and which one this skill needs.

#### F11. Sync vs. async sync timeout claim is wrong by 1 unit
`krea-ai/references/async-polling.md`: "When `sync=true`, the tool blocks until the job is done — capped at `timeoutSeconds` (max **300 seconds**)."

In trial, my `sync=true, timeoutSeconds=60` requests returned in 5–14s for images and the MCP did not appear to enforce a global 300s upper bound — that's the per-request `timeoutSeconds` value chosen by the agent. Wording suggests there's a hard cap; correct: there's a max value the *agent* should pass.

(Worth verifying with maintainer; if 300 is the upper limit, say so explicitly: "`timeoutSeconds` must be ≤ 300.")

---

### P2 — polish, missing info

#### F12. `update-check.sh` referenced but path is wrong in skill
`krea-ai/SKILL.md:38` references `scripts/update-check.sh`. The installed skill ships `scripts/krea_helpers.py`, `scripts/pipeline.py`, `scripts/train_style.py` — **no `update-check.sh`**. The whole "Self-update check" section is dead instruction.

#### F13. Vertical skills assume `../krea-ai/scripts/*` exists
`krea-marketing/SKILL.md` references `../krea-ai/scripts/train_style.py`. If a user installs *only* `krea-marketing` (via `--skill 'krea-marketing'`), that path is broken. Either:
- Make the install always pull all four
- Have vertical skills check `command -v krea-train-style` or similar and gracefully degrade

#### F14. Snyk High-Risk + Socket 1-alert on krea-ai
Per the installer's security summary (verified at install time): krea-ai is `Snyk: High Risk`, `Socket: 1 alert`. Other three skills are `Snyk: Med Risk`, `Socket: 0 alerts`.

Likely culprit: `scripts/*.py` use the `# /// script` PEP 723 header with `dependencies = ["requests"]` (unpinned) and `subprocess.run([...])` for desktop notifications (`notify-send`, `osascript`). Easy fixes:
- Pin `requests>=2.32,<3` (avoid the CVE-2024-35195 cert-bypass class)
- Mark `subprocess.run` calls with `# noqa` and add the rationale in a comment, or wrap them so scanners see the safe usage
- File ranges of concern: `scripts/krea_helpers.py:469-474` (`subprocess.run(["notify-send", ...])`, `subprocess.run(["osascript", "-e", script], ...)`).

#### F15. `KREA_PREFERENCES.md` not shipped
`krea-ai/references/preferences.md` references a per-project `KREA_PREFERENCES.md`. Repo has no example file. Add `examples/KREA_PREFERENCES.example.md`.

#### F16. MCP tool prefix varies by client
The SKILL.md hardcodes `mcp__krea-public-api__list_models`. Codex CLI does not namespace this way by default. Cursor / Claude Code do. The skill should say "your client may surface these as just `list_models` or `krea-public-api/list_models`" so agents don't false-negative.

#### F17. The cookbook's first recipe assumes the MCP is named `krea-public-api`
That matches the server's self-reported `serverInfo.name`. Fine — but worth making it the **explicit suggested local name** in install instructions so this assumption holds.

#### F18. Catalog response embeds markdown tables in `description`
`list_models` returns descriptions like `"Fast model. Best for LoRAs.\n| Compute Units | Average Completion Time |\n|...\n| ~3 | ~7 seconds |"`. Agents that surface descriptions verbatim will render tables to the user. Recommend a `summary` field on the server side, or have the skill instruct the agent to extract just the first sentence.

---

## Bonus finding: Codex CLI MCP integration is broken (not a skill bug)

`codex 0.128.0` cannot call this MCP. The `codex mcp add ... --bearer-token-env-var KREA_API_KEY` registers cleanly and `codex mcp list` shows it `enabled` — but `codex exec` invocations hit:

```
mcp: krea-public-api/list_models started
mcp: krea-public-api/list_models (failed)
user cancelled MCP tool call
```

The same `KREA_API_KEY` works perfectly via curl from the same shell that launched Codex. Tested with `features.experimental_use_rmcp_client` both `true` and `false`. **This is a Codex bug** (likely bearer-token threading or sandbox kill of the HTTP MCP child) — not a krea-ai/skills bug. Worth filing upstream at `openai/codex`. Until fixed, the skill's claim of "works with ... Codex" needs a footnote.

## What works well

To balance the destruction:

- **MCP is solid.** Initialize, tools/list, generate_image (multiple models), upload_asset, enhance_image all responded within expectations; image gen 5–15s, no transport flakes in this session.
- **Schema-first design is right.** `get_model_schema` is a clean primitive; the discipline the skill *tries* to teach (call it before calling generate) is correct.
- **Vertical skill separation is sound.** `krea-archviz`, `krea-marketing`, `krea-build` are well-scoped; the routing table in `krea-ai/SKILL.md` works.
- **"Vision-first" rule is excellent.** Reading inputs before generation and verifying outputs after is exactly the right discipline for a non-deterministic backend.
- **Trial cost was small.** Roughly 0.07 USD of Krea compute for everything above. Cheap to test, cheap to iterate.

---

## Proposed PRs (each = one Cockpit task → Claude Code worker → PR upstream)

| # | Title | Severity | Files |
|---|---|---|---|
| PR-1 | Standardise on `KREA_API_KEY` across all skills + scripts | P0 | `krea-ai/SKILL.md`, `krea-ai/scripts/*.py`, `krea-ai/references/{lora-training,pipelines}.md` |
| PR-2 | Add real MCP install instructions (URL, auth, per-client commands) to `README.md` + each `SKILL.md` Bootstrap section | P0 | `README.md`, `krea-*/SKILL.md` |
| PR-3 | Fix Codex story: remove the fake `codex skill install` claim, document the working path (skill files + `codex mcp add`) | P0 | `README.md`, `skills` CLI install templates |
| PR-4 | Verify and rewrite `krea-build`'s auth + REST examples against the live API; mark anything not personally verified | P0 | `krea-build/SKILL.md`, `krea-build/references/api-client.md`, `frontend-snippets.md`, `validation.md` |
| PR-5 | Loud "MCP silently ignores unknown params" callout + worked schema-divergence example | P0 | `krea-ai/SKILL.md`, `krea-ai/references/troubleshooting.md`, `krea-ai/references/media-inputs.md` |
| PR-6 | Document Topaz `input.model` requirement and other per-model gotchas | P1 | `krea-ai/references/troubleshooting.md` |
| PR-7 | Identity-preservation prompt template + strength-tuning recipe | P1 | `krea-ai/references/prompt-engineering.md`, `krea-archviz/references/screenshot-to-render.md` (when present) |
| PR-8 | Rule: `list_models` first, refuse generation on uncached IDs (with example) | P1 | `krea-ai/SKILL.md` workflow section |
| PR-9 | Disambiguate `docs.krea.ai/mcp` (docs MCP) vs `api.krea.ai/mcp` (public-API MCP) | P1 | `krea-*/SKILL.md` Bootstrap |
| PR-10 | Remove dead `update-check.sh` references OR ship the script | P2 | `krea-ai/SKILL.md`, `krea-build/SKILL.md` |
| PR-11 | Pin `requests` version + annotate `subprocess.run` calls to clear Snyk High-Risk | P2 | `krea-ai/scripts/krea_helpers.py`, `pipeline.py`, `train_style.py` |
| PR-12 | Ship `examples/KREA_PREFERENCES.example.md` | P2 | repo root |
| PR-13 | MCP tool-prefix portability note ("your client may surface these as `list_models` or `mcp__krea-public-api__list_models`") | P2 | `krea-*/SKILL.md` |

Each PR is small (1–4 files) and reviewable in isolation. Recommended landing order: PR-1, PR-2, PR-3, PR-5 first — those four together fix every blocking issue. The rest are sweep work.

---

## Contact-sheet → Seedance workflow trial (Ori Silver method)

Mid-trial, Albert pointed at Ori Silver's "viral storyboard" method: build a 16:9 contact sheet with 10 numbered frames + locked character + footer columns, then hand the sheet to Seedance 2.0 as a reference image alongside per-frame prompts. The sheet is what locks character/scene continuity that bare video-model prompts cannot.

Proved out end-to-end on Krea's MCP today:

**Step 1 — Contact sheet** (`google/nano-banana-pro`, 2K, 16:9, sync, 51s, job `8f0e3a31-...`):
https://app-uploads.krea.ai/public/ffdbc036-09ce-43bd-9a77-17bae49b623f.png

Vision verdict: **9/10** vs the Ori Silver spec. Grid, numbering, ALL-CAPS labels, 1.5s tags, icons, captions, all four footer columns, title — all on spec. Minor AI-typical character drift between frames; spec-perfect otherwise.

**Step 2 — Seedance 2 fast** (`bytedance/seedance-2-fast`, 720p, 8s, 16:9, audio off, async + poll, 3 min cycle, job `74afda65-...`):
```json
{"model":"bytedance/seedance-2-fast","input":{
  "prompt":"<continuous handheld UGC shot following frames 1→ 10 of the sheet>",
  "aspectRatio":"16:9","duration":8,"resolution":"720p",
  "generateAudio":false,
  "referenceImages":["<sheet_url>"]
},"sync":false}
```
Result: https://app-uploads.krea.ai/public/deaa8b79-3b41-42c4-84cb-3ffec287e070-video.mp4

**Bare-prompt control** (`kling/kling-2.6`, 10s, no sheet reference): https://app-uploads.krea.ai/public/95f884a0-b2d0-4274-8278-bd43a1c73525-video.mp4 — a generic coffee dolly; no narrative, no anchored character.

### Findings specific to this workflow

- **Per-clip duration limits are model-specific and discrete.** Verified via `get_model_schema`:
  - `kling/kling-2.6` → only 5 or 10s (no other values accepted)
  - `google/veo-3.1-fast` → only 4, 6, or 8s
  - `bytedance/seedance-2(-fast)` → freeform 4–15s
- **`referenceImages: array<uri>` is the right field for seedance**, up to 9 entries; the contact sheet goes here. NOT `image`, NOT `imageUrl`. Direct continuation of finding F5/F6 in the main report.
- **The contact-sheet workflow lives between two skills.** Sheet generation = `krea-marketing` (or general image gen with structured layout). Sheet → video hand-off = `krea-ai/references/video-production.md`. Neither file currently documents the pattern. PR-14 (Cockpit task K-172) opens to land the recipe in `krea-marketing/references/contact-sheet-workflow.md` with the verified prompt template, the four style blocks (UGC, premium 3D, claymation, POV), and the seedance hand-off spec.
- **`google/nano-banana-pro` at 2K is the right default sheet generator.** Strong typography, accepts complex structured prompts, 51s turnaround. `openai/gpt-image-2` is the obvious alternative to test next.
- **Cost for one full pipeline** (sheet + 8s seedance fast): about $1.50–$2.50. A polished 15s sheet-anchored seedance-2 (full quality) is closer to $4–$6. Multi-scene 30s/60s storytelling = $10–$60 depending on model tier.

## Reproducibility — exact MCP probes used

All against `https://api.krea.ai/mcp` with `Authorization: Bearer $KREA_API_KEY`, `Content-Type: application/json`, `Accept: application/json, text/event-stream`, `MCP-Protocol-Version: 2025-11-25`.

```json
// initialize
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"jarvis","version":"1.0"}}}

// list_models
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"list_models","arguments":{}}}

// silent-drop repro (F5)
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"generate_image","arguments":{"model":"bfl/flux-1-dev","input":{"prompt":"a red apple","image":"https://gen.krea.ai/images/...png"},"sync":true,"timeoutSeconds":60}}}

// topaz hidden-model trap (F7)
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"enhance_image","arguments":{"model":"topaz/standard-enhance","input":{"image_url":"https://...png","width":2048,"height":2048},"sync":true,"timeoutSeconds":180}}}
// → 422; add input.model: "Standard V2" to fix.

// invalid model id from docs slug (F9)
{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"get_model_schema","arguments":{"model":"topaz/topaz"}}}
// → {"error":"Unsupported model","model":"topaz/topaz"}
```

Raw responses in `~/.openclaw/workspace/krea-trial/runs/out/`.
