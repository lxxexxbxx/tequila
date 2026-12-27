import Foundation
import Testing
@testable import TequilaKit

struct VulkanShimTests {
    @Test func installsLibraryAndManifestOnlyWhenChanged() throws {
        let home = try TempHome()
        let bundled = home.url.appendingPathComponent("bundle.dylib")
        try Data("v1".utf8).write(to: bundled)
        #expect(try VulkanShim.install(from: bundled, paths: home.paths))
        #expect(try !VulkanShim.install(from: bundled, paths: home.paths))

        try Data("v2".utf8).write(to: bundled)
        #expect(try VulkanShim.install(from: bundled, paths: home.paths))
        let folder = VulkanShim.directory(paths: home.paths)
        #expect(try Data(contentsOf: folder.appendingPathComponent(VulkanShim.fileName)) == Data("v2".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted() == [VulkanShim.manifestName, VulkanShim.fileName])
    }

    @Test func manifestPointsAtTheLibraryNextToIt() throws {
        let json = try #require(try JSONSerialization.jsonObject(with: Data(VulkanShim.manifest.utf8)) as? [String: Any])
        let icd = try #require(json["ICD"] as? [String: Any])
        #expect(icd["library_path"] as? String == "./" + VulkanShim.fileName)
    }
}
