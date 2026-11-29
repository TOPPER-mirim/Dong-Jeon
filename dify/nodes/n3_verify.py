# Dify 코드 노드: [3] 근거 검증  (T07)
# 입력 변수: extracted   (String) ← [2] 추출 합치기 › output
#            source_text (String) ← [1] 입력 검사 › source_text
# 출력 변수: extracted (String, 검증한 JSON), verify_report (String, 검증 요약 JSON)
#
# LLM 판단 없이 코드로만, 근거 문장이 원문에 정말 있는지 확인한다 (환각 방지).
#   1. 정규화해서 비교: 공백·줄바꿈 제거, 전각/반각(NFKC), 따옴표, 글머리 기호, 표 구분자(|)
#      → 띄어쓰기만 다르거나 표 칸을 이어 붙인 근거도 같은 문장으로 본다
#   2. 정확히 없으면 유사도 비교: 원문의 연속 문장 1~4개와 SequenceMatcher 비율이 SIMILARITY 이상이면 인정하고,
#      근거를 **실제 원문 문장으로 바꾼다** (앱 근거 시트에는 원문이 보여야 하므로)
#      단, 부정어(않·없·아니·not …) 개수가 다르면 뜻이 뒤집힌 것이라 인정하지 않는다
#   3. 검증된 근거만 남기고 verified: true. 검증된 근거가 없는 항목은 found: false로 내리고 값도 비운다
#   4. 조항 번호(article)의 각 부분이 원문에 없으면 null
#   5. 앱에 보일 근거는 앞뒤 표 구분자(|)를 떼고 칸 사이를 " | "로 맞춘다 (비교에는 영향 없음)
# 같은 코드를 data/scripts/verify_evidence.py가 불러 쓴다 (로컬 검사용).
import json
import re
import unicodedata
from difflib import SequenceMatcher

# 유사도 임계값. 0.9: 긴 문장에서 한두 글자 틀린 것("해상도"→"해수도")은 통과, 단어가 바뀐 것은 탈락.
# 근거와 바꾼 기록은 verify_report에 남으니 실제 결과를 보며 조정한다 (docs/dify-nodes.md T07)
SIMILARITY = 0.9
MAX_WINDOW = 4  # 연속 문장 몇 개까지 이어서 비교할지
NEGATIONS = ["않", "없", "아니", "금지", "불가", "못하", "not", "never", "neither", "nor"]
QUOTES = str.maketrans({"“": '"', "”": '"', "„": '"', "‟": '"', "″": '"', "‘": "'", "’": "'", "‚": "'", "′": "'",
                        "「": '"', "」": '"', "『": '"', "』": '"'})
STRIP = re.compile(r"[\s|•·◦▪▫●○■□◆◇※\-–—_*]+")

FIELDS = ["collected_items", "purposes", "retention", "third_party", "outsourcing",
          "overseas_transfer", "ads_marketing", "location", "children_under_14", "withdrawal"]


def norm(s):
    """비교용: NFKC(전각→반각, 합자 ﬁ→fi), 따옴표 통일, 소문자, 공백·글머리·표 구분자 제거"""
    s = unicodedata.normalize("NFKC", s or "").translate(QUOTES).lower()
    return STRIP.sub("", s)


def _units(source):
    """원문을 비교 단위(문장)로 나눈다. 줄 단위로 먼저, 긴 줄은 문장 끝(. ! ? 다.)에서 다시 나눈다"""
    out = []
    for line in (source or "").split("\n"):
        line = line.strip()
        if not line:
            continue
        for sent in re.split(r"(?<=[.!?。])\s+", line):
            if sent.strip():
                out.append(sent.strip())
    return out


def _display(s):
    """앱에 보여 줄 근거: 앞뒤의 표 구분자(|)·공백을 떼고, 칸 사이 구분자는 " | " 하나로 맞춘다"""
    s = re.sub(r"\s*\|\s*", " | ", s or "")
    return re.sub(r"[ \t]{2,}", " ", s).strip(" |\t\n")


def _negations(s):
    return [s.count(n) for n in NEGATIONS]


def _fuzzy(ev_norm, units, units_norm):
    """연속 문장 1~MAX_WINDOW개와 비교해 가장 비슷한 (비율, 원문 문장)을 돌려준다"""
    L = len(ev_norm)
    best = (0.0, None)
    for i in range(len(units)):
        acc = ""
        for k in range(i, min(i + MAX_WINDOW, len(units))):
            acc += units_norm[k]
            if len(acc) > L * 1.3:
                break
            if len(acc) < L * 0.7:
                continue
            sm = SequenceMatcher(None, ev_norm, acc, autojunk=False)
            if sm.real_quick_ratio() < SIMILARITY or sm.quick_ratio() < SIMILARITY:
                continue
            r = sm.ratio()
            if r > best[0] and _negations(ev_norm) == _negations(acc):
                best = (r, " ".join(units[i:k + 1]))
    return best


def _default_field(name):
    f = {"found": False, "evidence": []}
    lists = {"collected_items": "items", "purposes": "items", "retention": "items", "third_party": "recipients",
             "outsourcing": "contractors", "overseas_transfer": "transfers", "withdrawal": "methods"}
    if name in lists:
        f[lists[name]] = []
    if name == "third_party":
        f.update({"provides": None, "has_legal_exception": False})
    if name == "location":
        f.update({"collected": None, "purpose": None, "required": None})
    if name == "children_under_14":
        f.update({"accepts_children": None, "guardian_consent": None, "method": None})
    if name == "ads_marketing":
        f.update({"personalized_ads": {"provided": None, "required": None},
                  "marketing_messages": {"provided": None, "required": None, "channels": []}})
    return f


def _article_ok(article, source_norm):
    parts = [norm(p) for p in str(article).split()]
    parts = [p for p in parts if p]
    return bool(parts) and all(p in source_norm for p in parts)


def verify(extracted, source_text):
    """검증한 extracted와 보고서(dict)를 돌려준다"""
    source_norm = norm(source_text)
    units = _units(source_text)
    units_norm = [norm(u) for u in units]
    report = {"exact": 0, "fuzzy": 0, "dropped": 0, "article_removed": 0, "downgraded": [], "replaced": [], "dropped_texts": []}
    fields = extracted.get("fields") or {}
    for name in FIELDS:
        f = fields.get(name)
        if not isinstance(f, dict):
            continue
        kept = []
        for ev in f.get("evidence") or []:
            text = ev.get("text") or ""
            ev_norm = norm(text)
            item = None
            if ev_norm and ev_norm in source_norm:
                item = {"text": _display(text), "article": ev.get("article")}
                report["exact"] += 1
            elif ev_norm:
                ratio, orig = _fuzzy(ev_norm, units, units_norm)
                if orig is not None and ratio >= SIMILARITY:
                    item = {"text": _display(orig), "article": ev.get("article")}
                    report["fuzzy"] += 1
                    report["replaced"].append({"field": name, "llm": text[:80], "source": _display(orig)[:80], "ratio": round(ratio, 3)})
            if item is None:
                report["dropped"] += 1
                report["dropped_texts"].append({"field": name, "text": text[:80]})
                continue
            if item["article"] is not None and not _article_ok(item["article"], source_norm):
                item["article"] = None
                report["article_removed"] += 1
            item["verified"] = True
            if all(norm(k["text"]) != norm(item["text"]) for k in kept):
                kept.append(item)
        if f.get("found") and not kept:
            fields[name] = _default_field(name)
            report["downgraded"].append(name)
        else:
            f["evidence"] = kept
    return extracted, report


def main(extracted: str, source_text: str) -> dict:
    d = json.loads(extracted)
    d, report = verify(d, source_text)
    return {"extracted": json.dumps(d, ensure_ascii=False), "verify_report": json.dumps(report, ensure_ascii=False)}
