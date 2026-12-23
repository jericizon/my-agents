# Bitbucket Cloud

*Checked against Atlassian's API specification (December 2026), not tried on a live repository.* Bitbucket Data Center has a different API: use [other.md](other.md).

**Sign-in:** the user creates an API token with scopes `read:repository:bitbucket`, `read:pullrequest:bitbucket`, `write:pullrequest:bitbucket` and `read:user:bitbucket`, and sets `BITBUCKET_EMAIL` and `BITBUCKET_API_TOKEN`. To merge, the account also needs write access to the repository.

```bash
B=https://api.bitbucket.org/2.0; P=$B/repositories/<workspace>/<repo>/pullrequests/$N
bb() { curl -sSL --fail-with-body --max-time 30 -K <(printf 'user = "%s:%s"\n' "$BITBUCKET_EMAIL" "$BITBUCKET_API_TOKEN") "$@"; }
bb $B/user        # sign-in check, and who the user is
```

This keeps the token out of the process list. Do not add `-v`.

## Read

```bash
bb $P | jq '{title,description:.summary.raw,state,draft,author:.author.uuid,source:.source.branch.name,sha:.source.commit.hash,
  fork:(.source.repository.full_name != .destination.repository.full_name),target:.destination.branch.name,participants}'
bb $P/diff
bb "$P/comments?pagelen=100"; bb $P/tasks
bb "$B/repositories/<workspace>/<repo>/commit/$SHA/statuses" | jq '.values[]|{key,state,url}'
bb "$B/repositories/<workspace>/<repo>/branch-restrictions?pagelen=100"    # may need admin rights
```

- The hash in the PR can be shortened. Get the full SHA from the clone, and compare by prefix.
- Lists come in pages: follow `next`.
- Tickets are usually in Jira. Look for keys such as `ABC-123` in the title, branch and commits, and open them with a Jira tool if there is one. Otherwise ask the user for the acceptance criteria.

## Clone

```bash
W=$(mktemp -d); git clone -q https://bitbucket.org/<workspace>/<repo>.git "$W/repo" && cd "$W/repo"
git fetch -q origin <source-branch> && git checkout -q "$SHA"
```

With an API token the git user name is `x-bitbucket-api-token-auth`. Let git ask a credential helper: never put the token in the address. For a fork, fetch from the fork's address.

## Fail: summary, line comments, request changes

```bash
jq -n --rawfile b summary.md '{content:{raw:$b}}' | bb -X POST -H 'Content-Type: application/json' -d @- $P/comments
jq -n --rawfile b comment.md '{content:{raw:$b},inline:{path:"src/a.js",to:2}}' | bb -X POST -H 'Content-Type: application/json' -d @- $P/comments
bb -X POST $P/request-changes      # not on the user's own PR
```

`to` is a line in the new file, `from` a line in the old one.

## Approve and merge

Bitbucket cannot pin a merge to a commit. Read the SHA again right before merging, in the same command, and compare the merged SHA afterwards:

```bash
bb -X POST $P/approve
NOW=$(bb $P | jq -r .source.commit.hash); case "$SHA" in "$NOW"*) ;; *) echo "new commits, stop"; false;; esac &&
bb -X POST -H 'Content-Type: application/json' -d '{"type":"pullrequest","merge_strategy":"squash"}' $P/merge
bb $P | jq '{state,merge:.merge_commit.hash,sha:.source.commit.hash}'
```

- `merge_strategy`: `merge_commit`, `squash`, `fast_forward`, `squash_fast_forward`, `rebase_fast_forward` or `rebase_merge`.
- Withdraw an approval: `bb -X DELETE $P/approve`.
- `202`: queued, read the state again. `409`: a branch changed, review again. `555`: timed out, read the state before trying again.
- The API can accept a merge that has open tasks or failed builds when the workspace does not enforce its merge checks. Check them yourself.
