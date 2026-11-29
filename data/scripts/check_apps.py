"""data/apps.csv의 처리방침 URL이 실제로 열리고 처리방침 본문이 있는지 확인한다 (T10 완료 조건).

레포 루트에서:
  python data/scripts/check_apps.py            # 전체
  python data/scripts/check_apps.py kakaotalk  # 일부만

- fetch=local 앱: 이 컴퓨터에서 열어 본다 (일괄 분석과 같은 코드, policy_fetch.py)
- fetch=file 앱: data/policies/<app_id>.txt가 있는지, 길이와 처리방침 단어를 본다
- fetch=dify 앱: 이 컴퓨터에서 열리면 확인하고, 막혀 있으면 "Dify에서 확인"으로 표시
마지막에 카테고리별 준비된 앱 수(목표 5개 이상)를 보여 준다.
"""
import concurrent.futures as cf
import csv
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import policy_fetch as pf  # noqa: E402

APPS = os.path.join(pf.ROOT, "data", "apps.csv")
POLICIES = os.path.join(pf.ROOT, "data", "policies")
CATEGORIES = ["sns", "shopping", "game", "study"]


def read_apps():
    with open(APPS, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def check_file(app_id):
    path = os.path.join(POLICIES, f"{app_id}.txt")
    if not os.path.exists(path):
        return {"ok": False, "why": f"data/policies/{app_id}.txt 없음"}
    text = pf.check.normalize(open(path, encoding="utf-8").read())
    ko = sum(1 for k in pf.check.POLICY_KEYWORDS if k in text)
    en = sum(1 for k in pf.check.POLICY_KEYWORDS_EN if k in text.lower())
    ok = len(text) >= pf.MIN_CHARS and max(ko, en) >= pf.check.MIN_KEYWORDS and len(text) <= pf.check.MAX_CHARS
    return {"ok": ok, "chars": len(text), "ko": ko, "en": en, "why": "" if ok else f"{len(text)}자, 단어 {max(ko, en)}개"}


def check(app):
    if app["fetch"] == "file":
        return app, check_file(app["app_id"])
    _, info = pf.fetch(app["policy_url"])
    if app["fetch"] == "dify" and not info["ok"]:
        why = "이 컴퓨터에서 막힘" if info.get("blocked") else f"이 컴퓨터에서 안 열림 ({info['why'][:40]})"
        info = {"ok": None, "why": why + " → 일괄 분석 때 Dify에서 확인"}
    return app, info


def main():
    apps = read_apps()
    if sys.argv[1:]:
        apps = [a for a in apps if a["app_id"] in sys.argv[1:]]
    ready = {c: 0 for c in CATEGORIES}
    pending = {c: 0 for c in CATEGORIES}
    with cf.ThreadPoolExecutor(8) as ex:
        for app, info in ex.map(check, apps):
            mark = "✅" if info["ok"] else ("❔" if info["ok"] is None else "❌")
            stat = f"{info.get('chars', 0):>6}자 한{info.get('ko', 0):>2} 영{info.get('en', 0):>2}" if "chars" in info else " " * 18
            print(f"{mark} {app['app_id']:13} {app['category']:8} {app['fetch']:5} {stat} {info.get('why', '')}")
            if info["ok"]:
                ready[app["category"]] = ready.get(app["category"], 0) + 1
            elif info["ok"] is None:
                pending[app["category"]] = pending.get(app["category"], 0) + 1
    print("\n카테고리별 준비됨 (목표 5개 이상, ❔ = Dify에서 확인할 것)")
    for c in CATEGORIES:
        print(f"  {c:8} ✅ {ready[c]}  ❔ {pending[c]}  {'OK' if ready[c] >= 5 else ('Dify 확인 필요' if ready[c] + pending[c] >= 5 else '부족')}")
    total = sum(ready.values())
    print(f"  합계 ✅ {total}  (목표 30개 이상)")


if __name__ == "__main__":
    main()
