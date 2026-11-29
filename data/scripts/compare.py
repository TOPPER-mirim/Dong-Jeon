"""동종 앱 비교 탭 문구 규칙의 참고 구현 (T13). 규칙 설명은 docs/compare-rules.md.

앱(T23, Flutter)은 이 파일과 같은 규칙으로 구현한다. 테스트: python data/scripts/test_compare.py
입력: 결과 JSON(docs/api.md 3절) + catalog의 category_avg (T14).
"""
import math

CATEGORY_NAME = {"sns": "SNS", "shopping": "쇼핑", "game": "게임", "study": "학습", "etc": "기타"}
MIN_APPS = 3  # 카테고리 평균에 들어간 앱이 이보다 적으면 비교하지 않음

# 지표별 화면 문구. field = 그 지표의 근거 항목 (못 찾았으면 "약관에서 찾을 수 없어요")
METRICS = [
    {"key": "collected_item_count", "field": "collected_items", "title": "수집 항목 수", "unit": "개",
     "subject": "수집하는 항목이"},
    {"key": "third_party_count", "field": "third_party", "title": "제 3자 제공 업체 수", "unit": "곳",
     "subject": "정보를 주는 회사가"},
]

# 배지 경계값 (값 ÷ 평균)
MULTIPLE_MIN = 1.95      # 이 이상이고
MULTIPLE_TOLERANCE = 0.05  # 정수와 이만큼 이내면 "평균의 N배" (18÷9=2.0 → 2배, 3÷1.2=2.5 → 많아요)
MORE_MIN = 1.2           # 이 이상이면 "평균보다 많아요"
LESS_MAX = 0.8           # 이 이하면 "평균보다 적어요", 그 사이는 "평균과 비슷해요"


def fmt(x):
    """평균 표시: 소수 첫째 자리, .0이면 정수 (9.0 → "9", 1.25 → "1.3")"""
    v = round(float(x) + 1e-9, 1)
    return str(int(v)) if v == int(v) else f"{v:.1f}"


def badge(value, avg):
    """(kind, 문구, 배수 또는 None). kind: multiple / more / similar / less"""
    if avg <= 0:
        return ("similar", "평균과 비슷해요", None) if value <= 0 else ("more", "평균보다 많아요", None)
    r = value / avg
    n = round(r)
    if r >= MULTIPLE_MIN and round(abs(r - n), 6) <= MULTIPLE_TOLERANCE:
        return "multiple", f"평균의 {n}배", n
    if r >= MORE_MIN:
        return "more", "평균보다 많아요", None
    if r <= LESS_MAX:
        return "less", "평균보다 적어요", None
    return "similar", "평균과 비슷해요", None


# 한 줄 요약에 쓸 지표 고르기: "N배"로 말할 수 있는 지표 → 많아요·적어요 → 비슷해요 순, 같은 순위면 평균에서 먼 것
# (디자인: 수집 항목 2배와 제3자 2.5배(많아요) 중 "수집하는 항목이 2배 많아요"를 고름)
KIND_RANK = {"multiple": 3, "more": 2, "less": 2, "similar": 1}


def _gap(value, avg):
    """평균에서 얼마나 먼지. 배수 기준이라 2배와 1/2배가 같은 거리"""
    if avg <= 0:
        return math.inf if value > 0 else 0.0
    if value <= 0:
        return math.inf
    return abs(math.log(value / avg))


def compare(result, category_avg):
    """비교 탭에 필요한 값. comparable=False면 화면은 "비교할 앱이 없어요"."""
    cat = result.get("category")
    name = CATEGORY_NAME.get(cat, "기타")
    avg = (category_avg or {}).get(cat)
    out = {"category": cat, "category_name": name, "comparable": False, "headline": None, "cards": []}
    if cat == "etc" or not avg or (avg.get("app_count") or 0) < MIN_APPS:
        return out
    fields = (result.get("extracted") or {}).get("fields") or {}
    best = None
    for m in METRICS:
        a = avg.get(m["key"])
        found = bool((fields.get(m["field"]) or {}).get("found"))
        card = {"metric": m["key"], "title": m["title"], "unit": m["unit"], "found": found, "avg": a,
                "avg_text": None if a is None else fmt(a) + m["unit"]}
        if not found or a is None:
            card.update(value=None, value_text="약관에서 찾을 수 없어요", badge=None, badge_kind=None,
                        bar_value=None, bar_avg=None)
            out["cards"].append(card)
            continue
        v = result["metrics"][m["key"]]
        kind, text, n = badge(v, a)
        top = max(v, a) or 1
        card.update(value=v, value_text=f"{v}{m['unit']}", badge=text, badge_kind=kind,
                    bar_value=round(v / top, 3), bar_avg=round(a / top, 3))
        out["cards"].append(card)
        score = (KIND_RANK[kind], n or 0, _gap(v, a))
        if best is None or score > best[0]:  # 완전히 같으면 앞 지표(수집 항목)
            best = (score, m, kind, n)
    if best is None:
        return out
    out["comparable"] = True
    _, m, kind, n = best
    if kind == "multiple":
        out["headline"] = f"이 앱은 {name} 앱 평균보다 {m['subject']} {n}배 많아요."
    elif kind == "more":
        out["headline"] = f"이 앱은 {name} 앱 평균보다 {m['subject']} 많아요."
    elif kind == "less":
        out["headline"] = f"이 앱은 {name} 앱 평균보다 {m['subject']} 적어요."
    else:
        out["headline"] = f"이 앱은 {name} 앱 평균과 비슷해요."
    return out
