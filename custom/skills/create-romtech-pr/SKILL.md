---
name: create-romtech-pr
description: Use when the user asks to create, open, or raise a pull request for the ROMTech project — the Azure DevOps repo ROMTechStaffApp ("create a PR", "open the PR for JI/PBI/18302", "PR this into dev", "make a draft PR"). ROMTech Azure DevOps only; never for GitHub or other projects. Triggers on: pull request, PR, draft PR, Azure DevOps, ROMTechStaffApp.
---

# Create ROMTech PR (Azure DevOps)

## Overview

Open a **draft** pull request in the ROMTech Azure DevOps repo (`ROMTechInc` / `ROMTech Solutions` / `ROMTechStaffApp`), always targeting **`dev`**, with the work summary in the description, proof-of-work attachments (screenshots / video links) when available, and the PBI ticket updated with a markdown comment. ROMTech-only: never use for other repos or hosts.

Core rules:

- **Always draft.** `--draft true`. Never open a non-draft PR.
- **Target is always `dev`.** Never `main` or `qa` (those are pipeline-promoted).
- **Source is the current related feature branch** (`JI/PBI/<ticket>` by convention) — never `main`/`dev`/`qa`.
- **Summary lives in the description**, drafted from commits + ticket and **confirmed with the user before creating**.
- **Proof is attached only when available.** Generating new proof (e.g. screenshots via `using-my-presenter`) requires the user's explicit OK first.
- **Video proof lives on the PBI ticket.** Videos are not attachable to an Azure DevOps PR — upload the video as a work-item attachment on the PBI and link that attachment URL in the PR description. No ticket means **no video at all**: screenshots are the default proof, never external hosting.
- **The PBI ticket gets a comment.** After the PR is created, post a **rich** comment on the ticket (summary + changes + verification) so it renders as a formatted preview, never plain text. **Never link the PR inside the comment** — Azure DevOps already links the PR on the ticket (ArtifactLink); a PR link in the comment is redundant noise.
- **No broken links.** Every URL that goes into a comment, PR description or report is verified first: `curl -o /dev/null -sw "%{http_code}"` must return `200` (send the ADO bearer token for `dev.azure.com` links). Build links only from the canonical formats below and from URLs actually returned by API responses — never invent a URL shape.
- **One PR per piece of work.** If a PR already exists for this source→dev, update it instead of duplicating.

## Environment

- Repo: `~/Workspace/romtech/ROMTechStaffApp` — remote `git@ssh.dev.azure.com:v3/ROMTechInc/ROMTech%20Solutions/ROMTechStaffApp`
- Org `ROMTechInc`, project `ROMTech Solutions`, repo `ROMTechStaffApp`
- **Canonical PR URL:** `https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_git/ROMTechStaffApp/pullrequest/<pr-id>` — the only PR link shape allowed in comments, descriptions and reports. Variants like `_pullrequestreview/<id>` return 404.
- `az` CLI + `azure-devops` extension installed and authenticated; commit convention: conventional commits with `(PBI <n>)` suffix.

## Step 1 — Verify repo, branch, push state

1. Confirm the current repo is ROMTechStaffApp (`git remote -v` matches the Azure remote). Otherwise STOP — this skill is ROMTech-only.
2. Confirm the current branch is a feature branch (e.g. `JI/PBI/<n>`), not `main`/`dev`/`qa`. If not, STOP and ask which branch holds the work.
3. Confirm it has commits ahead of dev: `git log origin/dev..HEAD --oneline`. Empty = branch merged or stale — STOP, do not create.
4. Warn if there are uncommitted changes; a PR describes committed work.
5. Push the branch (`git push -u origin HEAD`) — asking for a PR authorizes pushing this branch.

## Step 2 — Draft title and summary

- From `git log origin/dev..HEAD --oneline` and `git diff origin/dev...HEAD --stat`; ticket from the branch name or commits.
- **Title:** `type(scope): short summary` with `(PBI <n>)` suffix when a ticket exists (repo convention).
- **Description (markdown):** what changed and why, bullet change list, ticket reference, then a `## Proof of work` section.
- If the work was not verified (typecheck/lint/test/build), flag it during confirmation — never claim verification in the description that was not run.

## Step 3 — Proof of work

- Collect what already exists in this session: QA screenshots, presenter session dirs, demo docs.
- Attach images (PNG/JPG) to the PR via the attachments REST API (below); keep each under ~4 MB — resize/compress otherwise. Attachments appear in the PR's **Attachments** tab (viewable/downloadable); they do not render inline in the description.
- **Video:** not attachable to an Azure DevOps PR — upload it as a **PBI ticket attachment** (API below) and link that attachment URL in the description as `[Demo video](<attachment-url>)`. Video requires a PBI ticket: with no ticket, or when the upload fails, **drop the video and keep screenshots only** as the default proof — never host the video externally (OneDrive/Share/stream) or link it from the PR. Upload happens now (before PR creation) because the description needs the link.

```bash
# 1. Upload the video → response JSON contains "url"
curl -sS -X POST \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/wit/attachments?fileName=<video>.mp4&api-version=7.1" \
  -H "Authorization: Bearer $(az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken -o tsv)" \
  -H "Content-Type: application/octet-stream" \
  --data-binary @<video>.mp4

# 2. Attach it to the PBI work item as a relation
curl -sS -X PATCH \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/wit/workitems/<pbi-id>?api-version=7.1" \
  -H "Authorization: Bearer $(az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken -o tsv)" \
  -H "Content-Type: application/json-patch+json" \
  -d '[{"op":"add","path":"/relations/-","value":{"rel":"AttachedFile","url":"<attachment-url>","attributes":{"comment":"Demo video"}}}]'
```
- No proof yet but the change is UI-visible and proof would help? **ASK the user** whether to run `using-my-presenter` (screenshots/docs mode) to generate it. Never generate proof without asking.

## Step 4 — Confirm before creating

Show the user: title, full description (including any video link), source → `dev`, proof list, draft status. Get an explicit OK; ask whether anything is missing (reviewers, work-item links). The PBI comment (Step 6) mirrors the approved summary — no second confirmation round.

## Step 5 — Create the draft PR and attach proof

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

Attach each image:

```bash
curl -sS -X POST \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/git/repositories/ROMTechStaffApp/pullRequests/<pr-id>/attachments?api-version=7.1" \
  -H "Authorization: Bearer $(az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken -o tsv)" \
  -H "Content-Type: application/octet-stream" \
  --data-binary @<screenshot.png>
```

## Step 6 — Update the PBI ticket

Post a **rich** comment on the PBI (`<pbi-id>` from the branch name). The comments REST API stores text as **HTML** and ignores a `format: "markdown"` flag — author the comment in markdown, convert it to HTML (headings, bold, lists, links, code spans; a small python converter is enough — no pandoc or markdown module on this machine), then POST. Posting markdown raw renders it as plain text.

`az boards work-item comment` does not exist in this CLI version. Use the REST API: **project-scoped** URL (org-scoped 404s) and `api-version=7.1-preview.3` (plain `7.1` fails with "The requested version ... is under preview"):

```bash
# 1. Convert the approved markdown summary to HTML, wrapped as {"text": "<html>", "format": "html"}
python3 <scratchpad>/md2html.py <scratchpad>/pbi-comment.md <scratchpad>/pbi-comment.html.json

# 2. POST it
curl -sS -X POST \
  "https://dev.azure.com/ROMTechInc/ROMTech%20Solutions/_apis/wit/workItems/<pbi-id>/comments?api-version=7.1-preview.3" \
  -H "Authorization: Bearer $(az account get-access-token --resource 499b84ac-1321-427f-aa17-267ca6975798 --query accessToken -o tsv)" \
  -H "Content-Type: application/json" \
  --data-binary @<scratchpad>/pbi-comment.html.json
```

Comment template — author in markdown, post as HTML (Azure DevOps renders headings, lists, bold, links and code spans). **Keep the comment brief**: heading + changes + verification (+ real proof). No status/branch meta — the ticket already shows the state, the branch and the PR link. **Proof of work lists only real proof** (screenshots, video, docs) — never the PR itself:

```markdown
## PR opened — <title>

### Changes
- <what changed, and why>

### Verification
- <gates run and their results>

### Proof of work
- [Demo video](<PBI attachment url>)   ← only when a video was uploaded; screenshots listed the same way
```

Before posting, verify every link in the payload returns `200` (attachment URLs). If the ticket id cannot be determined or the API fails, say so and move on — never block the PR on the comment.

## Step 7 — Report

Print the PR URL and number, state it is a **draft into `dev`**, list the attachments (or note proof was skipped / deferred pending user OK), confirm the description summary was user-approved, and confirm the PBI comment was posted (or why not).

## Edge cases

- **Existing PR for the same source→dev:** update it (`az repos pr update`) instead of creating a duplicate.
- **`az repos pr update` resets the PR to non-draft:** any update (description, title) flips `isDraft` back to `false`. Re-run `az repos pr update --id <id> --draft true` after every update and verify the response.
- **No ticket in branch or commits:** derive the title from the commits; ask the user if it is unclear. No ticket also means no video attachment and no PBI comment — proof defaults to screenshots only; note it in the report.
- **PBI comment / video upload fails:** report the exact API error; the PR still stands. Never retry blindly.
- **`az` not authenticated:** ask the user to `az login` / configure the org; never guess credentials.
- **PR creation fails (e.g. branch not found):** report the exact `az` error, don't retry blindly.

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
| PR link inside the PBI comment | Never — the ticket is auto-linked to the PR; Proof of work lists only real proof |
| Status/branch meta in the PBI comment | Leave it out — the ticket already shows state, branch and PR link; keep the comment brief |
| Skipping the PBI comment | Post it after PR creation; only skip when the ticket id or API is unavailable |
| Generating proof without asking | Ask first; `using-my-presenter` runs only on user OK |
| Creating before the summary is approved | Show title + description and get explicit OK |
| Creating a duplicate PR | Check for an existing PR for this source→dev first |