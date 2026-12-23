# GitLab

*Checked against GitLab's API documentation (December 2026), not tried on a live project.* A PR is called a merge request (MR) here.

**Sign-in:** the user sets `GITLAB_TOKEN` (scope `api`). With `glab` signed in, `glab api <path>` replaces `gl <path>`.

```bash
G=https://<host>/api/v4; ID=<group%2Fproject>; M=$G/projects/$ID/merge_requests/$N     # N is the number after "!"
gl() { curl -sS --fail-with-body --max-time 30 -K <(printf 'header = "PRIVATE-TOKEN: %s"\n' "$GITLAB_TOKEN") "$@"; }
gl $G/user        # sign-in check, and who the user is
```

This keeps the token out of the process list. Do not add `-v`.

## Read

```bash
gl $M | jq '{title,description,state,draft,author:.author.username,source_branch,target_branch,sha,detailed_merge_status,
  fork:(.source_project_id != .target_project_id),pipeline:(.head_pipeline|{status,sha,web_url}),can_merge:.user.can_merge,squash_on_merge}'
gl "$M/diffs?per_page=100"
gl "$M/closes_issues"; gl "$M/related_issues"
gl "$M/discussions?per_page=100"; gl $M/approvals; gl $M/pipelines
gl $G/projects/$ID | jq '{merge_method,squash_option,remove_source_branch_after_merge}'
```

- `detailed_merge_status` must be `mergeable`. `not_approved` alone is fine if the user's approval is the missing one.
- A pipeline for merged results runs on the merge commit, not on `sha`.
- Lists come in pages (`page`, `per_page`).

## Clone

```bash
W=$(mktemp -d); git clone -q https://<host>/<group>/<project>.git "$W/repo" && cd "$W/repo"
git fetch -q origin "refs/merge-requests/$N/head" && git checkout -q "$SHA"
```

## Fail: summary and line comments

```bash
gl "$M/versions" | jq '.[0]|{base_commit_sha,start_commit_sha,head_commit_sha}'
gl -X POST --form-string "body=$(cat summary.md)" $M/discussions
gl -X POST --form-string "body=$(cat comment.md)" --form-string 'position[position_type]=text' \
  --form-string "position[base_sha]=$BASE" --form-string "position[start_sha]=$START" --form-string "position[head_sha]=$SHA" \
  --form-string 'position[old_path]=src/a.js' --form-string 'position[new_path]=src/a.js' --form-string 'position[new_line]=2' $M/discussions
```

- Added line: `new_line` only. Removed line: `old_line` only. Unchanged line: both.
- To mark "changes requested", post a note to `$M/notes` whose body is `/submit_review requested_changes`. Read the MR back: if the mark is not there, the open threads carry the message. Skip it on the user's own MR.

## Approve and merge

```bash
gl -X POST --form-string "sha=$SHA" $M/approve
gl -X PUT --form-string "sha=$SHA" --form-string "squash=true" $M/merge
gl $M | jq '{state,merge_commit_sha,squash_commit_sha,merge_error}'
```

- Withdraw an approval: `gl -X POST $M/unapprove`.
- `409`: new commits arrived, review again. `401`: no permission. `405` or `422`: read `detailed_merge_status`.
- Do not send `auto_merge`: it can merge later, after the review is out of date.
