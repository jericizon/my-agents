# GitHub

`gh` works for github.com and GitHub Enterprise (add `--hostname <host>` to sign-in and `api` commands). Set `R=owner/repo` and `N=<number>`.

**Sign-in:** `gh auth status`. Otherwise the user runs `gh auth login`, or sets `GH_TOKEN` (needs `repo`).

## Read

```bash
gh pr view $N -R $R --json number,title,body,state,isDraft,author,baseRefName,headRefName,headRefOid,isCrossRepository,mergeable,mergeStateStatus,reviewDecision,reviews,comments,commits,files
gh pr diff $N -R $R
gh api user --jq .login     # same as the author? then it is the user's own PR

# linked issues and unresolved comments (older gh versions have no JSON field for these)
gh api graphql -F o=${R%/*} -F r=${R#*/} -F n=$N -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){pullRequest(number:$n){
  closingIssuesReferences(first:20){nodes{number title body url comments(last:20){nodes{author{login} body}}}}
  reviewThreads(first:100){nodes{isResolved path line comments(first:5){nodes{author{login} body}}}}}}}'

# results for this exact commit: both kinds
gh api "repos/$R/commits/$SHA/check-runs" --jq '.check_runs[]|{name,status,conclusion,details_url}'
gh api "repos/$R/commits/$SHA/status" --jq '.statuses[]|{context,state,target_url}'

# other open PRs that touch the same files: numbers and paths only
gh pr list -R $R --base <base> --json number,files --jq '.[]|{number,files:[.files[].path]}'

# permission and allowed merge types
gh api "repos/$R" --jq '{permissions,allow_squash_merge,allow_merge_commit,allow_rebase_merge,delete_branch_on_merge}'
gh api "repos/$R/rules/branches/<base>"
```

An empty check list means "no result", not "passed". `mergeStateStatus: CLEAN` does not mean that tests ran.

## Clone

```bash
W=$(mktemp -d); gh repo clone $R "$W/repo" && cd "$W/repo"
git fetch -q origin "pull/$N/head" && git checkout -q "$SHA"
```

`pull/$N/merge` is the result after merging. Prefer it for running tests when it exists and its second parent is the head SHA. Otherwise test the head SHA.

## Fail: one review with line comments

```bash
jq -n --arg sha "$SHA" --rawfile body summary.md --slurpfile c comments.json \
  '{commit_id:$sha,event:"REQUEST_CHANGES",body:$body,comments:$c[0]}' |
  gh api "repos/$R/pulls/$N/reviews" --input -
```

`comments.json`: `[{"path":"src/a.js","line":2,"side":"RIGHT","body":"..."}]`. The line must be part of the diff, or GitHub refuses the whole review (422): move that comment into the summary. On the user's own PR, use `"event":"COMMENT"`.

## Approve and merge

```bash
gh api "repos/$R/pulls/$N/reviews" -f event=APPROVE -f commit_id="$SHA" -f body="Reviewed $SHA." --jq .id    # keep the review ID
gh pr merge $N -R $R --squash --match-head-commit "$SHA"    # or --merge / --rebase
gh pr view $N -R $R --json state,mergedAt,mergeCommit
```

- `Head branch was modified`: new commits arrived. Withdraw the approval, then review again: `gh api -X PUT "repos/$R/pulls/$N/reviews/<id>/dismissals" -f message="New commits arrived"`. If that is not allowed, a review asking for changes replaces the approval.
- `gh pr merge` can turn on auto-merge or join a merge queue instead of merging. If the state is not `MERGED`, say so.
