"""비교 문구 규칙(T13) 테스트. 레포 루트에서: python data/scripts/test_compare.py
앱(T23)을 구현할 때 같은 입력으로 같은 출력이 나오는지 이 표로 확인한다."""
import copy
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import compare as cp  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
ok = json.load(open(os.path.join(ROOT, "docs", "mock", "result_ok.json"), encoding="utf-8"))
AVG = {"shopping": {"app_count": 6, "collected_item_count": 9.0, "third_party_count": 1.2}}
results = []


def case(name, cond):
    results.append((name, bool(cond)))


# 디자인 예시 (Figma 56:1398): OO마켓 18개·3곳 vs 쇼핑 평균 9·1.2
c = cp.compare(ok, AVG)
items, tp = c["cards"]
more = copy.deepcopy(ok)
more["metrics"] = {"collected_item_count": 12, "third_party_count": 5}
case("디자인: 수집 항목 18 vs 9 → '평균의 2배', 표시 '18개'·'9개'",
     items["badge"] == "평균의 2배" and items["value_text"] == "18개" and items["avg_text"] == "9개")
case("디자인: 제3자 3 vs 1.2 → '평균보다 많아요' (2.5배라 배수 아님), 표시 '3곳'·'1.2곳'",
     tp["badge"] == "평균보다 많아요" and tp["value_text"] == "3곳" and tp["avg_text"] == "1.2곳")
case("디자인: 한 줄 요약 '이 앱은 쇼핑 앱 평균보다 수집하는 항목이 2배 많아요.'",
     c["headline"] == "이 앱은 쇼핑 앱 평균보다 수집하는 항목이 2배 많아요.")
case("디자인: 막대는 큰 값이 전체 길이 (18 = 1, 9 = 0.5)", items["bar_value"] == 1 and items["bar_avg"] == 0.5)
case("요약 지표 고르기: 제3자(2.5배, 많아요)가 평균에서 더 멀어도 'N배'로 말할 수 있는 수집 항목을 먼저",
     cp._gap(3, 1.2) > cp._gap(18, 9) and c["headline"].startswith("이 앱은 쇼핑 앱 평균보다 수집하는"))

case("둘 다 '많아요'면 평균에서 더 먼 지표 (수집 12/9=1.3배 vs 제3자 5/1.2=4.2배 → 제3자)",
     cp.compare(more, AVG)["headline"] == "이 앱은 쇼핑 앱 평균보다 정보를 주는 회사가 많아요.")

# 배지 경계값
for v, a, want in [(18, 9, "평균의 2배"), (30, 10, "평균의 3배"), (19.5, 10, "평균의 2배"), (20.6, 10, "평균보다 많아요"),
                   (25, 10, "평균보다 많아요"), (12, 10, "평균보다 많아요"), (11.9, 10, "평균과 비슷해요"),
                   (10, 10, "평균과 비슷해요"), (8.1, 10, "평균과 비슷해요"), (8, 10, "평균보다 적어요"),
                   (0, 1.2, "평균보다 적어요"), (0, 0, "평균과 비슷해요"), (2, 0, "평균보다 많아요")]:
    case(f"배지: {v} vs {a} → {want}", cp.badge(v, a)[1] == want)
for x, want in [(9.0, "9"), (1.2, "1.2"), (1.25, "1.3"), (9.04, "9"), (0, "0")]:
    case(f"평균 표시: {x} → {want}", cp.fmt(x) == want)

# 비교하지 않는 경우
c = cp.compare(ok, {"shopping": {"app_count": 2, "collected_item_count": 9.0, "third_party_count": 1.2}})
case("평균에 들어간 앱이 3개 미만이면 비교하지 않음", not c["comparable"] and c["cards"] == [])
etc = copy.deepcopy(ok)
etc["category"] = "etc"
case("카테고리 기타(etc)는 비교하지 않음", not cp.compare(etc, AVG)["comparable"])
case("catalog에 그 카테고리 평균이 없으면 비교하지 않음", not cp.compare(ok, {})["comparable"])

# 약관에서 못 찾은 지표
no_tp = copy.deepcopy(ok)
no_tp["extracted"]["fields"]["third_party"]["found"] = False
no_tp["metrics"]["third_party_count"] = 0
c = cp.compare(no_tp, AVG)
case("제3자 제공을 못 찾았으면 그 카드는 '약관에서 찾을 수 없어요'(0을 '적어요'로 보이지 않게), 요약은 다른 지표로",
     c["cards"][1]["value_text"] == "약관에서 찾을 수 없어요" and c["cards"][1]["badge"] is None
     and c["headline"] == "이 앱은 쇼핑 앱 평균보다 수집하는 항목이 2배 많아요.")
both = copy.deepcopy(no_tp)
both["extracted"]["fields"]["collected_items"]["found"] = False
case("두 지표 모두 못 찾았으면 비교하지 않음 (카드는 '찾을 수 없어요'로 둘 다 있음)",
     not cp.compare(both, AVG)["comparable"] and len(cp.compare(both, AVG)["cards"]) == 2)
sim = copy.deepcopy(ok)
sim["metrics"] = {"collected_item_count": 9, "third_party_count": 1}
case("둘 다 비슷하면 '이 앱은 쇼핑 앱 평균과 비슷해요.'",
     cp.compare(sim, AVG)["headline"] == "이 앱은 쇼핑 앱 평균과 비슷해요.")
few = copy.deepcopy(ok)
few["metrics"] = {"collected_item_count": 4, "third_party_count": 1}
case("수집 항목 4 vs 9 → 요약 '…수집하는 항목이 적어요.'",
     cp.compare(few, AVG)["headline"] == "이 앱은 쇼핑 앱 평균보다 수집하는 항목이 적어요.")

fails = [n for n, ok_ in results if not ok_]
for n, ok_ in results:
    print(("통과 " if ok_ else "실패 ") + n)
print(f"{len(results) - len(fails)}/{len(results)} 통과")
sys.exit(1 if fails else 0)
