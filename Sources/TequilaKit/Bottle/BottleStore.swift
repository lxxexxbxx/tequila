import Foundation

/// bottle.json 읽기/쓰기. 프로세스를 실행하지 않음
public struct BottleStore: Sendable {
    public let paths: Paths

    public init(paths: Paths) {
        self.paths = paths
    }

    public func exists(_ name: String) -> Bool {
        FileOps.exists(paths.bottleConfigFile(name))
    }

    public func load(_ name: String) throws -> BottleConfig {
        try Identifier.validate(name, kind: L("보틀"))
        guard exists(name) else {
            throw TequilaError.user(L("보틀 없음: \(name), `tequila list`로 확인하세요"))
        }
        return try JSONFile.read(BottleConfig.self, from: paths.bottleConfigFile(name))
    }

    public func save(_ config: BottleConfig) throws {
        try Identifier.validate(config.name, kind: L("보틀"))
        try JSONFile.write(config, to: paths.bottleConfigFile(config.name))
    }

    /// 모든 보틀 (이름 순). 읽을 수 없는 bottle.json은 건너뜀
    public func all() -> [BottleConfig] {
        guard let entries = try? FileManager.default.contentsOfDirectory(at: paths.bottlesDir, includingPropertiesForKeys: nil) else {
            return []
        }
        return entries
            .filter { Identifier.isValid($0.lastPathComponent) }
            .compactMap { try? JSONFile.read(BottleConfig.self, from: $0.appendingPathComponent("bottle.json")) }
            .sorted { $0.name < $1.name }
    }

    /// 런타임 id → 그 런타임을 실제로 쓰는 보틀 이름들 (runtime이 null이면 기본 런타임 사용으로 셈).
    public func runtimeUsage(defaultRuntime: String?) -> [String: [String]] {
        var usage: [String: [String]] = [:]
        for config in all() {
            guard let id = config.runtime ?? defaultRuntime else { continue }
            usage[id, default: []].append(config.name)
        }
        return usage
    }
}
