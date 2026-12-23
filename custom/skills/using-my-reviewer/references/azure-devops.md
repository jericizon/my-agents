# Azure DevOps

Uses `az` with the `azure-devops` extension. From `https://dev.azure.com/<org>/<project>/_git/<repo>/pullrequest/<N>`:

```bash
ORG=https://dev.azure.com/<org>; O="--org $ORG --detect false"; ADO=499b84ac-1321-427f-aa17-267ca6975798
az repos pr show $O --id $N -o json > pr.json
SHA=$(jq -r .lastMergeSourceCommit.commitId pr.json); MERGE=$(jq -r .lastMergeCommit.commitId pr.json)
SRC=$(jq -r .sourceRefName pr.json); URL=$(jq -r .repository.webUrl pr.json)
API="$ORG/$(jq -r .repository.project.id pr.json)/_apis"; REPO=$(jq -r .repository.id pr.json)
```

`$ADO` is the fixed ID of the Azure DevOps service, needed by `az rest`. Old addresses `https://<org>.visualstudio.com` use the same commands.

**Sign-in:** `az account show`. Otherwise the user runs `az login`, or sets `AZURE_DEVOPS_EXT_PAT` (scopes: Code read and write, Work Items read, Build read). `az rest` cannot use that token: call the same address with `curl` and basic auth, empty user name.

## Read

```bash
jq '{title,description,status,isDraft,mergeStatus,sourceRefName,targetRefName,forkSource,createdBy,reviewers}' pr.json
az rest --resource $ADO --url "$ORG/_apis/connectionData?api-version=7.1-preview" --query authenticatedUser.id   # equals createdBy.id? own PR
az repos pr work-item list $O --id $N --query "[].id" -o tsv
az boards work-item show $O --id <id> --expand relations -o json   # System.Description, Microsoft.VSTS.Common.AcceptanceCriteria
az rest --resource $ADO --url "$API/wit/workItems/<id>/comments?api-version=7.1-preview.4" | jq '.comments[]|{by:.createdBy.displayName,text}'
az repos pr policy list $O --id $N -o json | jq '.[]|{t:.configuration.type.displayName,blocking:.configuration.isBlocking,status}'
az rest --resource $ADO --url "$API/git/repositories/$REPO/pullRequests/$N/threads?api-version=7.1"
az rest --resource $ADO --url "$API/build/builds?repositoryId=$REPO&repositoryType=TfsGit&branchName=refs/pull/$N/merge&api-version=7.1" |
  jq '.value[]|{id,status,result,sourceVersion}'
```

- Other open PRs: `az repos pr list $O --project <project> --repository $REPO --status active --query "[].{id:pullRequestId,source:sourceRefName}" -o json`, then `git diff --name-only` for each source branch.
- A PR build's `sourceVersion` is the **merge commit** (`$MERGE`), not `$SHA`. A build for another commit is out of date.
- Many repositories run no build for some target branches. No build means "no result".
- Acceptance criteria are often headings inside `System.Description`. A child task may depend on its parent's text: open it too.
- `Require a merge strategy` shows `rejected` until a merge type is chosen. Its settings (`allowSquash`, `allowNoFastForward`, ...) tell you which type to use.

## Clone

There is no `pull/N/head`. Fetch the source branch; `refs/pull/N/merge` is the result after merging.

```bash
# signs git in with a short-lived token, outside the command line and the git settings
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.https://dev.azure.com/.extraheader
export GIT_CONFIG_VALUE_0="Authorization: Bearer $(az account get-access-token --resource $ADO --query accessToken -o tsv)"
W=$(mktemp -d); git clone -q "$URL" "$W/repo" && cd "$W/repo"
git fetch -q origin "$SRC" "refs/pull/$N/merge" && git checkout -q "$SHA"
unset GIT_CONFIG_COUNT GIT_CONFIG_KEY_0 GIT_CONFIG_VALUE_0     # before running any PR code
```

For a fork, fetch `$SRC` from the fork's address. Get the diff with `git diff "origin/<target>...$SHA"`.

## Fail: summary, line comments, vote

One request per comment. The path starts with `/`, `line` starts at 1. Leave out `threadContext` for the summary.

```bash
jq -n --rawfile b comment.md '{comments:[{parentCommentId:0,commentType:1,content:$b}],status:1,
  threadContext:{filePath:"/src/a.js",rightFileStart:{line:2,offset:1},rightFileEnd:{line:2,offset:2}}}' > body.json
az rest --method post --resource $ADO --url "$API/git/repositories/$REPO/pullRequests/$N/threads?api-version=7.1" --body @body.json
az repos pr set-vote $O --id $N --vote wait-for-author     # "changes requested"; not on the user's own PR
```

## Approve and merge

`az repos pr update --status completed` completes whatever commit is newest, so send the reviewed commit yourself:

```bash
az repos pr set-vote $O --id $N --vote approve
az repos pr policy list $O --id $N -o json     # every blocking policy approved, apart from the merge type
jq -n --arg s "$SHA" '{status:"completed",lastMergeSourceCommit:{commitId:$s},
  completionOptions:{mergeStrategy:"squash",deleteSourceBranch:false,transitionWorkItems:false}}' > body.json
az rest --method patch --resource $ADO --url "$API/git/repositories/$REPO/pullrequests/$N?api-version=7.1" --body @body.json
az repos pr show $O --id $N --query "{status:status,merge:mergeStatus,why:mergeFailureMessage}"
```

- `mergeStrategy`: `noFastForward`, `squash`, `rebase` or `rebaseMerge`.
- Completion runs in the background: read the status again for up to a minute until it is `completed`.
- Withdraw an approval: `az repos pr set-vote $O --id $N --vote reset`.
- Never set `bypassPolicy`, even when the account has that right. A missing reviewer means a manual merge.
