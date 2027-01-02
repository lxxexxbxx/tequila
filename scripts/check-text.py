#!/usr/bin/env python3
"""글 규칙 검사: 파일과 커밋 메시지를 보고, 어긴 곳이 있으면 종료 코드 1.

- 줄표(U+2014) 금지
- 버전을 뜻하는 "판" 금지
- 문서(.md)와 커밋 메시지는 개조식 ("~다", "~니다", "~세요"로 끝나는 줄 금지)
- 레시피와 그 시험 밖에서 게임 이름 금지 (이름은 support/recipes에서 읽음. 줄임말이나 다른 언어 표기는 못 잡음)
- 홈 폴더 사용자명과 메일 주소 금지, 저장소 주인의 커밋은 늘 같은 메일

사용: python3 scripts/check-text.py
"""
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RECIPES = "support/recipes/"
# 녹화한 API 응답은 남의 글이라 보지 않음
SKIP = "Tests/Fixtures/"


def git(*args):
    return subprocess.run(["git", "-C", str(ROOT), *args], check=True, capture_output=True).stdout.decode("utf-8")


def game_names():
    names = set()
    for path in (ROOT / RECIPES).glob("*.json"):
        recipe = json.loads(path.read_text(encoding="utf-8"))
        names |= {recipe["title"], recipe.get("titleEn", recipe["title"]), recipe["id"].replace("-", " ")}
    # 띄어쓰기와 붙임표가 달라도 잡음
    return [re.compile(r"[\s_-]*".join(map(re.escape, n.split())), re.I) for n in sorted(names)]


DASH = re.compile("\u2014")
EDITION = re.compile(r"(?<![가-힣])(새|최신|검증한|확인한|이번|다른|옛) 판(?![가-힣])|"
                     r"(?<![가-힣])(새|최신|검증한|확인한|이번|다른|옛) 판(은|이|을|으로|에|입|의|과)(?![가-힣]*(단|정|별))")
SENTENCE = re.compile(r"([가-힣]다|[세해어아에네죠]요)\.?$")
HOME = re.compile(r"/Users/(?!me\b|meme\b|other\b|someone\b|<)[A-Za-z0-9._-]+")
MAIL = re.compile(r"[\w.+-]+@(?!users\.noreply\.github\.com|example\.)[\w-]+(\.[\w-]+)*\.[a-z]{2,}\b", re.I)


def check(where, text, names, outline):
    found, code = [], False
    for number, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith("```"):
            code = not code
        hits = []
        if DASH.search(line):
            hits.append("줄표")
        if EDITION.search(line):
            hits.append('"판" 대신 "버전"')
        if outline and not code and SENTENCE.search(line.rstrip()):
            hits.append("개조식 아님")
        if any(n.search(line) for n in names):
            hits.append("게임 이름")
        # 공개 기록에 개인정보를 다시 찍지 않게 내용은 빼고 자리만 알림
        if HOME.search(line) or MAIL.search(line):
            found.append(f"{where}:{number}: 개인정보로 보이는 글")
        found += [f"{where}:{number}: {h}: {line.strip()[:100]}" for h in hits]
    return found


def main():
    names, found = game_names(), []
    for name in git("ls-files", "-z").split("\0"):
        if not name or name.startswith(SKIP) or not (ROOT / name).is_file():
            continue
        try:
            text = (ROOT / name).read_text(encoding="utf-8")
        except UnicodeDecodeError:
            continue
        allowed = name.startswith((RECIPES, "Tests/"))
        found += check(name, text, [] if allowed else names, name.endswith(".md"))

    commits = [c.split("\x1f") for c in git("log", "--no-merges", "--reverse", "--format=%h%x1f%an%x1f%ae%x1f%B%x1e").split("\x1e") if c.strip()]
    owner = commits[0][1:3]
    for sha, author, mail, message in commits:
        sha = sha.strip()
        found += check(f"커밋 {sha}", message, names, True)
        if author == owner[0] and mail != owner[1]:
            found.append(f"커밋 {sha}: 작성자 메일이 첫 커밋과 다름")

    print("\n".join(found) if found else f"글 규칙 통과 (커밋 {len(commits)}개)")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
