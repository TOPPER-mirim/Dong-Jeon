"""처리방침 페이지를 이 컴퓨터에서 열어 글자만 뽑는다 (T10 check_apps.py, T12 batch_analyze.py가 같이 씀).

HTML → 글자 변환과 정규화는 Dify 노드와 같은 코드(dify/nodes/n1_url_clean.py, n1_check.py)를 불러 쓴다.
그래서 여기서 통과한 글자는 Dify `[1] 입력 검사`에서도 같은 판정을 받는다.
"""
import importlib.util
import os
import socket
import urllib.parse
import urllib.request

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))


def _load(name):
    s = importlib.util.spec_from_file_location(name, os.path.join(ROOT, "dify", "nodes", f"{name}.py"))
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


clean, check = _load("n1_url_clean"), _load("n1_check")

# 일반 브라우저처럼 보이게 (봇 차단 회피 목적이 아니라, 기본 urllib 헤더를 거부하는 사이트가 많아서) + 한국어판 요청
HEADERS = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) "
                         "Chrome/124.0 Safari/537.36",
           "Accept-Language": "ko-KR,ko;q=0.9,en;q=0.5"}
MIN_CHARS = 2000  # 이보다 짧으면 자바스크립트로 그리는 페이지이거나 처리방침 본문이 아님


def blocked(url):
    """이 컴퓨터에서 주소가 127.0.0.1 등으로 막혀 있는지 (보호 프로그램·hosts 파일)"""
    host = urllib.parse.urlparse(url).hostname or ""
    try:
        ip = socket.gethostbyname(host)
    except OSError:
        return False
    return ip.startswith("127.") or ip == "0.0.0.0"


def decode(raw, header_charset=None):
    """응답 바이트 → 글자. 헤더 → HTML의 meta charset → UTF-8 → CP949(EUC-KR) 순으로 시도
    (메가스터디처럼 헤더 없이 EUC-KR인 한국 사이트가 있음)"""
    import re
    meta = re.search(rb"""charset=["']?([A-Za-z0-9_\-]+)""", raw[:4096])
    for cs in [header_charset, meta.group(1).decode("ascii", "ignore") if meta else None]:
        if cs:
            try:
                return raw.decode("cp949" if cs.lower() in ("euc-kr", "ks_c_5601-1987") else cs)
            except (LookupError, UnicodeDecodeError):
                pass
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        return raw.decode("cp949", "replace")


def fetch(url, timeout=25, tries=2):
    """fetch_once를 서버 에러(5xx)·시간 초과일 때 한 번 더 (크림이 가끔 500을 줌)"""
    import time
    for i in range(tries):
        text, info = fetch_once(url, timeout)
        why = info.get("why", "")
        if info["ok"] or i == tries - 1 or not (why.startswith("HTTPError: HTTP Error 5") or "timed out" in why):
            return text, info
        time.sleep(3)
    return text, info


def fetch_once(url, timeout=25):
    """(text, info). info = {ok, code, chars, ko, en, why}. ok면 text를 Dify에 text로 보내도 된다"""
    if not url:
        return "", {"ok": False, "why": "URL 없음"}
    if blocked(url):
        return "", {"ok": False, "why": "이 컴퓨터에서 막힌 주소 (127.0.0.1)", "blocked": True}
    try:
        req = urllib.request.Request(url, headers=HEADERS)
        with urllib.request.urlopen(req, timeout=timeout) as r:
            body = decode(r.read(), r.headers.get_content_charset())
            code = r.status
    except Exception as e:  # noqa: BLE001 — 어떤 실패든 이유만 기록
        return "", {"ok": False, "why": f"{type(e).__name__}: {str(e)[:80]}"}
    text = check.normalize(clean.html_to_text(body))
    ko = sum(1 for k in check.POLICY_KEYWORDS if k in text)
    en = sum(1 for k in check.POLICY_KEYWORDS_EN if k in text.lower())
    info = {"ok": True, "code": code, "chars": len(text), "ko": ko, "en": en, "why": ""}
    if code >= 400:
        info.update(ok=False, why=f"HTTP {code}")
    elif len(text) < MIN_CHARS:
        info.update(ok=False, why=f"글자 {len(text)}자 (자바스크립트로 그리는 페이지일 수 있음)")
    elif max(ko, en) < check.MIN_KEYWORDS:
        info.update(ok=False, why=f"처리방침 단어 부족 (한국어 {ko}, 영어 {en})")
    elif len(text) > check.MAX_CHARS:
        info.update(ok=False, why=f"{len(text)}자 > {check.MAX_CHARS}자 (Dify에서 TOO_LONG)")
    elif en > ko:
        info["why"] = "영어 페이지"
    return text, info
