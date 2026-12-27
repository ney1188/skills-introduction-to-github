#!/usr/bin/env bash

set -euo pipefail

target_type="${1:-}"
target_number="${2:-}"

if [[ -z "$target_type" || -z "$target_number" ]]; then
  echo "Usage: team-workflow-agent.sh <issue|pr> <number>" >&2
  exit 1
fi

if [[ "${GITHUB_EVENT_NAME:-}" == "issue_comment" ]]; then
  comment_body="$(jq -r '.comment.body // ""' "$GITHUB_EVENT_PATH")"
  if [[ "$comment_body" == *"team-workflow-agent"* || "$comment_body" == *"ai-team-manager"* || "$comment_body" == *"ai-team-command-ack"* ]]; then
    exit 0
  fi
fi

ensure_label() {
  local label="$1"
  local color="$2"
  local description="$3"

  gh label create "$label" --repo "$GITHUB_REPOSITORY" --color "$color" --description "$description" --force
}

set_status_label() {
  local status="$1"
  local desired_label="status:$status"
  local current_label

  if jq -e --arg label "$desired_label" 'index($label) != null' <<<"$labels_json" >/dev/null; then
    return
  fi

  ensure_label "status:todo" "d4c5f9" "Work is waiting to start"
  ensure_label "status:in-progress" "fbca04" "Work is actively in progress"
  ensure_label "status:done" "0e8a16" "Work is complete"

  for current_label in "status:todo" "status:in-progress" "status:done"; do
    if jq -e --arg label "$current_label" 'index($label) != null' <<<"$labels_json" >/dev/null; then
      if [[ "$target_type" == "pr" ]]; then
        gh pr edit "$target_number" --repo "$GITHUB_REPOSITORY" --remove-label "$current_label"
      else
        gh issue edit "$target_number" --repo "$GITHUB_REPOSITORY" --remove-label "$current_label"
      fi
    fi
  done

  if [[ "$target_type" == "pr" ]]; then
    gh pr edit "$target_number" --repo "$GITHUB_REPOSITORY" --add-label "$desired_label"
  else
    gh issue edit "$target_number" --repo "$GITHUB_REPOSITORY" --add-label "$desired_label"
  fi
}

summary_file="$(mktemp)"
trap 'rm -f "$summary_file"' EXIT

printf '<!-- team-workflow-agent -->\n' >"$summary_file"
printf '## Team Workflow Summary\n\n' >>"$summary_file"
printf '_อัปเดตโดยระบบติดตามงานอัตโนมัติ ระบบนี้สรุปสถานะเท่านั้น ไม่ได้สร้างคำตอบ AI_\n\n' >>"$summary_file"
printf '> หากต้องการให้ Copilot ทำงานกับ Issue ให้เปิดเมนูผู้รับผิดชอบ (Assignees) แล้วเลือก Copilot หากเปิดใช้งานในรีโพสิตอรีนี้\n\n' >>"$summary_file"

if [[ "$target_type" == "pr" ]]; then
  pr_json="$(gh pr view "$target_number" --repo "$GITHUB_REPOSITORY" --json title,state,isDraft,author,body,baseRefName,headRefName,assignees,reviewRequests,labels,mergeable,mergedAt,updatedAt,commits,changedFiles,additions,deletions)"

  labels_json="$(jq -c '[.labels[].name]' <<<"$pr_json")"
  title="$(jq -r '.title' <<<"$pr_json")"
  state="$(jq -r '.state' <<<"$pr_json")"
  is_draft="$(jq -r '.isDraft' <<<"$pr_json")"
  author="$(jq -r '.author.login // "unknown"' <<<"$pr_json")"
  base="$(jq -r '.baseRefName' <<<"$pr_json")"
  head="$(jq -r '.headRefName' <<<"$pr_json")"
  assignees="$(jq -r 'if (.assignees | length) == 0 then "None" else [.assignees[].login] | join(", ") end' <<<"$pr_json")"
  reviewers="$(jq -r 'if (.reviewRequests | length) == 0 then "None" else [.reviewRequests[].login // .reviewRequests[].name] | join(", ") end' <<<"$pr_json")"
  labels="$(jq -r 'if (.labels | length) == 0 then "None" else [.labels[].name] | join(", ") end' <<<"$pr_json")"
  commits="$(jq -r '.commits | length' <<<"$pr_json")"
  files="$(jq -r '.changedFiles' <<<"$pr_json")"
  additions="$(jq -r '.additions' <<<"$pr_json")"
  deletions="$(jq -r '.deletions' <<<"$pr_json")"
  mergeable="$(jq -r '.mergeable // "UNKNOWN"' <<<"$pr_json")"
  updated="$(jq -r '.updatedAt' <<<"$pr_json")"

  if [[ "$state" == "MERGED" ]]; then
    status="done"
  elif [[ "$state" == "CLOSED" ]]; then
    status="done"
  elif [[ "$is_draft" == "true" ]]; then
    status="todo"
  else
    status="in-progress"
  fi

  cat >>"$summary_file" <<EOF
| Field | Value |
|---|---|
| Type | Pull Request |
| Title | ${title//|/\\|} |
| State | ${state} |
| Author | @${author} |
| Branch | \`${head}\` -> \`${base}\` |
| Assignees | ${assignees} |
| Reviewers | ${reviewers} |
| Labels | ${labels} |
| Commits / changed files | ${commits} / ${files} |
| Changes | +${additions} / -${deletions} |
| Merge status | ${mergeable} |
| Updated | ${updated} |
EOF

  set_status_label "$status"
else
  issue_json="$(gh issue view "$target_number" --repo "$GITHUB_REPOSITORY" --json title,state,author,body,assignees,labels,milestone,updatedAt,comments)"

  labels_json="$(jq -c '[.labels[].name]' <<<"$issue_json")"
  title="$(jq -r '.title' <<<"$issue_json")"
  state="$(jq -r '.state' <<<"$issue_json")"
  author="$(jq -r '.author.login // "unknown"' <<<"$issue_json")"
  assignees="$(jq -r 'if (.assignees | length) == 0 then "None" else [.assignees[].login] | join(", ") end' <<<"$issue_json")"
  labels="$(jq -r 'if (.labels | length) == 0 then "None" else [.labels[].name] | join(", ") end' <<<"$issue_json")"
  milestone="$(jq -r '.milestone.title // "None"' <<<"$issue_json")"
  comments="$(jq -r '.comments | length' <<<"$issue_json")"
  updated="$(jq -r '.updatedAt' <<<"$issue_json")"

  if [[ "$state" == "CLOSED" ]]; then
    status="done"
  elif [[ "$assignees" != "None" ]]; then
    status="in-progress"
  else
    status="todo"
  fi

  cat >>"$summary_file" <<EOF
| Field | Value |
|---|---|
| Type | Issue |
| Title | ${title//|/\\|} |
| State | ${state} |
| Author | @${author} |
| Assignees | ${assignees} |
| Labels | ${labels} |
| Milestone | ${milestone} |
| Comments | ${comments} |
| Updated | ${updated} |
EOF

  set_status_label "$status"
fi

existing_comment_id="$(
  gh api --paginate "repos/$GITHUB_REPOSITORY/issues/$target_number/comments" \
    --jq '.[] | select(.body | startswith("<!-- team-workflow-agent -->")) | .id' |
    tail -n 1
) "

existing_comment_id="${existing_comment_id//[[:space:]]/}"

if [[ -n "$existing_comment_id" ]]; then
  gh api --method PATCH "repos/$GITHUB_REPOSITORY/issues/comments/$existing_comment_id" \
    --field "body=$(cat "$summary_file")" >/dev/null
else
  gh issue comment "$target_number" --repo "$GITHUB_REPOSITORY" --body-file "$summary_file"
fi
