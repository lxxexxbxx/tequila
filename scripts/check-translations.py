#!/usr/bin/env python3
"""번역 검사: 화면과 메시지의 한국어 글이 모두 영어로 바뀌는지 보고, 빠진 곳이 있으면 종료 코드 1.

- Sources의 한국어 문자열은 모두 L("…")로 감쌈
- 그 글이 모두 영어 번역표(Sources/TequilaKit/Language/English.swift)에 있음
- 번역표에 쓰이지 않는 글이나 두 번 적은 글이 없음 (같은 글이 두 번 있으면 앱이 켜질 때 멈춤)
- 값이 들어가는 자리({0}, {1|game|games})가 한국어와 영어에서 같음

레시피의 영문 설명은 LanguageTests가 봄

사용: python3 scripts/check-translations.py [Sources 폴더]
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HANGUL = re.compile("[가-힣]")
PLACE = re.compile(r"\{(\d+)((?:\|[^|}]*)*)\}")


class Literal:
    """Swift 문자열 하나. 값이 들어가는 자리 안의 문자열은 따로 셈"""

    def __init__(self, source, start, body, end, holes, multiline):
        self.start, self.end = start, end
        pieces, at = [], body[0]
        for i, (a, b) in enumerate(holes):
            pieces += [source[at:a], "{%d}" % i]
            at = b
        pieces.append(source[at:body[1]])
        self.key = "".join(pieces)
        self.korean = bool(HANGUL.search(self.key))
        if multiline:
            lines = self.key.split("\n")
            indent = lines[-1]
            text = "\n".join(l[len(indent):] if l.startswith(indent) else l.strip() for l in lines[1:-1])
            text = text.replace("\\\n", "")
            self.key = re.sub(r'(?<!\\)"', '\\"', text).replace("\n", "\\n")


def literals(source):
    found = []

    def string(i):
        start, hashes = i, 0
        while source[i] == "#":
            hashes, i = hashes + 1, i + 1
        quote = '"""' if source.startswith('"""', i) else '"'
        i += len(quote)
        body, holes = i, []
        close, escape = quote + "#" * hashes, "\\" + "#" * hashes
        while not source.startswith(close, i):
            if source.startswith(escape + "(", i):
                end = code(i + len(escape) + 1, True)
                holes.append((i, end))
                i = end
            elif source.startswith(escape, i):
                i += len(escape) + 1
            else:
                i += 1
            if i >= len(source):
                raise ValueError(f"닫히지 않은 문자열 ({source.count(chr(10), 0, start) + 1}번째 줄)")
        found.append(Literal(source, start, (body, i), i + len(close), holes, quote == '"""'))
        return i + len(close)

    def code(i, nested):
        depth = 1
        while i < len(source):
            if source.startswith("//", i):
                end = source.find("\n", i)
                i = len(source) if end < 0 else end
            elif source.startswith("/*", i):
                i = source.index("*/", i) + 2
            elif re.match(r'#*"', source[i:i + 5]):
                i = string(i)
            else:
                if nested:
                    depth += {"(": 1, ")": -1}.get(source[i], 0)
                    if depth == 0:
                        return i + 1
                i += 1
        return i

    code(0, False)
    return sorted(found, key=lambda l: l.start)


def main():
    sources = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else ROOT / "Sources"
    language = sources / "TequilaKit/Language"
    problems, used, table = [], {}, {}

    entries = [l.key for l in literals((language / "English.swift").read_text(encoding="utf-8"))]
    if len(entries) % 2:
        problems.append("English.swift: 한국어와 영어의 짝이 맞지 않음")
    for korean, english in zip(entries[::2], entries[1::2]):
        if korean in table:
            problems.append(f"English.swift: 두 번 적음: {korean}")
        table[korean] = english

    for path in sorted(sources.rglob("*.swift")):
        if language in path.parents:
            continue
        source = path.read_text(encoding="utf-8")
        for literal in literals(source):
            if not literal.korean:
                continue
            place = f"{path.relative_to(sources.parent)}:{source.count(chr(10), 0, literal.start) + 1}"
            used[literal.key] = place
            if not re.search(r"\bL\(\s*$", source[max(0, literal.start - 40):literal.start]):
                problems.append(f"{place}: L()로 감싸지 않음: {literal.key}")
            if literal.key not in table:
                problems.append(f"{place}: 영어 번역이 없음: {literal.key}")

    for korean, english in table.items():
        if korean not in used:
            problems.append(f"English.swift: 쓰이지 않음: {korean}")
        if HANGUL.search(english):
            problems.append(f"English.swift: 영어에 한글이 있음: {english}")
        places = PLACE.findall(english)
        if {n for n, _ in PLACE.findall(korean)} != {n for n, _ in places} or any(w.count("|") not in (0, 2) for _, w in places):
            problems.append(f"English.swift: 값이 들어가는 자리가 다름: {korean}")

    for problem in problems:
        print(problem)
    if problems:
        print(f"\n번역 {len(problems)}곳을 고쳐야 함")
        return 1
    print(f"번역 검사 통과 (글 {len(table)}개)")
    return 0


sys.exit(main())
