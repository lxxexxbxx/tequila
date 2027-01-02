import Foundation

/// 확인된 게임 설정 한 벌 (support/recipes/<id>.json). 앱에 넣어 배포하고, 켤 때 값을 합침 (`RecipeLayer`).
///
/// 기기마다 다른 것(경로)은 적지 않음: 드라이버는 `vulkanDriver`로 이름만 적고 경로는 켜는 맥에서 만듦
/// 모르는 항목이 있으면 읽지 않음. 뜻을 모르는 값을 빼고 켜면 "확인된 설정"이 아니게 됨
public struct Recipe: Codable, Equatable, Sendable, Identifiable {
    public static let supportedSchema = 1

    /// 켜는 방법
    public enum Launch: String, Codable, Sendable {
        /// 게임 실행 파일을 바로
        case exe
        /// Steam에 맡김 (steam://rungameid)
        case steam
        /// 클라이언트를 열고 사용자가 거기서 시작을 누름 (STOVE)
        case client
    }

    public enum VulkanDriver: String, Codable, Sendable {
        case kosmickrisp
        /// KosmicKrisp 앞에 중계 드라이버를 둠 (`VulkanShim`)
        case relay = "kosmickrisp-relay"
    }

    /// 어떤 게임인가. steamAppId와 client 중 하나만 있음
    public struct Match: Codable, Equatable, Sendable {
        public var steamAppId: Int?
        /// `ClientApp.known`의 id
        public var client: String?
        /// Steam이면 설치 폴더 기준 상대 경로, 클라이언트면 Windows 경로
        public var exe: String
    }

    /// 켜기 전에 보틀과 데이터 폴더에 있어야 하는 것
    public struct Needs: Codable, Equatable, Sendable {
        public var minimumMacOS: Int?
        public var kosmicKrisp: String?
        public var dxvk: String?
        public var mesa: String?
        public var webView2: Bool
        public var locale: String?
        public var dllOverrides: [String: String]

        public init(minimumMacOS: Int? = nil, kosmicKrisp: String? = nil, dxvk: String? = nil, mesa: String? = nil,
                    webView2: Bool = false, locale: String? = nil, dllOverrides: [String: String] = [:]) {
            self.minimumMacOS = minimumMacOS
            self.kosmicKrisp = kosmicKrisp
            self.dxvk = dxvk
            self.mesa = mesa
            self.webView2 = webView2
            self.locale = locale
            self.dllOverrides = dllOverrides
        }

        enum CodingKeys: String, CodingKey, CaseIterable { case minimumMacOS, kosmicKrisp, dxvk, mesa, webView2, locale, dllOverrides }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            minimumMacOS = try c.decodeIfPresent(Int.self, forKey: .minimumMacOS)
            kosmicKrisp = try c.decodeIfPresent(String.self, forKey: .kosmicKrisp)
            dxvk = try c.decodeIfPresent(String.self, forKey: .dxvk)
            mesa = try c.decodeIfPresent(String.self, forKey: .mesa)
            webView2 = try c.decodeIfPresent(Bool.self, forKey: .webView2) ?? false
            locale = try c.decodeIfPresent(String.self, forKey: .locale)
            dllOverrides = try c.decodeIfPresent([String: String].self, forKey: .dllOverrides) ?? [:]
        }
    }

    public struct Notice: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            /// Steam의 플레이로는 켜지지 않는 게임
            case steamPlayFails
            case info
        }
        public var kind: Kind
        public var text: String
        public var textEn: String?
    }

    /// 이 설정으로 실제로 켜 본 기기
    public struct Verified: Codable, Hashable, Sendable {
        /// "M6", "M3 Pro"
        public var chip: String
        /// "27.3"
        public var macOS: String
        /// "2026-12-27"
        public var date: String
        public var note: String?
        public var noteEn: String?
    }

    public var schema: Int
    public var id: String
    /// 화면에 보이는 제목. 영어로 켜면 `titleEn`이 있을 때 그것으로 바뀜 (`localized`)
    public var title: String
    public var titleEn: String?
    public var match: Match
    public var launch: Launch
    public var vulkanDriver: VulkanDriver?
    public var env: [String: String]
    public var dllOverrides: [String: String]
    public var needs: Needs
    public var notices: [Notice]
    public var verified: [Verified]

    enum CodingKeys: String, CodingKey {
        case schema, id, title, titleEn, match, launch, vulkanDriver, env, dllOverrides, needs, notices, verified
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schema = try c.decode(Int.self, forKey: .schema)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        titleEn = try c.decodeIfPresent(String.self, forKey: .titleEn)
        match = try c.decode(Match.self, forKey: .match)
        launch = try c.decode(Launch.self, forKey: .launch)
        vulkanDriver = try c.decodeIfPresent(VulkanDriver.self, forKey: .vulkanDriver)
        env = try c.decodeIfPresent([String: String].self, forKey: .env) ?? [:]
        dllOverrides = try c.decodeIfPresent([String: String].self, forKey: .dllOverrides) ?? [:]
        needs = try c.decodeIfPresent(Needs.self, forKey: .needs) ?? Needs()
        notices = try c.decodeIfPresent([Notice].self, forKey: .notices) ?? []
        verified = try c.decodeIfPresent([Verified].self, forKey: .verified) ?? []
    }

    /// 새로 등록할 때 쓰는 방법
    public var launchMethod: LaunchMethod {
        switch launch {
        case .exe: return .exe
        case .steam: return .steam(match.steamAppId ?? 0)
        case .client: return .client(match.client ?? "")
        }
    }

    /// 이 칩과 macOS(앞 숫자)에서 확인했나. 둘 다 같아야 함
    public func isVerified(chip: String, macOSMajor: Int) -> Bool {
        verified.contains { $0.chip == chip && Int($0.macOS.prefix { $0 != "." }) == macOSMajor }
    }
}

// MARK: - 읽기와 검사

extension Recipe {
    /// 레시피 한 개를 읽음. 이 버전이 다 이해하지 못하는 파일이면 던짐
    public static func parse(_ data: Data, language: Language = .current) throws -> Recipe {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw TequilaError.environment(L("JSON 형식이 잘못됐습니다"))
        }
        guard let schema = object["schema"] as? Int, schema == supportedSchema else {
            throw TequilaError.environment(L("이 버전이 모르는 형식입니다 (schema \(object["schema"] ?? L("없음")))"))
        }
        try checkKeys(object)
        let recipe: Recipe
        do {
            recipe = try JSONFile.makeDecoder().decode(Recipe.self, from: data)
        } catch {
            throw TequilaError.environment(L("항목이 없거나 값이 잘못됐습니다: \(error)"))
        }
        try recipe.validate()
        return recipe.localized(language)
    }

    /// 제목과 설명을 그 언어로 바꿈. 영문을 적지 않은 것은 그대로 둠
    private func localized(_ language: Language) -> Recipe {
        guard language == .english else { return self }
        var recipe = self
        recipe.title = titleEn ?? title
        for i in recipe.notices.indices { recipe.notices[i].text = notices[i].textEn ?? notices[i].text }
        for i in recipe.verified.indices { recipe.verified[i].note = verified[i].noteEn ?? verified[i].note }
        return recipe
    }

    private static func checkKeys(_ object: [String: Any]) throws {
        func check(_ value: Any?, _ allowed: [String], _ place: String) throws {
            let items = (value as? [String: Any]).map { [$0] } ?? (value as? [[String: Any]]) ?? []
            for item in items {
                if let unknown = item.keys.sorted().first(where: { !allowed.contains($0) }) {
                    throw TequilaError.environment(L("모르는 항목입니다: \(place)\(unknown)"))
                }
            }
        }
        try check(object, ["schema", "id", "title", "titleEn", "match", "launch", "vulkanDriver", "env", "dllOverrides", "needs", "notices", "verified"], "")
        try check(object["match"], ["steamAppId", "client", "exe"], "match.")
        try check(object["needs"], Needs.CodingKeys.allCases.map(\.rawValue), "needs.")
        try check(object["notices"], ["kind", "text", "textEn"], "notices.")
        try check(object["verified"], ["chip", "macOS", "date", "note", "noteEn"], "verified.")
    }

    private func validate() throws {
        func require(_ condition: Bool, _ message: String) throws {
            if !condition { throw TequilaError.environment(message) }
        }
        try Identifier.validate(id, kind: L("레시피"))
        try require(!title.isEmpty, L("제목이 없습니다"))

        let windowsPath = match.exe.range(of: #"^[A-Za-z]:\\"#, options: .regularExpression) != nil
        if let client = match.client {
            try require(match.steamAppId == nil, L("match에는 steamAppId와 client 중 하나만 씁니다"))
            try require(ClientApp.known.contains { $0.id == client }, L("모르는 클라이언트입니다: \(client)"))
            try require(windowsPath, L("match.exe는 Windows 경로여야 합니다: \(match.exe)"))
        } else {
            try require((match.steamAppId ?? 0) > 0, L("match에 steamAppId나 client가 있어야 합니다"))
            let parts = match.exe.split(separator: "/", omittingEmptySubsequences: false)
            try require(!windowsPath && !match.exe.contains("\\") && !parts.contains("") && !parts.contains(".."),
                        L("match.exe는 게임 폴더 기준 상대 경로여야 합니다: \(match.exe)"))
        }
        switch launch {
        case .exe: break
        case .steam: try require(match.steamAppId != nil, L("Steam으로 켜려면 match.steamAppId가 있어야 합니다"))
        case .client: try require(match.client != nil, L("클라이언트로 켜려면 match.client가 있어야 합니다"))
        }
        // Steam과 STOVE가 켜는 게임은 클라이언트의 환경을 물려받으므로 게임별 값을 줄 수 없음
        try require(launch == .exe || (env.isEmpty && dllOverrides.isEmpty && vulkanDriver == nil),
                    L("\(launch.rawValue)로 켜는 레시피에는 env·dllOverrides·vulkanDriver를 쓸 수 없습니다"))

        for (key, value) in env {
            try require(EnvironmentKey.isValid(key), L("환경변수 이름이 잘못됐습니다: \(key)"))
            try require(!["WINEPREFIX", "WINEDLLOVERRIDES"].contains(key) && !key.hasPrefix("DYLD_"), L("레시피에 쓸 수 없는 환경변수입니다: \(key)"))
            try require(!value.hasPrefix("/") && !value.hasPrefix("~") && !value.contains("/Users/"), L("경로는 쓸 수 없습니다: \(key)"))
        }
        for (name, mode) in dllOverrides.merging(needs.dllOverrides, uniquingKeysWith: { a, _ in a }) {
            _ = try DllOverrides.parseAssignment("\(name)=\(mode)")
        }
        // 폴더 이름과 환경변수로 쓰는 값
        for value in [needs.kosmicKrisp, needs.dxvk, needs.mesa, needs.locale].compactMap({ $0 }) {
            try require(value.range(of: #"^[A-Za-z0-9][A-Za-z0-9._@-]*$"#, options: .regularExpression) != nil, L("needs의 값이 잘못됐습니다: \(value)"))
        }
    }
}

/// 이 게임을 켜는 방법. 등록할 때 정하고, 레시피를 꺼도 그대로 둠. 파일에는 "exe", "steam:<appid>", "client:stove"로 씀
public enum LaunchMethod: Codable, Equatable, Sendable {
    case exe
    case steam(Int)
    case client(String)

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        let parts = text.split(separator: ":", maxSplits: 1).map(String.init)
        if text == "exe" {
            self = .exe
        } else if parts.count == 2, parts[0] == "steam", let appid = Int(parts[1]), appid > 0 {
            self = .steam(appid)
        } else if parts.count == 2, parts[0] == "client" {
            self = .client(parts[1])
        } else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: L("모르는 실행 방법: \(text)")))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .exe: try c.encode("exe")
        case .steam(let appid): try c.encode("steam:\(appid)")
        case .client(let id): try c.encode("client:\(id)")
        }
    }
}

/// 이 맥의 칩과 macOS
public enum MacInfo {
    /// "Apple M6 Pro" → "M6 Pro"
    static func chip(fromBrand brand: String) -> String {
        brand.hasPrefix("Apple ") ? String(brand.dropFirst(6)) : brand
    }

    public static var chip: String {
        var size = 0
        guard sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname("machdep.cpu.brand_string", &buffer, &size, nil, 0) == 0 else { return "" }
        return chip(fromBrand: String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self))
    }

    public static var macOSMajor: Int { ProcessInfo.processInfo.operatingSystemVersion.majorVersion }
}
