"""Dify에서 내보낸 앱 패키지(.ifpkg)에서 DSL을 꺼내 dify/dongjeon.yml로 저장하고, 커밋 전 검사를 한다.

레포 루트에서:
  python dify/sync_dsl.py                    # dify/*.ifpkg 중 가장 최근 파일 사용
  python dify/sync_dsl.py 경로/Dong-Jeon.ifpkg
  python dify/sync_dsl.py "dify/Dong-Jeon(Claude).ifpkg" --out dify/dongjeon_claude.yml   # 실험용 복제본은 따로

하는 일
  1. .ifpkg(zip) 안의 app.yaml → dify/dongjeon.yml
  2. 비밀 정보 의심 문자열 검사 (API 키, 토큰, 웹훅 주소, 개인 이메일 등) → 있으면 저장하지 않고 멈춤
  3. Dify 코드 노드의 코드가 레포 dify/nodes/*.py와 같은지 비교 (def main 첫 줄 타입 표시 차이는 무시)
필요: pip install -r requirements.txt
"""
import glob
import os
import re
import sys
import zipfile

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "dongjeon.yml")

# 노드 제목 → 레포 파일. 제목을 바꾸면 여기도 고친다 (docs/dify-nodes.md)
NODE_FILES = {
    "[1] 원문 확보 - 이미지 정리": "n1_image_parse.py",
    "[1] 원문 확보 - 영상": "n1_video.py",
    "[1] 원문 확보 - URL 정리": "n1_url_clean.py",
    "[1] 원문 확보 - 텍스트": "n1_text.py",
    "[1] 입력 없음": "n1_empty.py",
    "[1] 입력 검사": "n1_check.py",
    "[2] 추출 정리": "n2_extract_parse.py",
    "[2] 추출 정리 - 재시도": "n2_extract_parse.py",
    "[3] 근거 검증": "n3_verify.py",
    "[3] 신호등 판정": "n3_judge.py",
    "[4] 요약 준비": "n4_summary_input.py",
    "[4] 결과 조립": "n4_assemble.py",
    "[4] 에러 응답": "n4_error.py",
}
SECRET_PATTERNS = [
    (r"AIza[0-9A-Za-z_\-]{20,}", "Google/Gemini API 키"),
    (r"\bapp-[0-9A-Za-z]{20,}", "Dify 앱 API 키"),
    (r"\bsk-[0-9A-Za-z]{20,}", "API 키 (sk-)"),
    (r"hooks\.zapier\.com/[^\s'\"]+", "Zapier 웹훅 주소"),
    (r"(?i)bearer\s+[0-9A-Za-z._\-]{20,}", "Bearer 토큰"),
    (r"[0-9A-Za-z._%+\-]+@(gmail|naver|daum|hanmail|kakao)\.(com|net)", "개인 이메일 주소"),
]


def norm_code(code):
    lines = [line.rstrip() for line in code.replace("\r\n", "\n").strip().split("\n")]
    # Dify가 입력 변수에 맞춰 자동으로 고치는 def main 첫 줄은 비교에서 뺀다
    return [line for line in lines if not line.startswith("def main(")]


def main():
    args = sys.argv[1:]
    out = OUT
    if "--out" in args:
        i = args.index("--out")
        out = os.path.abspath(args[i + 1])
        del args[i:i + 2]
    if args:
        pkg = args[0]
    else:
        found = sorted(glob.glob(os.path.join(HERE, "*.ifpkg")), key=os.path.getmtime)
        if not found:
            print("dify/ 폴더에 .ifpkg 파일이 없어요. Dify에서 내보낸 파일을 넣거나 경로를 주세요.")
            sys.exit(2)
        pkg = found[-1]
    with zipfile.ZipFile(pkg) as z:
        names = [n for n in z.namelist() if n.endswith("app.yaml")]
        if not names:
            print(f"{pkg} 안에 app.yaml이 없어요.")
            sys.exit(2)
        text = z.read(names[0]).decode("utf-8")
    print(f"패키지: {os.path.basename(pkg)}")

    secrets = [(label, m.group(0)[:12] + "…") for pat, label in SECRET_PATTERNS for m in re.finditer(pat, text)]
    if secrets:
        print("❌ 비밀 정보로 보이는 문자열이 있어 저장하지 않았어요:")
        for label, sample in secrets:
            print(f"   - {label}: {sample}")
        sys.exit(1)
    print("✅ 비밀 정보 의심 문자열 없음")

    d = yaml.safe_load(text)
    all_nodes = [n["data"] for n in d["workflow"]["graph"]["nodes"]]
    diffs = []
    for title, fname in NODE_FILES.items():
        same = [n for n in all_nodes if n.get("title") == title]
        if not same:
            diffs.append(f"   - Dify에 '{title}' 노드가 없어요 (제목이 다르면 sync_dsl.py의 NODE_FILES도 고치기)")
            continue
        if len(same) > 1:
            kinds = ", ".join(n.get("type", "?") for n in same)
            diffs.append(f"   - '{title}' 이름의 노드가 {len(same)}개예요 (종류: {kinds}). 하나만 남기거나 이름을 바꾸기")
        code_nodes = [n for n in same if n.get("type") == "code"]
        if not code_nodes:
            diffs.append(f"   - '{title}'이 코드 노드가 아니에요 (종류: {same[0].get('type')})")
            continue
        repo = open(os.path.join(HERE, "nodes", fname), encoding="utf-8").read()
        for n in code_nodes:
            if norm_code(repo) != norm_code(n.get("code", "")):
                diffs.append(f"   - '{title}' 코드가 레포 {fname}와 달라요 → Dify에 다시 붙여 넣기")
    print("✅ 코드 노드가 모두 레포와 같음" if not diffs else "⚠️ 코드 노드 확인 필요:\n" + "\n".join(diffs))

    # [4] 에러 합치기: 변수 집계는 "값이 있는 첫 변수"를 내보내고 빈 문자열("")도 값으로 친다.
    # 앞 단계의 정상 error_code("")가 먼저 잡히지 않게, 뒤 단계 노드가 위에 있어야 한다 ([3] → [2] 재시도 → [2] → [1])
    ids = {n["id"]: n["data"].get("title", "") for n in d["workflow"]["graph"]["nodes"]}
    for n in all_nodes:
        if n.get("title") == "[4] 에러 합치기":
            for gr in (n.get("advanced_settings") or {}).get("groups") or [{"variables": n.get("variables") or []}]:
                titles = [ids.get(sel[0], "?") for sel in gr.get("variables") or []]
                rank = [(-int(t[1]) if t[:1] == "[" and t[1:2].isdigit() else 0, "재시도" not in t) for t in titles]
                if rank != sorted(rank):
                    print("⚠️ '[4] 에러 합치기' 변수 순서: " + " → ".join(titles))
                    print("   뒤 단계가 위로 오게 바꾸기 ([3] → [2] 재시도 → [2] → [1]). 안 그러면 앞 단계의 빈 error_code가 먼저 나가 INTERNAL이 됨")
                else:
                    print("✅ '[4] 에러 합치기' 변수 순서 OK")

    # 끝 노드는 계약(docs/api.md)대로 하나만, 출력은 result 하나 (T09부터 정상·에러를 [4] 결과 합치기로 모음)
    ends = [n for n in all_nodes if n.get("type") == "end"]
    bad_ends = [n for n in ends if [o.get("variable") for o in n.get("outputs", [])] != ["result"]]
    if len(ends) == 1 and not bad_ends:
        print("✅ 끝 노드 하나, 출력 result")
    else:
        print(f"⚠️ 끝 노드 {len(ends)}개: " + ", ".join(
            f"'{n.get('title')}' {[o.get('variable') for o in n.get('outputs', [])]}" for n in ends)
            + " → 끝 노드 하나에 result만 (docs/dify-nodes.md T09)")

    for n in all_nodes:
        if n.get("type") == "llm":
            print(f"   LLM {n.get('title')}: {n.get('model', {}).get('name')}")

    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print(f"저장: {os.path.relpath(out, os.path.dirname(HERE))} ({len(text):,}자)")


if __name__ == "__main__":
    main()
