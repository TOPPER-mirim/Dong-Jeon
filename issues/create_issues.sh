#!/usr/bin/env bash
# issues/*.md 를 GitHub 이슈로 등록합니다.
# 같은 [Txx]로 시작하는 이슈가 이미 있으면 새로 만들지 않고 건너뜁니다.
#
# 사용법:
#   ./issues/create_issues.sh OWNER/REPO            # 없는 이슈만 새로 등록 (이미 있는 이슈는 그대로 둠)
#   ./issues/create_issues.sh OWNER/REPO --update   # 이미 있는 이슈는 제목·본문·라벨을 파일 내용으로 덮어쓰기
#
# 필요: gh CLI 로그인 (gh auth login)
set -euo pipefail

REPO="${1:?사용법: ./issues/create_issues.sh OWNER/REPO [--update]}"
MODE="${2:-}"
DIR="$(cd "$(dirname "$0")" && pwd)"   # 이 스크립트가 있는 issues/ 폴더

# 라벨 생성 (이미 있으면 덮어씀)
gh label create ai-workflow --color 7057ff --description "Dify 워크플로우" -R "$REPO" --force
gh label create prompt      --color d4c5f9 --description "프롬프트·few-shot" -R "$REPO" --force
gh label create contract    --color b60205 --description "다른 작업이 의존하는 계약 파일" -R "$REPO" --force
gh label create integration --color 0e8a16 --description "앱·Dify·시트 연동" -R "$REPO" --force
gh label create data        --color fbca04 --description "구글 시트·데이터" -R "$REPO" --force
gh label create eval        --color f9d0c4 --description "정확도 평가" -R "$REPO" --force
gh label create app         --color 1d76db --description "Flutter 앱" -R "$REPO" --force
gh label create docs        --color c5def5 --description "문서" -R "$REPO" --force
gh label create spike       --color ededed --description "조사·결정" -R "$REPO" --force
gh label create ui          --color bfdadc --description "Figma 화면 구현" -R "$REPO" --force
gh label create floating    --color 5319e7 --description "플로팅 버튼·캡처·녹화" -R "$REPO" --force
gh label create optional    --color cccccc --description "시간 남으면" -R "$REPO" --force

# 마일스톤(작업 묶음) 생성. 이미 있으면 건너뜀. 설명은 docs/bundles.md 참고
EXISTING_MS=$(gh api "repos/$REPO/milestones?state=all&per_page=100" --jq '.[].title')
for ms in $(sed -n 's/^milestone: "\(.*\)"$/\1/p' "$DIR"/T*.md | sort -u | tr ' ' '\001'); do
  ms=$(printf '%s' "$ms" | tr '\001' ' ')
  if ! printf '%s\n' "$EXISTING_MS" | grep -qxF "$ms"; then
    echo "마일스톤 생성: $ms"
    gh api "repos/$REPO/milestones" -f title="$ms" >/dev/null
  fi
done

# 이미 있는 이슈 목록 (번호<TAB>제목), 닫힌 이슈 포함
EXISTING=$(gh issue list -R "$REPO" --state all --limit 500 --json number,title --jq '.[] | "\(.number)\t\(.title)"')

for f in $(ls "$DIR"/T*.md | sort); do
  id=$(basename "$f" .md)                       # 예: T05
  title=$(sed -n 's/^title: "\(.*\)"$/\1/p' "$f" | head -1)
  labels=$(sed -n 's/^labels: "\(.*\)"$/\1/p' "$f" | head -1)
  milestone=$(sed -n 's/^milestone: "\(.*\)"$/\1/p' "$f" | head -1)
  body=$(awk 'BEGIN{n=0} /^---$/{n++; next} n>=2{print}' "$f")
  num=$(printf '%s\n' "$EXISTING" | awk -F'\t' -v p="[$id]" 'index($2,p)==1{print $1; exit}')

  if [ -n "$num" ]; then
    if [ "$MODE" = "--update" ]; then
      echo "수정: #$num $title"
      # 기존 라벨은 유지하고 파일의 라벨을 추가
      gh issue edit "$num" -R "$REPO" --title "$title" --body "$body" --add-label "$labels" --milestone "$milestone" >/dev/null
    else
      echo "본문 유지, 마일스톤만 지정: #$num $title"
      gh issue edit "$num" -R "$REPO" --milestone "$milestone" >/dev/null
    fi
  else
    echo "등록: $title"
    gh issue create -R "$REPO" --title "$title" --label "$labels" --milestone "$milestone" --body "$body" >/dev/null
  fi
done

echo "완료"
