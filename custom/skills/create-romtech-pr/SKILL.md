---
name: create-romtech-pr
description: Use when the user asks to create, open, raise, or update a pull request for the ROMTech project — the Azure DevOps repo ROMTechStaffApp — including repeat runs for a PBI whose PR may already exist ("create a PR", "open the PR for JI/PBI/18302", "PR this into dev", "make a draft PR"). ROMTech Azure DevOps only; never for GitHub or other projects. Triggers on: pull request, PR, draft PR, Azure DevOps, ROMTechStaffApp.
---

# Create ROMTech PR (Azure DevOps)

## Overview

Open or reuse a **draft** pull request in the ROMTech Azure DevOps repo (`ROMTechInc` / `ROMTech Solutions` / `ROMTechStaffApp`), always targeting **`dev`**, with the work summary in the description, preview attachments (screenshots / video links) when available, and the PBI ticket updated with a deduplicated rich comment. ROMTech-only: never use for other repos or hosts. Rerunning the skill for the same branch/ticket must be idempotent: no duplicate PRs, attachments, or comments.

Core rules:

- **Always draft.** `--draft true`. Never open a non-draft PR.
- **Target is always `dev`.** Never `main` or `qa` (those are pipeline-promoted).
- **Source is the current related feature branch** (`JI/PBI/<ticket>` by convention) — never `main`/`dev`/`qa`.
- **Summary lives in the description**, drafted from commits + ticket and **confirmed with the user before creating or updating**.
- **Preview material is attached only when available.** Generating new preview material (e.g. screenshots via `using-my-presenter`) requires the user's explicit OK first.
- **Video previews live on the PBI ticket.** Videos are not attachable to an Azure DevOps PR — upload the video as a work-item attachment on the PBI and link that attachment URL in the PR description. No ticket means **no video at all**: screenshots are the default preview material, never external hosting.
- **The PBI ticket gets a deduplicated comment.** After the PR is created or reused, post a **rich** comment on the ticket (summary + changes + verification) only when it is not already present; on later runs, post only materially new information. **Never link the PR inside the comment** — Azure DevOps already links the PR on the ticket (ArtifactLink); a PR link in the comment is redundant noise.
- **No local paths.** Never reference local filesystem paths in a PR description, PBI comment, or PR thread — `docs/client-demo/` scratch copies, `/home/...`, `/tmp/...`, `_shared/...`, or any note that captures are "organized under" a directory. Only `dev.azure.com` attachment URLs count as preview references; local capture directories are for the author alone. Before posting, scan the text for path-shaped strings and delete the note.
- **No broken links.** Every URL that goes into a comment, PR description or report is verified first: `curl -o /dev/null -sw "%{http_code}"` must return `200` (send the ADO bearer token for `dev.azure.com` links). Build links only from the canonical formats below and from URLs actually returned by API responses — never invent a URL shape.
- **One PR per piece of work.** Query the exact source→dev pair before creating; if an active PR exists, reuse it and update only stale metadata instead of duplicating.
- **Reruns are idempotent.** Apart from restoring required draft state, if nothing material changed since the last run, do not touch the PR description, attachments, PBI comments, or PR threads — report the existing state and stop.

## Environment

- Repo: `~/Workspace/romtech/ROMTechStaffApp` — remote `git@ssh.dev.azure.com:v3/ROMTechInc/ROMTech%20Solutions/ROMTechStaffApp`
- Org `ROMTechInc`, project `ROMTech Solutions`, repo `ROMTechStaffApp`
- **Canonical PR URL:** `https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_git/ROMTechStaffApp/pullrequest/<pr-id>` — the only PR link shape allowed in comments, descriptions and reports. Variants like `_pullrequestreview/<id>` return 404.
- `az` CLI + `azure-devops` extension installed and authenticated; commit convention: conventional commits with `(PBI <n>)` suffix.
- REST examples assume `ADO_TOKEN="$(az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken -o tsv)"` was run in the same shell. Never echo or log the token.

## Step 1 — Verify repo, branch, push state

1. Confirm the current repo is ROMTechStaffApp (`git remote -v` matches the Azure remote). Otherwise STOP — this skill is ROMTech-only.
2. Confirm the current branch is a feature branch (e.g. `JI/PBI/<n>`), not `main`/`dev`/`qa`. If not, STOP and ask which branch holds the work.
3. Confirm it has commits ahead of dev: `git log origin/dev..HEAD --oneline`. Empty = branch merged or stale — STOP, do not create.
4. Warn if there are uncommitted changes; a PR describes committed work.
5. Push the branch (`git push -u origin HEAD`) — asking for a PR authorizes pushing this branch.
6. Look up active PRs for the exact source→`dev` pair before drafting:

```bash
az repos pr list \
  --org https://dev.azure.com/ROMTechInc \
  --project "ROMTech Solutions" \
  --repository ROMTechStaffApp \
  --source-branch <feature-branch> \
  --target-branch dev \
  --status active \
  -o json
```

   - `0` create; `1` update (record `pullRequestId` and current state); more than `1` STOP and ask. Completed/abandoned PRs do not block creation. If lookup fails, STOP — never create while PR state is unknown.

## Step 2 — Draft title and summary

- From `git log origin/dev..HEAD --oneline` and `git diff origin/dev...HEAD --stat`; ticket from the branch name or commits.
- **Title:** `type(scope): short summary` with `(PBI <n>)` suffix when a ticket exists (repo convention).
- **Description (markdown):** what changed and why, bullet change list, ticket reference, then a `## Preview` section.
- If the work was not verified (typecheck/lint/test/build), flag it during confirmation — never claim verification in the description that was not run.

## Step 3 — Preview

- Collect what already exists in this session: QA screenshots, presenter session dirs, demo docs.
- Attach images (PNG/JPG) to the PR via the attachments REST API (below); keep each under ~4 MB — resize/compress otherwise. Attachments appear in the PR's **Attachments** tab (viewable/downloadable); they do not render inline in the description.
- **Video:** not attachable to an Azure DevOps PR — upload it as a **PBI ticket attachment** (API below) and link that attachment URL in the description as `[Demo video](<attachment-url>)`. Video requires a PBI ticket: with no ticket, or when the upload fails, **drop the video and keep screenshots only** as the default preview — never host the video externally (OneDrive/Share/stream) or link it from the PR. Upload happens now (before PR creation/update) because the description needs the link.
- Before uploading, fetch the PBI with relations and reuse an existing `AttachedFile` whose `attributes.name` matches the video basename. Treat the basename as the artifact identity; if a regenerated video has different content, give it a versioned filename instead of overwriting or deleting the old attachment.

```bash
# 0. Check existing PBI attachments; reuse a matching relation URL instead of re-uploading
curl -sS \
  'https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/wit/workitems/<pbi-id>?$expand=relations&api-version=7.1' \
  -H "Authorization: Bearer $ADO_TOKEN"

# 1. Upload the video only when no matching attachment exists → response JSON contains "url"
curl -sS -X POST \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/wit/attachments?fileName=<video>.mp4&api-version=7.1" \
  -H "Authorization: Bearer $ADO_TOKEN" \
  -H "Content-Type: application/octet-stream" \
  --data-binary @<video>.mp4

# 2. Attach it to the PBI work item as a relation
curl -sS -X PATCH \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/wit/workitems/<pbi-id>?api-version=7.1" \
  -H "Authorization: Bearer $ADO_TOKEN" \
  -H "Content-Type: application/json-patch+json" \
  -d '[{"op":"add","path":"/relations/-","value":{"rel":"AttachedFile","url":"<attachment-url>","attributes":{"comment":"Demo video"}}}]'
```
- No preview material yet but the change is UI-visible and a preview would help? **ASK the user** whether to run `using-my-presenter` (screenshots/docs mode) to generate it. Never generate preview material without asking.

## Step 4 — Confirm before creating or updating

Show the user: create or update (PR number when one exists), title, full description including any video link, source → `dev`, preview list, and draft status. For an update, show material differences or state that no metadata update is needed. Get an explicit OK; ask whether anything is missing (reviewers, work-item links). The PBI comment (Step 6) is derived from the approved summary — no second confirmation round.

## Step 5 — Create or reuse the draft PR and attach preview material

Use the active-PR lookup from Step 1.

### No active PR exists

Create it:

```bash
az repos pr create \
  --org https://dev.azure.com/ROMTechInc \
  --project "ROMTech Solutions" \
  --repository ROMTechStaffApp \
  --source-branch <feature-branch> \
  --target-branch dev \
  --title "<title>" \
  --description "$(cat <scratchpad>/pr-description.md)" \
  --draft true
```

### An active PR exists

Do not create another. Fetch current state and compare it with the approved title/description:

```bash
az repos pr show \
  --org https://dev.azure.com/ROMTechInc \
  --id <pr-id> \
  --query '{title:title,description:description,isDraft:isDraft}' \
  -o json
```

- Ignore trailing-whitespace-only differences. If title and description already match, make no metadata update.
- If either materially differs, update the existing PR after the user's approval:

```bash
az repos pr update \
  --org https://dev.azure.com/ROMTechInc \
  --id <pr-id> \
  --title "<title>" \
  --description "$(cat <scratchpad>/pr-description.md)"
```

- If the existing description contains human edits absent from the approved generated text and not recognisably produced by an earlier run of this skill, show the diff and ask what to preserve; never silently overwrite it.
- `az repos pr update` can clear draft state. After every metadata update — or when the existing PR is already non-draft — restore and verify draft state:

```bash
az repos pr update \
  --org https://dev.azure.com/ROMTechInc \
  --id <pr-id> \
  --draft true

az repos pr show \
  --org https://dev.azure.com/ROMTechInc \
  --id <pr-id> \
  --query isDraft -o tsv   # must print true
```

### Attach preview images without duplicating them

List existing attachments before uploading. Use `contentHash` as file identity when present, otherwise `displayName`. Skip matching hashes. If a display name exists with different content, upload under a versioned filename; never delete or replace attachments during a routine rerun.

```bash
# Existing attachments: compare contentHash with the first field of `sha1sum <file>` and displayName with the basename
curl -sS \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/git/repositories/ROMTechStaffApp/pullRequests/<pr-id>/attachments?api-version=7.1" \
  -H "Authorization: Bearer $ADO_TOKEN"

# Upload only missing/new preview files; the file name is part of the path (URL-encode spaces)
curl -sS -X POST \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/git/repositories/ROMTechStaffApp/pullRequests/<pr-id>/attachments/<screenshot.png>?api-version=7.1" \
  -H "Authorization: Bearer $ADO_TOKEN" \
  -H "Content-Type: application/octet-stream" \
  --data-binary @<screenshot.png>
```

## Step 6 — Update PBI and PR comments without duplicates

Comments are an event log; the PR description is the canonical summary. Never repost the same summary merely because the skill ran again.

### Decide what is needed

- **New PR:** post one full rich PBI comment headed `## PR opened — <title>`.
- **Existing PR, no equivalent comment on the PBI:** post one full rich PBI comment headed `## PR updated — <title>`.
- **Existing PR, equivalent comment exists:** skip when nothing material changed. If commits, verification, or preview material changed, post a short `## PR updated — <title>` comment containing only the delta.
- **PR thread comment:** optional, and only for an existing PR when reviewers need a visible delta (new verification/preview material, or the user asked). Never post a PR comment on initial creation that merely repeats the description.

### Deduplicate before posting

Fetch existing comments first:

```bash
# PBI comments (HTML in `text`; follow continuationToken when present)
curl -sS \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/wit/workItems/<pbi-id>/comments?api-version=7.1-preview.3" \
  -H "Authorization: Bearer $ADO_TOKEN"

# PR overview/file threads (markdown in comment `content`)
curl -sS \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/git/repositories/ROMTechStaffApp/pullRequests/<pr-id>/threads?api-version=7.1" \
  -H "Authorization: Bearer $ADO_TOKEN"
```

Normalize before comparing: scan only non-deleted comments with text/content present; decode PBI HTML entities, strip tags and collapse whitespace; collapse whitespace in PR markdown. A duplicate has an equivalent heading and content bullets/links, not merely the same PBI mention. Skip equivalent comments. If a similar older comment exists but details changed, post only the delta. Never edit or delete existing comments during a normal rerun; report pre-existing duplicates and ask before any cleanup.

### Post the PBI comment

The comments REST API stores text as **HTML** and ignores a `format: "markdown"` flag — author the comment in markdown, convert it to HTML (headings, bold, lists, links, code spans; a small python converter is enough — no pandoc or markdown module on this machine), then POST. Posting markdown raw renders it as plain text.

`az boards work-item comment` does not exist in this CLI version. Use the REST API: **project-scoped** URL (org-scoped 404s) and `api-version=7.1-preview.3` (plain `7.1` fails with "The requested version ... is under preview"):

```bash
# 1. Convert the approved markdown summary to HTML, wrapped as {"text": "<html>", "format": "html"}
python3 <scratchpad>/md2html.py <scratchpad>/pbi-comment.md <scratchpad>/pbi-comment.html.json

# 2. POST it only after the dedupe check above
curl -sS -X POST \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/wit/workItems/<pbi-id>/comments?api-version=7.1-preview.3" \
  -H "Authorization: Bearer $ADO_TOKEN" \
  -H "Content-Type: application/json" \
  --data-binary @<scratchpad>/pbi-comment.html.json
```

Comment template — author in markdown, post as HTML (Azure DevOps renders headings, lists, bold, links and code spans). **Keep the comment brief**: heading + changes + verification (+ preview material). No status/branch meta — the ticket already shows the state, the branch and the PR link. **The Preview section lists only real captures** (screenshots, video, docs) — never the PR itself. Use `PR opened` only for a newly created PR; use `PR updated` for an existing PR. For delta updates, omit sections with no new information:

```markdown
## PR opened — <title>

### Changes
- <what changed, and why>

### Verification
- <gates run and their results>

### Preview
- [Demo video](<PBI attachment url>)   ← only when a video was uploaded; screenshots listed the same way
```

### Post an optional PR thread comment only when needed

Create a PR-level thread comment only after the PR-thread dedupe check, and only for a reviewer-visible delta. Build the JSON with python/jq rather than hand-interpolating unescaped markdown:

```bash
curl -sS -X POST \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/git/repositories/ROMTechStaffApp/pullRequests/<pr-id>/threads?api-version=7.1" \
  -H "Authorization: Bearer $ADO_TOKEN" \
  -H "Content-Type: application/json" \
  --data-binary @<scratchpad>/pr-thread-comment.json
```

Payload shape:

```json
{
  "comments": [
    {
      "parentCommentId": 0,
      "content": "## PR updated\n\n- <only the new reviewer-relevant delta>",
      "commentType": 1
    }
  ],
  "status": 1
}
```

Before posting, verify every link in the payload returns `200` (attachment URLs). If the ticket id cannot be determined or an API fails, say so and move on — never block the PR on a comment.

## Step 7 — Report

Print the canonical PR URL and number, state it is a **draft into `dev`**, whether it was created, reused unchanged, or updated, list attachments uploaded/skipped as duplicates (or note preview material was skipped / deferred pending user OK), confirm the description summary was user-approved, and confirm which PBI/PR comments were posted or skipped as duplicates (or why not).

## Edge cases

- **Existing active PR for the same source→dev:** reuse it, update title/description only when materially stale, reapply draft state, and never create a duplicate.
- **Multiple active PRs for the same source→dev:** STOP and ask which one to use; never guess or create another.
- **Completed/abandoned PR for the same source→dev:** not a blocker; only active PRs are reused.
- **`az repos pr update` resets the PR to non-draft:** any update (description, title) can flip `isDraft` back to `false`. Re-run `az repos pr update --id <id> --draft true` after every update and verify the response.
- **Existing duplicate comments:** dedupe means do not add another copy. Never edit/delete history unless the user explicitly asks for cleanup.
- **No ticket in branch or commits:** derive the title from the commits; ask the user if it is unclear. No ticket also means no video attachment and no PBI comment — preview material defaults to screenshots only; note it in the report.
- **PBI comment / video upload fails:** report the exact API error; the PR still stands. Never retry blindly.
- **`az` not authenticated:** ask the user to `az login` / configure the org; never guess credentials.
- **PR create/update fails (e.g. branch not found):** report the exact `az` error, don't retry blindly.

## Common mistakes

| Mistake | Correct behaviour |
|---|---|
| Opening a non-draft PR | Always `--draft true` |
| Targeting `main`/`qa` | Always target `dev` |
| Creating from `main`/`dev`/`qa` | Feature branch only; ask which branch if not on one |
| Attaching a video file directly to the PR | Upload to the PBI work item; link that URL in the description |
| Hosting the video externally (OneDrive/Share) | Never — video goes only as a PBI attachment; without a ticket, screenshots only |
| Plain-text PBI comment | Comments API stores HTML and ignores `format: "markdown"` — convert markdown to HTML before posting |
| Invented PR URL (`_pullrequestreview/...`) | Canonical `_git/ROMTechStaffApp/pullrequest/<id>` only; verify it returns 200 before posting |
| Posting a link without checking it | Verify every URL in the payload returns 200 first (ADO bearer token for dev.azure.com links) |
| PR link inside the PBI comment | Never — the ticket is auto-linked to the PR; the Preview section lists only real captures |
| Status/branch meta in the PBI comment | Leave it out — the ticket already shows state, branch and PR link; keep the comment brief |
| Skipping the PBI comment | Post it after PR creation/reuse unless an equivalent comment exists; skip only for duplicates, missing ticket id, or API failure |
| Generating preview material without asking | Ask first; `using-my-presenter` runs only on user OK |
| Creating before the summary is approved | Show title + description and get explicit OK |
| Creating a duplicate PR | Query active PRs for this exact source→dev first; reuse the existing one |
| Overwriting human PR description edits | Show the diff and ask what to preserve; never silently overwrite |
| Reposting the same PBI/PR comment on a rerun | Fetch existing comments, normalize, skip exact/equivalent duplicates; post only a short delta when details changed |
| Reattaching the same screenshot | List PR attachments first and skip matching content hashes |
| Linking or mentioning local filesystem paths | Preview references are ADO attachment URLs only; local capture dirs never appear in descriptions or comments |
| PR comment that repeats a brand-new description | No PR thread comment on initial creation unless the user asked; use comments only for reviewer-visible deltas |
