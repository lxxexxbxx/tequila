import Foundation
import Testing
@testable import TequilaKit

@Suite("화면 언어")
struct LanguageTests {
    @Test("맥 언어 목록에서 먼저 나오는 한국어나 영어를 고름")
    func picksFirstSupported() {
        #expect(Language.resolve(environment: [:], preferred: ["ko-KR", "en-US"]) == .korean)
        #expect(Language.resolve(environment: [:], preferred: ["en-KR", "ko-KR"]) == .english)
        #expect(Language.resolve(environment: [:], preferred: ["ja-JP", "ko-KR"]) == .korean)
    }

    @Test("한국어도 영어도 없으면 영어")
    func fallsBackToEnglish() {
        #expect(Language.resolve(environment: [:], preferred: ["fr-FR"]) == .english)
        #expect(Language.resolve(environment: [:], preferred: []) == .english)
        // 콘칸어(kok)는 한국어가 아님
        #expect(Language.resolve(environment: [:], preferred: ["kok-IN"]) == .english)
    }

    @Test("TEQUILA_LANG이 맥 언어보다 먼저, 모르는 값은 무시")
    func environmentWins() {
        #expect(Language.resolve(environment: ["TEQUILA_LANG": "en"], preferred: ["ko-KR"]) == .english)
        #expect(Language.resolve(environment: ["TEQUILA_LANG": "ko"], preferred: ["en-US"]) == .korean)
        #expect(Language.resolve(environment: ["TEQUILA_LANG": "xx"], preferred: ["ko-KR"]) == .korean)
    }

    @Test("한국어는 쓴 그대로 나옴")
    func koreanKeepsText() {
        let name = "steam"
        #expect(LocalizedText("보틀 생성 완료: \(name)").string(in: .korean) == "보틀 생성 완료: steam")
        #expect(LocalizedText("취소").string(in: .korean) == "취소")
    }

    @Test("영어는 번역표에서 찾아 값을 넣음")
    func englishUsesTable() {
        #expect(LocalizedText("취소").string(in: .english) == "Cancel")
        #expect(LocalizedText("보틀 생성 완료: \("steam")").string(in: .english) == "Bottle created: steam")
    }

    @Test("영어 문장에서 값의 순서가 바뀌어도 맞게 들어감")
    func reordersArguments() {
        let text = LocalizedText("\("a")/\("b")에서 \("c")이 있는 릴리스를 찾지 못했습니다. 최근 릴리스: \("d")")
        #expect(text.string(in: .english) == "No release with c was found in a/b. Recent releases: d")
    }

    @Test("하나일 때와 여럿일 때 낱말을 고름")
    func plural() {
        #expect(LocalizedText.render("{0} {0|key|keys}", ["1"]) == "1 key")
        #expect(LocalizedText.render("{0} {0|key|keys}", ["0"]) == "0 keys")
        #expect(LocalizedText.render("{0} {0|key|keys}", ["12"]) == "12 keys")
    }

    @Test("넣은 값 안의 {1}은 자리로 읽지 않음, 없는 자리와 다른 중괄호는 그대로")
    func valuesAreNotTemplates() {
        #expect(LocalizedText.render("{0} {1}", ["{1}", "b"]) == "{1} b")
        #expect(LocalizedText.render("{x} { {5}", ["a"]) == "{x} { {5}")
    }

    @Test("번역이 없으면 한국어로 보여 줌")
    func missingFallsBack() {
        #expect(LocalizedText("번역표에 없는 글 \(3)").string(in: .english) == "번역표에 없는 글 3")
    }

    @Test("같은 한국어라도 자리에 따라 영어를 따로 정할 수 있음")
    func override() {
        #expect(LocalizedText("보틀").string(in: .english) == "Bottle")
        #expect(LocalizedText("보틀").string(in: .english, override: "Bottles") == "Bottles")
        #expect(LocalizedText("보틀").string(in: .korean, override: "Bottles") == "보틀")
    }

    @Test("번역표의 자리 번호가 한국어와 같음")
    func placeholdersMatch() {
        func places(_ s: String) -> Set<String> {
            Set(s.matches(of: /\{(\d+)(\|[^}]*)?\}/).map { String($0.1) })
        }
        for (korean, english) in English.table {
            #expect(places(korean) == places(english), "\(korean)")
            #expect(english.range(of: "[가-힣]", options: .regularExpression) == nil, "\(english)")
        }
    }

    @Test("레시피는 영어로 켜면 영문 제목과 설명을 씀")
    func recipeInEnglish() throws {
        let json = Data(#"""
        {"schema":1,"id":"sample","title":"견본","titleEn":"Sample","match":{"steamAppId":1,"exe":"a.exe"},"launch":"exe",
         "notices":[{"kind":"info","text":"설명","textEn":"Note"},{"kind":"info","text":"번역 없음"}],
         "verified":[{"chip":"M6","macOS":"27.3","date":"2026-12-27","note":"메모","noteEn":"Memo"}]}
        """#.utf8)
        let english = try Recipe.parse(json, language: .english)
        #expect(english.title == "Sample")
        #expect(english.notices.map(\.text) == ["Note", "번역 없음"])
        #expect(english.verified.first?.note == "Memo")
        let korean = try Recipe.parse(json, language: .korean)
        #expect(korean.title == "견본")
        #expect(korean.notices.first?.text == "설명")
        #expect(korean.verified.first?.note == "메모")
    }

    @Test("앱에 든 레시피에는 영문 설명이 다 있음")
    func bundledRecipesHaveEnglish() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../support/recipes").standardizedFileURL
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }
        #expect(!files.isEmpty)
        for file in files {
            let recipe = try Recipe.parse(Data(contentsOf: file), language: .english)
            let shown = [recipe.title] + recipe.notices.map(\.text) + recipe.verified.compactMap(\.note)
            for text in shown {
                #expect(text.range(of: "[가-힣]", options: .regularExpression) == nil, "\(file.lastPathComponent): \(text)")
            }
        }
    }
}
