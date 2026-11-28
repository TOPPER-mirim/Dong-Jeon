"""Dify [2] 추출 결과(extracted)가 prompts/schema.json을 통과하는지 확인하고, 항목별로 요약한다. (T06 완료 확인용)

레포 루트에서:
  python data/scripts/validate_extracted.py 결과.json [원문.txt]

- 결과.json: Dify 실행 결과의 extracted 값을 그대로 저장한 파일 (끝 노드 출력 전체 JSON이어도 됨)
- 원문.txt (선택): 같은 실행의 source_text. 주면 근거 문장이 원문에 그대로 있는지도 센다 (T07 미리보기)
필요: pip install -r requirements.txt
"""
import json
import os
import sys

import jsonschema

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
LABELS = {"collected_items": "수집 항목", "purposes": "수집 목적", "retention": "보유 기간", "third_party": "제3자 제공",
          "outsourcing": "처리 위탁", "overseas_transfer": "국외 이전", "ads_marketing": "광고·마케팅",
          "location": "위치정보", "children_under_14": "만 14세 미만", "withdrawal": "동의 철회"}
LISTS = {"collected_items": "items", "purposes": "items", "retention": "items", "third_party": "recipients",
         "outsourcing": "contractors", "overseas_transfer": "transfers", "withdrawal": "methods"}


def load_extracted(path):
    d = json.load(open(path, encoding="utf-8"))
    # 끝 노드 출력 전체를 붙여 넣은 경우 extracted 칸을 꺼낸다 (문자열이면 한 번 더 파싱)
    if isinstance(d, dict) and "extracted" in d:
        d = d["extracted"]
    if isinstance(d, str):
        d = json.loads(d)
    return d


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    d = load_extracted(sys.argv[1])
    source = open(sys.argv[2], encoding="utf-8").read() if len(sys.argv) > 2 else None
    schema = json.load(open(os.path.join(ROOT, "prompts", "schema.json"), encoding="utf-8"))
    errors = list(jsonschema.Draft202012Validator(schema).iter_errors(d))
    print(f"앱: {d.get('app_name')} / 분류: {d.get('category')} / 입력: {d.get('source_type')}")
    print("스키마: " + ("통과" if not errors else f"실패 {len(errors)}건"))
    for e in errors[:10]:
        print(f"  - {e.json_path}: {e.message[:120]}")
    if not isinstance(d.get("fields"), dict):
        sys.exit(1)

    print("\n항목            찾음  근거  목록")
    total = hit = 0
    for k, label in LABELS.items():
        f = d["fields"].get(k) or {}
        ev = f.get("evidence") or []
        n = len(f.get(LISTS[k]) or []) if k in LISTS else "-"
        extra = ""
        if source is not None and ev:
            ok = sum(1 for e in ev if e.get("text") and e["text"] in source)
            total += len(ev)
            hit += ok
            extra = f"  원문에 그대로 있음 {ok}/{len(ev)}"
        print(f"{label:<10}  {'O' if f.get('found') else '-':^4}  {len(ev):^4}  {n!s:^4}{extra}")
    print(f"\n동의 항목 {len(d.get('consent_items') or [])}개: " +
          ", ".join(f"{c['label']}({'필수' if c['required'] else '선택'})" for c in d.get("consent_items") or []))
    if source is not None and total:
        print(f"\n근거 문장 {total}개 중 {hit}개가 원문에 글자 그대로 있음 ({hit / total:.0%}). 나머지는 T07 근거 검증이 걸러낸다.")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
