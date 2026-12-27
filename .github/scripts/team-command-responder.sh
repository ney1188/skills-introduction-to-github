#!/usr/bin/env bash

set -euo pipefail

issue_number="${1:-}"

if [[ -z "$issue_number" || -z "${GITHUB_REPOSITORY:-}" || -z "${COMMENT_BODY:-}" || -z "${GITHUB_ACTOR:-}" ]]; then
  echo "Usage: team-command-responder.sh <issue-number>" >&2
  exit 1
fi

if [[ "${GITHUB_ACTOR}" == "copilot-swe-agent[bot]" || "${GITHUB_ACTOR}" == "github-actions[bot]" ]]; then
  exit 0
fi

trimmed="$(printf '%s' "$COMMENT_BODY" | sed '1s/^[[:space:]]*//' | sed 's/[[:space:]]*$//' | tr -d '\r')"

is_command=false
case "$trimmed" in
  ทีม:*|สั่งงาน:*|ให้ทีมทำ:*|@copilot*)
    is_command=true
    ;;
esac

if [[ "$is_command" != "true" ]]; then
  exit 0
fi

issue_author="$(gh api "repos/$GITHUB_REPOSITORY/issues/$issue_number" --jq '.user.login')"

allowed=false
if [[ "$issue_author" == "$GITHUB_ACTOR" ]]; then
  allowed=true
else
  permission="$(gh api "repos/$GITHUB_REPOSITORY/collaborators/$GITHUB_ACTOR/permission" --jq '.permission')"
  case "$permission" in
    admin|maintain|write)
      allowed=true
      ;;
  esac
fi

if [[ "$allowed" != "true" ]]; then
  gh issue comment "$issue_number" --repo "$GITHUB_REPOSITORY" --body \
    "<!-- ai-team-command-ack -->
ขออภัย @${GITHUB_ACTOR} ไม่มีสิทธิ์สั่งทีม Agent ใน Issue นี้"
  exit 0
fi

ensure_label() {
  local name="$1"
  local color="$2"
  local description="$3"
  if ! gh label view "$name" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
    gh label create "$name" --repo "$GITHUB_REPOSITORY" --color "$color" --description "$description"
  fi
}

ensure_label "กำลังดำเนินงาน" "1d76db" "แผนได้รับอนุมัติและกำลังดำเนินงาน"

existing_labels="$(gh issue view "$issue_number" --repo "$GITHUB_REPOSITORY" --json labels --jq '[.labels[].name]')"
for label in "รออนุมัติ" "รอตรวจผล" "เสร็จสิ้น" "ยกเลิก"; do
  if jq -e --arg label "$label" 'index($label) != null' <<<"$existing_labels" >/dev/null; then
    gh issue edit "$issue_number" --repo "$GITHUB_REPOSITORY" --remove-label "$label" >/dev/null 2>&1 || true
  fi
done
gh issue edit "$issue_number" --repo "$GITHUB_REPOSITORY" --add-label "กำลังดำเนินงาน"

agent_assigned=false
if gh issue edit "$issue_number" --repo "$GITHUB_REPOSITORY" --add-assignee "copilot-swe-agent[bot]" >/dev/null 2>&1; then
  agent_assigned=true
fi

if [[ "$agent_assigned" == "true" ]]; then
  message=$'<!-- ai-team-command-ack -->
**ทีมรับคำสั่งแล้ว**

ผู้สั่งงาน: @'"${GITHUB_ACTOR}"$'
สถานะ: กำลังดำเนินงาน

คำสั่งของคุณถูกส่งให้ Copilot coding agent แล้ว ทีมจะประมวลผลและตอบกลับใน Issue นี้อีกครั้ง'
else
  message=$'<!-- ai-team-command-ack -->
**ทีมรับคำสั่งแล้ว**

ผู้สั่งงาน: @'"${GITHUB_ACTOR}"$'
สถานะ: กำลังดำเนินงาน

ระบบรับคำสั่งและอัปเดตสถานะแล้ว ยังไม่สามารถมอบหมาย Copilot coding agent ได้อัตโนมัติในขณะนี้ กรุณาเลือก **Copilot** ในช่องผู้รับผิดชอบ (Assignees)'
fi

gh issue comment "$issue_number" --repo "$GITHUB_REPOSITORY" --body "$message"
