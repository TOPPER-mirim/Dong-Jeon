"""신호등 판정 (T08). 로직은 Dify 코드 노드와 같은 파일(dify/nodes/n3_judge.py)을 그대로 불러 쓴다.

test_judge.py, build_mocks.py, check_contract.py가 `import judge`로 쓴다 (judge.judge, judge.judge_field, judge.RULES …).
레포 루트에서 직접 실행하면 추출 결과 하나를 판정해 보여 준다:
  python data/scripts/judge.py 추출결과.json
"""
import importlib.util
import json
import os
import sys

_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
_spec = importlib.util.spec_from_file_location("n3_judge", os.path.join(_ROOT, "dify", "nodes", "n3_judge.py"))
_mod = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_mod)
globals().update({k: v for k, v in vars(_mod).items() if not k.startswith("__")})

if __name__ == "__main__":
    d = json.load(open(sys.argv[1], encoding="utf-8"))
    if isinstance(d, dict) and "extracted" in d:  # 끝 노드 출력 전체를 넣어도 됨
        d = d["extracted"]
    if isinstance(d, str):
        d = json.loads(d)
    print(json.dumps(_mod.judge(d), ensure_ascii=False, indent=2))
