"""T07 근거 검증을 로컬에서 돌린다. 로직은 Dify 코드 노드와 같은 파일(dify/nodes/n3_verify.py)을 그대로 불러 쓴다.

레포 루트에서:
  python data/scripts/verify_evidence.py 추출결과.json 원문.txt [-o 저장할파일.json]

- 추출결과.json: [2] 추출 결과(extracted) JSON. 끝 노드 출력 전체({"extracted": "..."})여도 됨
- 원문.txt: 같은 실행의 source_text
근거가 몇 개 그대로/비슷하게 맞았는지, 버려진 근거, 원문 문장으로 바뀐 근거, '찾지 못함'으로 내려간 항목을 보여 준다.
테스트는 dify/nodes/test_nodes.py의 "근거 검증" 부분.
"""
import importlib.util
import json
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
_spec = importlib.util.spec_from_file_location("n3_verify", os.path.join(ROOT, "dify", "nodes", "n3_verify.py"))
n3 = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(n3)


def main():
    args = [a for a in sys.argv[1:] if a != "-o"]
    out = sys.argv[sys.argv.index("-o") + 1] if "-o" in sys.argv else None
    if out:
        args.remove(out)
    if len(args) < 2:
        print(__doc__)
        sys.exit(2)
    d = json.load(open(args[0], encoding="utf-8"))
    if isinstance(d, dict) and "extracted" in d:
        d = d["extracted"]
    if isinstance(d, str):
        d = json.loads(d)
    source = open(args[1], encoding="utf-8").read()
    d, rep = n3.verify(d, source)
    total = rep["exact"] + rep["fuzzy"] + rep.get("abridged", 0) + rep["dropped"]
    print(f"근거 {total}개: 그대로 {rep['exact']} / 비슷해서 원문으로 바꿈 {rep['fuzzy']}"
          f" / 중간 생략이라 원문으로 바꿈 {rep.get('abridged', 0)} / 버림 {rep['dropped']}"
          f" / 조항 번호 지움 {rep['article_removed']}")
    if rep.get("auto_evidence"):
        print("근거를 빠뜨려 원문에서 찾아 채운 항목: " + ", ".join(rep["auto_evidence"]))
    for r in rep["replaced"]:
        print(f"  바꿈 [{r['field']}] {r['ratio']}\n     LLM : {r['llm']}\n     원문: {r['source']}")
    for r in rep["dropped_texts"]:
        print(f"  버림 [{r['field']}] {r['text']}")
    if rep["downgraded"]:
        print("찾지 못함으로 내린 항목: " + ", ".join(rep["downgraded"]))
    if out:
        json.dump(d, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
        print(f"저장: {out}")


if __name__ == "__main__":
    main()
