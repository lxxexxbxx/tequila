import Foundation

/// 설정 파일 읽기/쓰기. 사람이 열어 보고 고칠 수 있게 정렬된 들여쓰기 JSON으로 씀
public enum JSONFile {
    public static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    public static func read<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw TequilaError.environment(L("파일을 읽을 수 없습니다: \(url.path)"))
        }
        do {
            return try makeDecoder().decode(type, from: data)
        } catch {
            throw TequilaError.environment(L("JSON 형식이 잘못됐습니다: \(url.path) (\(describe(error)))"))
        }
    }

    public static func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = try makeEncoder().encode(value)
        data.append(0x0A)
        try data.write(to: url, options: .atomic)
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case DecodingError.keyNotFound(let key, _):
            return L("필드 없음: \(key.stringValue)")
        case DecodingError.typeMismatch(_, let ctx), DecodingError.valueNotFound(_, let ctx):
            return L("타입 불일치: \(ctx.codingPath.map(\.stringValue).joined(separator: "."))")
        case DecodingError.dataCorrupted(let ctx):
            return ctx.debugDescription
        default:
            return "\(error)"
        }
    }
}
