# Any other platform

For Bitbucket Data Center, Gitea, Forgejo, AWS CodeCommit, Gerrit and the rest. Find each answer in the platform's **current official documentation** or the installed CLI's `--help`. Never guess a command that changes something.

| Need | Find out |
|---|---|
| Sign-in | CLI or API token, the smallest scopes, a harmless "who am I" call |
| The PR | title, description, author, draft state, target branch, **full head SHA**, conflicts |
| The diff | a fetchable ref for the PR, or the source branch. `git diff target...head` always works |
| Tickets | linked issues, or IDs in the title and branch |
| Checks | results **for one commit**, and whether they belong to the head or the merge commit |
| Branch rules | required reviewers and checks, allowed merge types |
| Comments | a general comment, a line comment, a "changes requested" mark |
| Merge | a way to pin the merge to a commit. If there is none, read the SHA again right before merging |

Then follow the normal workflow. What the platform or your access does not offer goes under "Not checked".

With no API access at all, review the branch with git alone, and give the user the report and the comment text to post. The verdict stands, and the user merges by hand.
