# Krea Skills — 2026-05-16 trial evidence

Run by Jarvis (Albert's assistant). Live trial of the `krea-ai/skills` install + Krea public-API MCP, against a real `KREA_API_KEY`.

## Read first

- [REPORT.md](./REPORT.md) — full findings (P0/P1/P2), reproductions, PR plan.

## Direct trial outputs

### Contact sheet (Ori Silver method)
- Generated with `google/nano-banana-pro` at 2K, 16:9, 51s sync.
- ![contact sheet](./contact_sheet.png)
- Vision verdict: 9/10 vs the Ori Silver spec (minor character drift between frames; structure perfect).

### Video — sheet-anchored (Seedance 2 fast)
- `bytedance/seedance-2-fast`, 8s @ 720p, 16:9, audio off, `referenceImages: [<sheet>]`, 3-minute async cycle.
- [`videos/seedance_with_sheet.mp4`](./videos/seedance_with_sheet.mp4)

### Video — bare prompt control (Kling 2.6)
- `kling/kling-2.6`, 10s @ 720p, 16:9, plain prompt, no reference. 5 min cycle.
- [`videos/kling_bare.mp4`](./videos/kling_bare.mp4)
- Used to show that without the contact-sheet reference, video models produce vibe shots, not narrative continuity.

## Raw MCP responses

- `runs/cat_models.json` — `list_models` full catalog response
- `runs/schema_flux.json` — `get_model_schema(bfl/flux-1-dev)` — used to find the silent-drop bug (passing `image` field that doesn't exist)
- `runs/sheet.json` — contact-sheet generation response
- `runs/kling_submit.json` — async submit response for the bare Kling clip
- `runs/seedance_submit.json` — async submit response for the sheet-anchored Seedance clip
- `runs/enhance_topaz.json` — successful Topaz enhance after fixing the hidden `input.model` requirement

## Replay

`trial.sh` is the exact battery I ran (12 MCP calls covering catalog, schemas, image archetypes, image-to-image, enhance, video, upload). Source `~/.config/krea/env` first, then run.

```bash
. ~/.config/krea/env
./trial.sh
```

## Open draft PRs (DO NOT MERGE — pending Albert's review)

- [krea-ai/skills#2](https://github.com/krea-ai/skills/pull/2) — silent-drop callout (PR-5)
- [krea-ai/skills#3](https://github.com/krea-ai/skills/pull/3) — `KREA_API_KEY` standardisation (PR-1)

## Direction confirmed by Albert

- **CLI default** (`github.com/krea-ai/cli`) for shell-capable agents (Codex, Claude Code, Cursor, OpenClaw).
- **MCP** for clients without shell (Claude Desktop, ChatGPT custom GPT, Gemini Gem).
- Skill bootstrap must preflight `{ CLI OR MCP } AND KREA_API_KEY`.
- Contact-sheet → Seedance workflow lives in `krea-marketing/references/contact-sheet-workflow.md`, promoted to workflow #1 in `krea-marketing/SKILL.md`, cross-linked from `krea-ai/SKILL.md` router and `krea-ai/references/cookbook.md`.

## Cockpit tasks

| Key | Title | Status |
|---|---|---|
| K-168 | PR-1: standardise on KREA_API_KEY | blocked (PR #3 draft) |
| K-169 | PR-3: fix Codex story | blocked (superseded by K-174) |
| K-170 | PR-2: MCP install docs | blocked (superseded by K-174) |
| K-171 | PR-5: silent-drop callout | blocked (PR #2 draft) |
| K-172 | PR-14: Ori Silver contact-sheet recipe | blocked (awaiting go) |
| K-173 | PR-15: skill bootstrap preflight | backlog |
| K-174 | PR-2 (rewrite): unified install (CLI + MCP) | backlog |
