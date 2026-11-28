# Dify 코드 노드: [1] 원문 확보 - URL 정리
# 입력 변수: body (HTTP 요청 노드의 body), status_code (HTTP 요청 노드의 status_code, Number)
# 출력 변수: source_text, consent_ui, error_code, source_type (모두 String)
# 표준 라이브러리만 쓴다 (Dify 코드 샌드박스에는 bs4 등이 없음).
from html.parser import HTMLParser
from html import unescape

# 본문 텍스트가 이보다 짧으면 JS로 그려지는 페이지라 내용을 못 가져온 것으로 본다
MIN_TEXT_LEN = 200

SKIP_TAGS = {"script", "style", "noscript", "head", "svg", "template", "iframe"}
BLOCK_TAGS = {
    "p", "div", "br", "li", "ul", "ol", "tr", "table", "section", "article",
    "h1", "h2", "h3", "h4", "h5", "h6", "header", "footer", "dt", "dd", "pre", "blockquote",
}
CELL_TAGS = {"td", "th"}


class _TextExtractor(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.parts = []
        self.skip_depth = 0

    def handle_starttag(self, tag, attrs):
        if tag in SKIP_TAGS:
            self.skip_depth += 1
        elif tag in BLOCK_TAGS:
            self.parts.append("\n")
        elif tag in CELL_TAGS:
            self.parts.append(" | ")

    def handle_startendtag(self, tag, attrs):
        if tag == "br":
            self.parts.append("\n")

    def handle_endtag(self, tag):
        if tag in SKIP_TAGS:
            self.skip_depth = max(0, self.skip_depth - 1)
        elif tag in BLOCK_TAGS:
            self.parts.append("\n")

    def handle_data(self, data):
        if self.skip_depth == 0:
            self.parts.append(data)


def html_to_text(html: str) -> str:
    p = _TextExtractor()
    p.feed(html or "")
    p.close()
    text = unescape("".join(p.parts))
    # 줄 안의 연속 공백만 줄이고 줄바꿈은 남긴다 (조항 구분에 필요)
    lines = [" ".join(line.split()) for line in text.split("\n")]
    return "\n".join(line for line in lines if line)


def main(body: str, status_code=200) -> dict:
    out = {"source_text": "", "consent_ui": "", "error_code": "", "source_type": "url"}
    try:
        code = int(status_code or 0)
    except (TypeError, ValueError):
        code = 0
    if code >= 400 or code == 0:
        out["error_code"] = "FETCH_FAILED"
        return out
    text = html_to_text(body)
    if len(text) < MIN_TEXT_LEN:
        out["error_code"] = "FETCH_FAILED"
        return out
    out["source_text"] = text
    return out
