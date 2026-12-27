# Team Workflow Agent

The Team Workflow Agent keeps GitHub Issues and Pull Requests synchronized with a short workflow summary.

## What it does

- Updates one status comment on an Issue or Pull Request.
- Adds `status:todo`, `status:in-progress`, or `status:done` based on assignees and lifecycle state.
- Shows title, author, assignees, labels, milestone, branch, review, and change information.
- Does not create duplicate summary comments.

## Automatic triggers

The workflow runs when an Issue or Pull Request is opened, edited, reopened, closed, assigned, unassigned, labeled, or unlabeled.

Issue comments can also refresh the summary. Comments created by this workflow are ignored to prevent a feedback loop.

## Manual run

1. Open **Actions** in the repository.
2. Select **Team Workflow Agent**.
3. Choose **Run workflow**.
4. Enter `issue` or `pr` and the Issue or Pull Request number.

## Permissions

The workflow uses `GITHUB_TOKEN` and requires read access to repository contents, write access to Issues, and write access to Pull Requests.
