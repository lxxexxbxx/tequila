import ArgumentParser
import Foundation
import TequilaKit

struct RecipeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "recipe",
        abstract: L("확인된 게임 설정(레시피) 보기와 준비 (list, show, prepare)"),
        discussion: L("""
        레시피는 앱에 들어 있고, 게임을 켤 때 값을 합침: 보틀 → 레시피 → 게임에 직접 넣은 값.
        게임마다 켜고 끄기: tequila game recipe <게임> on|off
        """),
        subcommands: [List.self, Show.self, Prepare.self]
    )

    struct List: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("레시피, 확인한 기기, 이 맥에 설치됐는지"))

        func run() throws {
            let ctx = AppContext.make()
            let (recipes, problems) = RecipeStore(paths: ctx.paths).load()
            if recipes.isEmpty, problems.isEmpty {
                Console.print(L("레시피가 없습니다. Tequila 앱을 한 번 열면 들어갑니다"))
                return
            }
            let installed = RecipeScanner(paths: ctx.paths).installed(recipes)
            let rows = recipes.map { recipe in
                let bottles = installed.filter { $0.recipe.id == recipe.id }.map(\.bottle)
                return [
                    recipe.id, recipe.title, bottles.isEmpty ? "-" : L("\(bottles.joined(separator: ", ")) 보틀"),
                    recipe.verified.map { "\($0.chip) macOS \($0.macOS)" }.joined(separator: ", "),
                ]
            }
            if !rows.isEmpty { Console.table([L("레시피"), L("게임"), L("설치된 곳"), L("확인한 기기")], rows) }
            for problem in problems { Console.warning(L("건너뛴 파일 \(problem.file): \(problem.reason)")) }
        }
    }

    struct Show: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: L("레시피의 값과 알아 둘 것"))

        @Argument(help: ArgumentHelp(L("레시피 id (tequila recipe list)")))
        var id: String

        func run() throws {
            let ctx = AppContext.make()
            guard let recipe = RecipeStore(paths: ctx.paths).recipe(id) else {
                throw TequilaError.user(L("그런 레시피가 없습니다: \(id), `tequila recipe list`로 확인하세요"))
            }
            Console.print(Console.paint("\(recipe.title) (\(recipe.id))", .bold))
            switch recipe.launchMethod {
            case .exe: Console.print(L("켜는 방법: 게임을 바로"))
            case .steam: Console.print(L("켜는 방법: Steam을 거쳐"))
            case .client(let client): Console.print(L("켜는 방법: \(ClientApp.known.first { $0.id == client }?.name ?? client)에서 시작"))
            }
            section(L("값", en: "Values"), recipe.env.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
                + recipe.dllOverrides.sorted { $0.key < $1.key }.map { "DLL \($0.key)=\($0.value)" }
                + (recipe.vulkanDriver.map { [L("그래픽 드라이버 \($0.rawValue)")] } ?? []))
            section(L("필요한 것"), needs(recipe.needs))
            section(L("알아 둘 것"), recipe.notices.map(\.text))
            section(L("확인한 기기"), recipe.verified.map { v in "\(v.chip) · macOS \(v.macOS) · \(v.date)\(v.note.map { ": \($0)" } ?? "")" })
            if !recipe.isVerified(chip: MacInfo.chip, macOSMajor: MacInfo.macOSMajor) {
                Console.print(L("이 기기에서는 아직 확인하지 않았습니다"))
            }
        }

        private func section(_ title: String, _ lines: [String]) {
            guard !lines.isEmpty else { return }
            Console.print("\(title):")
            for line in lines { Console.print("  \(line)") }
        }

        private func needs(_ needs: Recipe.Needs) -> [String] {
            var lines: [String] = []
            if let v = needs.minimumMacOS { lines.append(L("macOS \(v) 이상")) }
            if let v = needs.kosmicKrisp { lines.append("KosmicKrisp \(v)") }
            if let v = needs.dxvk { lines.append("DXVK \(v)") }
            if let v = needs.mesa { lines.append("Mesa \(v)") }
            if needs.webView2 { lines.append("Microsoft WebView2") }
            if let v = needs.locale { lines.append(L("보틀 언어 \(v)")) }
            lines += needs.dllOverrides.sorted { $0.key < $1.key }.map { L("보틀 DLL \($0.key)=\($0.value)") }
            return lines
        }
    }

    struct Prepare: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: L("게임의 레시피에 필요한 것을 받아 보틀에 넣음"),
            discussion: L("받을 것과 영향을 보여 주고 확인을 받음. 보틀에서 게임이 돌고 있으면 시작하지 않음")
        )

        @Argument(help: ArgumentHelp(L("게임 id")))
        var id: String

        @Flag(name: .shortAndLong, help: ArgumentHelp(L("묻지 않고 진행")))
        var yes = false

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            _ = try RecipeStateStore(paths: ctx.paths).load()
            let game = try GameStore(paths: ctx.paths).get(id)
            let needs = RecipeNeeds(paths: ctx.paths)
            guard let (recipe, check) = try needs.check(game) else {
                throw TequilaError.user(L("이 게임은 레시피를 쓰지 않습니다. 켜려면 `tequila game recipe \(id) on`"))
            }
            if let minimum = check.unsupportedMacOS { throw TequilaError.user(L("이 레시피에는 macOS \(minimum) 이상이 필요합니다")) }
            for remark in check.remarks { Console.print(Console.paint(remark, .dim)) }
            guard !check.missing.isEmpty || check.differentDXVK != nil else {
                Console.print(L("\(game.displayTitle): 필요한 것이 다 있습니다"))
                return
            }
            if !check.missing.isEmpty {
                Console.print(L("\(game.displayTitle)에 필요한 것:"))
                for need in check.missing { Console.print("  \(need.summary)") }
            }
            if let dxvk = check.differentDXVK { Console.print(L("  확인한 버전은 DXVK \(dxvk.verified), 지금은 \(dxvk.current)입니다")) }
            for line in needs.impact(of: check, on: game) { Console.print(line) }

            let printer = RendererEventPrinter()
            let preparer = RecipePreparer(paths: ctx.paths, runner: ctx.runner)
            var stopped = BottleActivity.Stopped()
            if !check.missing.isEmpty {
                guard try Console.confirm(L("준비할까요?"), assumeYes: yes) else { return Console.print(L("그만두었습니다")) }
                stopped = try preparer.prepare(recipe, bottle: game.bottle, log: { Console.print($0) }, renderer: { printer.handle($0) }, progress: PrepareOutput.progress)
            }
            if let dxvk = check.differentDXVK {
                if try Console.confirm(L("DXVK \(dxvk.verified)로 바꿀까요?"), assumeYes: yes) {
                    let more = try preparer.switchDXVK(bottle: game.bottle, to: dxvk.verified, log: { Console.print($0) }, renderer: { printer.handle($0) })
                    stopped.steam = stopped.steam || more.steam
                    stopped.clients += more.clients
                } else {
                    try RecipeStateStore(paths: ctx.paths).update { $0.accepted[id] = dxvk.current }
                    Console.print(L("지금 버전을 그대로 씁니다. 다시 묻지 않습니다"))
                }
            }
            Console.print(Console.paint(L("준비를 마쳤습니다: tequila play \(id)"), .green))
            let programs = (stopped.steam ? ["Steam"] : []) + stopped.clients.map(\.name)
            if !programs.isEmpty { Console.print(L("껐으니 다시 켜서 쓰세요: \(programs.joined(separator: ", "))")) }
        }
    }
}

/// 받기와 설치의 진행을 터미널에 보여 줌
enum PrepareOutput {
    static let progress: @Sendable (Int64, Int64) -> Void = { received, total in
        guard total > 0 else { return }
        Console.progress(L("받는 중 \(Int(Double(received) / Double(total) * 100))%"))
        if received >= total { Console.endProgress() }
    }
}

extension GameCommand {
    struct RecipeSwitch: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "recipe", abstract: L("게임에 레시피(확인된 설정) 쓰기: on 또는 off"),
            discussion: L("on: 게임에 직접 넣은 값 중 레시피와 같은 것은 빼고, 다른 것은 그대로 두어 레시피보다 먼저 씀")
        )

        enum Value: String, ExpressibleByArgument, CaseIterable { case on, off }

        @Argument(help: ArgumentHelp(L("게임 id")))
        var id: String

        @Argument(help: ArgumentHelp(L("on 또는 off")))
        var value: Value

        func run() throws {
            let ctx = AppContext.make()
            defer { ctx.syncSetup() }
            let sync = RecipeSync(paths: ctx.paths)
            switch value {
            case .on:
                try sync.enable(id)
                let recipe = try RecipeStateStore(paths: ctx.paths).load().games[id]?.recipe ?? ""
                Console.print(L("\(id): 레시피 \(recipe) 사용"))
            case .off:
                try sync.disable(id)
                Console.print(L("\(id): 레시피를 쓰지 않습니다 (켜는 방법은 그대로)"))
            }
        }
    }
}
