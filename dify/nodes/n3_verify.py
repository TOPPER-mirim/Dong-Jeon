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
#   2-1. 그래도 없으면 원문 한 문장에서 중간만 생략한 인용인지 본다 (생략 부분에 부정어가 없을 때만) → 원문 문장으로 바꿈
#   3-1. LLM이 근거를 아예 빠뜨린 항목(found true, evidence [])은 값에 나온 이름(제공받는 자 등)으로 원문 문장을 찾아 근거로 쓴다
#   3-2. 항목(탈퇴 후 보관 기록, 제공받는 자, 수탁자, 해외로 받는 곳)마다 근거가 하나는 있게, 이름이 든 원문 줄을 더한다
#   3-3. 원문에 "IP·SIM으로 대략적 위치", "위치 서비스를 꺼도 수집", "자동 수집 목록에 위치정보"가 있으면
#        위치정보를 필수로 고친다 (동의 없이 자동 수집 = 필수, docs/golden-guide.md 필수 판단 기준. LLM이 계속 놓쳐서 코드로)
#   3-4. 보유 기간: 근거에 "약관 위반으로 정지·삭제된 계정의 정보를 보관"이 있는데 항목으로 안 만들었으면 항목을 더한다
#   3-5. 맞춤형 광고가 필수(끌 수 없음)로 나왔으면, 필수 여부를 비워 둔 광고 목적도 필수로 맞춘다 (같은 사실이라 두 칸이 달라선 안 됨)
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
ABRIDGED_MIN = 20  # 중간 생략 인용으로 인정할 최소 글자 수 (정규화 후)
AUTO_EVIDENCE_MAX = 600  # 근거를 자동으로 찾을 때 이보다 긴 문장(표 한 덩어리 등)은 쓰지 않음
AUTO_EVIDENCE_MIN = 20  # 이보다 짧은 줄(소제목 등)도 쓰지 않음
NEGATIONS = ["않", "없", "아니", "금지", "불가", "못하", "not", "never", "neither", "nor"]
QUOTES = str.maketrans({"“": '"', "”": '"', "„": '"', "‟": '"', "″": '"', "‘": "'", "’": "'", "‚": "'", "′": "'",
                        "「": '"', "」": '"', "『": '"', "』": '"'})
STRIP = re.compile(r"[\s|•·◦▪▫●○■□◆◇※\-–—_*]+")

# 3-3 자동 수집 위치. 한 문장 안에서 찾는다. [^.,]: 쉼표로 나열된 목록("IP주소, 쿠키, 서비스 이용 기록, 위치정보")에 우연히 걸리지 않게
AUTO_LOCATION = [
    r"(IP|SIM)[^.,]{0,40}(기반|이용|사용|통해|추정|추측|추론)[^.,]{0,30}(대략|위치)",  # IP 주소를 이용해 대략적인 위치를 추측
    # 대략적인 위치 데이터(예: IP 주소)를 수집합니다 (테무). '수집'이 있어야: "대략적인 위치 정보(예: IP 주소…)일 수 있습니다"처럼
    # 위치 데이터의 종류만 설명하는 문장(마인크래프트)은 자동 수집이라고 볼 수 없어 필수 여부 '모름' (2026-12-11, golden-guide 예시)
    r"대략적?인?\s*(위치|지역)[^.]{0,40}(IP|SIM)[^.]{0,40}수집",
    r"위치[^.]{0,40}(꺼져\s*있는\s*경우에도|해제된\s*경우에도|허가하고\s*있지\s*않은\s*경우에\s*(있어서\s*)?도|끄더라도|끈\s*경우에도)",
    r"(서비스\s*이용\s*(내역|과정)|자동으로\s*(수집|생성|기록))[^.]{0,300}IP\s*주소[^.]{0,300}위치\s*정보",  # 자동 수집 목록에 위치정보
]
# 걸려도 자동 수집이 아닌 문장: 다른 회사에서 받는 정보, 맞춤형 광고 설정(선택), 보관 기간 설명, IP 설명 문장
AUTO_LOCATION_EXCLUDE = r"파트너로부터|제휴사로부터|\[맞춤형|광고\s*설정|보관합니다|보관하며|식별하기 위해"
AUTO_LOCATION_ITEM = "대략적인 위치 (IP 주소 등으로 추정)"
MAX_EVIDENCE = 3

# 3-4 계정이 끝난 뒤에도 회사 사정으로 보관한다는 문장 (한 문장 안에 이유 + 계정이 끝남 + 보관)
KEEP_REASON = r"위반|남용|오용|부정\s*이용"
KEEP_ENDED = r"정지|차단|비활성화|제거|삭제된|삭제\s*후|탈퇴|해지"
KEEP_VERB = r"(보관|보유|보존)(할\s*수|합니다|하고|될\s*수|됩니다|해요)"
KEEP_ITEM = "약관을 위반한 계정의 정보"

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


def _abridged(ev_norm, units, units_norm):
    """원문 한 문장(또는 이어진 두 문장)에서 **중간만 생략한** 인용인지. 맞으면 원문 문장을, 아니면 None.
    - 근거 글자의 95% 이상이 그 문장 안에 순서대로 있고, 이어진 덩어리가 3개 이하
    - 생략된 부분에 부정어가 있으면 인정하지 않는다 (뜻이 뒤집힐 수 있음)
    무신사 2026-11-30: "정보주체는 (언제든지 … 삭제할 수 있으며,) "회원탈퇴"를 통해 … 철회할 수 있습니다." """
    if len(ev_norm) < ABRIDGED_MIN:
        return None
    head, tail = ev_norm[:4], ev_norm[-4:]
    for width in (1, 2):  # 한 문장 안에서 먼저 찾고, 없으면 이어진 두 문장
        for i in range(len(units) - width + 1):
            k = i + width - 1
            cand = "".join(units_norm[i:k + 1])
            if head not in cand or tail not in cand or len(cand) > len(ev_norm) * 4:
                continue
            blocks = [b for b in SequenceMatcher(None, ev_norm, cand, autojunk=False).get_matching_blocks() if b.size]
            big = [b for b in blocks if b.size >= 5]
            covered = sum(b.size for b in big)
            if covered < len(ev_norm) * 0.95 or len(big) > 3:
                continue
            kept_mask = [False] * len(cand)
            for b in big:
                for j in range(b.b, b.b + b.size):
                    kept_mask[j] = True
            first, last = big[0].b, big[-1].b + big[-1].size
            omitted = "".join(c for j, c in enumerate(cand[first:last], first) if not kept_mask[j])
            if any(n in omitted for n in NEGATIONS):
                continue
            return " ".join(units[i:k + 1])
    return None


# 근거를 빠뜨린 항목(found true, evidence [])에서 원문 근거를 찾을 때 쓰는 단서
FIELD_KEYWORDS = {
    "collected_items": ["수집", "collect"], "purposes": ["목적", "purpose"], "retention": ["보유", "보관", "파기", "retain"],
    "third_party": ["제3자", "제 3자", "제공받는", "third part", "share"], "outsourcing": ["위탁", "수탁", "service provider"],
    "overseas_transfer": ["국외", "해외", "transfer"], "ads_marketing": ["맞춤형 광고", "광고성 정보", "advertis"],
    "location": ["위치", "location"], "children_under_14": ["14세", "아동", "children"], "withdrawal": ["철회", "탈퇴", "withdraw"],
}
NAME_KEYS = {"third_party": ("recipients", "name"), "outsourcing": ("contractors", "name"),
             "overseas_transfer": ("transfers", "recipient"), "withdrawal": ("methods", "detail"),
             "collected_items": ("items", "name"), "purposes": ("items", "purpose"), "retention": ("items", "data")}


def _names(name, f):
    """항목 값에서 원문에 그대로 나올 법한 이름들 (제공받는 자, 수탁자, 메뉴 경로 등)"""
    lst, key = NAME_KEYS.get(name, (None, None))
    out = []
    for x in (f.get(lst) or []) if lst else []:
        v = x.get(key) if isinstance(x, dict) else None
        if isinstance(v, str):
            for part in re.split(r"[,·/>()]| 및 ", v):
                p = norm(part)
                if len(p) >= 2 and p not in out:
                    out.append(p)
    return out


def _find_evidence(name, f, units, units_norm):
    """LLM이 근거를 빠뜨린 항목의 근거를 원문에서 찾는다 (최대 2문장). 원문 문장 그대로라 환각이 아니다.
    값에 나온 이름(제공받는 자 등)이 들어 있는 문장을 고르고, 같으면 항목 단서어(제3자·위탁 …)가 있는 문장을 앞에 둔다.
    이름이 없는 항목은 단서어가 있는 첫 문장."""
    names = _names(name, f)
    keys = [norm(k) for k in FIELD_KEYWORDS.get(name, [])]
    scored = []
    for i, u in enumerate(units_norm):
        if len(u) > AUTO_EVIDENCE_MAX or len(u) < AUTO_EVIDENCE_MIN:
            continue  # 표 한 덩어리처럼 너무 긴 줄, 소제목처럼 너무 짧은 줄은 근거로 쓰지 않음
        hits = sum(1 for n in names if n in u)
        kw = any(k in u for k in keys)
        sentence = units[i].rstrip().endswith(("다.", "다", "."))
        if hits or kw:
            # 이름이 든 완전한 문장 > 단서어가 든 완전한 문장 > 소제목·표 칸
            scored.append((hits * 2 + kw * 2 + sentence * 3, -i, i))
    scored.sort(reverse=True)
    return [{"text": _display(units[i]), "article": None, "verified": True} for _, _, i in scored[:2]]


# 항목(보관 대상·제공받는 자 등)마다 근거가 하나는 있게 할 때 보는 칸. 보유 기간은 탈퇴 후 보관 항목만
ITEM_EVIDENCE = {"retention": ("items", "data"), "third_party": ("recipients", "name"),
                 "outsourcing": ("contractors", "name"), "overseas_transfer": ("transfers", "recipient")}
MAX_ITEM_EVIDENCE = 3  # 항목별로 더하는 근거는 이만큼까지 (카드 근거가 너무 길어지지 않게)


def _item_evidence(name, f, kept, units, units_norm):
    """근거 중에 이름이 한 번도 안 나오는 항목이 있으면, 그 이름이 든 원문 줄을 근거로 더한다.
    판정에 걸린 항목(예: 탈퇴 후 보관하는 기록)의 근거가 카드에 보이게 하려는 것 (콴다 2026-11-30:
    근거가 일반 원칙 문장 하나뿐이고 '결제 기록 5년'을 받치는 표 줄이 없었음). 원문 그대로라 환각이 아니다."""
    spec = ITEM_EVIDENCE.get(name)
    if not spec:
        return []
    lst, key = spec
    have = " ".join(norm(k["text"]) for k in kept)
    added = []
    for x in f.get(lst) or []:
        if len(added) >= MAX_ITEM_EVIDENCE or not isinstance(x, dict):
            break
        if name == "retention" and not x.get("after_withdrawal"):
            continue
        label = norm(x.get(key) or "")
        if len(label) < 2 or label in have:
            continue
        for i, u in enumerate(units_norm):
            if label in u and len(u) <= AUTO_EVIDENCE_MAX:
                # 표의 한 칸만 있는 줄이면 바로 뒤 줄(기간·법령 칸)까지 붙여 읽을 수 있게
                text = units[i] if len(u) >= AUTO_EVIDENCE_MIN else " ".join(units[i:i + 3])
                ev = {"text": _display(text), "article": None, "verified": True}
                if all(norm(k["text"]) != norm(ev["text"]) for k in kept + added):
                    added.append(ev)
                    have += " " + norm(ev["text"])
                break
    return added


def _auto_location_sentence(units):
    for u in units:
        if AUTO_EVIDENCE_MIN <= len(u) <= AUTO_EVIDENCE_MAX and not re.search(AUTO_LOCATION_EXCLUDE, u) \
                and any(re.search(p, u, re.I) for p in AUTO_LOCATION):
            return u
    return None


def _add_evidence(f, text):
    ev = [e for e in f.get("evidence") or [] if norm(e.get("text")) != norm(text)]
    f["evidence"] = ([{"text": _display(text), "article": None, "verified": True}] + ev)[:MAX_EVIDENCE]


def _auto_location(fields, units):
    """3-3. 자동으로 수집하는 위치가 원문에 있으면 location.required와 collected_items의 위치 항목을 필수로. 고친 문장을 돌려준다"""
    sent = _auto_location_sentence(units)
    if sent is None:
        return None
    loc = fields.get("location")
    if not isinstance(loc, dict) or not loc.get("found"):
        loc = _default_field("location")
        fields["location"] = loc
    changed = not (loc.get("found") and loc.get("collected") is True and loc.get("required") is True)
    loc.update(found=True, collected=True, required=True)
    _add_evidence(loc, sent)
    ci = fields.get("collected_items")
    if isinstance(ci, dict) and ci.get("found"):
        items = [i for i in ci.get("items") or [] if isinstance(i, dict)]
        if not any(i.get("data_type") == "location" and i.get("required") is True for i in items):
            # 선택으로 받는 GPS 항목을 필수로 바꾸지 않고, 자동 수집 위치를 따로 더한다
            ci["items"] = items + [{"name": AUTO_LOCATION_ITEM, "data_type": "location", "required": True}]
            changed = True
            if len(ci.get("evidence") or []) < MAX_EVIDENCE:
                ci["evidence"] = (ci.get("evidence") or []) + [{"text": _display(sent), "article": None, "verified": True}]
    return _display(sent)[:80] if changed else None


def _auto_violation_keep(fields):
    """3-4. LLM이 근거로는 골라 놓고 항목(items)에는 안 넣는 일이 잦다 (틱톡·챗GPT·핀터레스트 2026-12-11). 더했으면 그 문장을 돌려준다"""
    f = fields.get("retention")
    if not isinstance(f, dict) or not f.get("found"):
        return None
    items = [i for i in f.get("items") or [] if isinstance(i, dict)]
    if any(i.get("after_withdrawal") and not i.get("legal_basis") for i in items):
        return None  # 법 근거 없이 보관하는 항목이 이미 있음
    for e in f.get("evidence") or []:
        t = e.get("text") or ""
        if all(re.search(p, t) for p in (KEEP_REASON, KEEP_ENDED, KEEP_VERB)):
            f["items"] = items + [{"data": KEEP_ITEM, "period_text": None, "period_months": None,
                                   "after_withdrawal": True, "legal_basis": None}]
            return t[:80]
    return None


def _align_ads(fields):
    """3-5. 맞춤형 광고 required true ↔ 광고 목적 required. 원문에 (선택)이라고 적혀 false인 목적은 건드리지 않는다"""
    pa = (fields.get("ads_marketing") or {}).get("personalized_ads") or {}
    if pa.get("provided") is not True or pa.get("required") is not True:
        return 0
    n = 0
    for i in (fields.get("purposes") or {}).get("items") or []:
        if isinstance(i, dict) and i.get("purpose_type") == "ads" and i.get("required") is None:
            i["required"] = True
            n += 1
    return n


def verify(extracted, source_text):
    """검증한 extracted와 보고서(dict)를 돌려준다"""
    source_norm = norm(source_text)
    units = _units(source_text)
    units_norm = [norm(u) for u in units]
    report = {"exact": 0, "fuzzy": 0, "abridged": 0, "dropped": 0, "article_removed": 0, "auto_evidence": [], "item_evidence": [],
              "downgraded": [], "replaced": [], "dropped_texts": [], "auto_location": None, "auto_keep": None, "ads_aligned": 0}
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
                else:
                    orig = _abridged(ev_norm, units, units_norm)
                    if orig is not None:
                        item = {"text": _display(orig), "article": ev.get("article")}
                        report["abridged"] += 1
                        report["replaced"].append({"field": name, "llm": text[:80], "source": _display(orig)[:80], "ratio": "생략"})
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
        if f.get("found") and not kept and not (f.get("evidence") or []):
            # LLM이 근거를 아예 빠뜨린 경우만 원문에서 찾아 채운다 (근거를 냈는데 다 틀렸으면 값도 믿지 않음)
            kept = _find_evidence(name, f, units, units_norm)
            if kept:
                report["auto_evidence"].append(name)
        if f.get("found") and kept:
            added = _item_evidence(name, f, kept, units, units_norm)
            if added:
                kept += added
                report["item_evidence"].append({"field": name, "added": len(added)})
        if f.get("found") and not kept:
            fields[name] = _default_field(name)
            report["downgraded"].append(name)
        else:
            f["evidence"] = kept
    if isinstance(extracted.get("fields"), dict):
        report["auto_location"] = _auto_location(extracted["fields"], units)
        report["auto_keep"] = _auto_violation_keep(extracted["fields"])
        report["ads_aligned"] = _align_ads(extracted["fields"])
    return extracted, report


def main(extracted: str, source_text: str) -> dict:
    d = json.loads(extracted)
    d, report = verify(d, source_text)
    return {"extracted": json.dumps(d, ensure_ascii=False), "verify_report": json.dumps(report, ensure_ascii=False)}
