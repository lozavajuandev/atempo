import XCTest
import AtempoCore
@testable import Atempo

final class AppCatalogTests: XCTestCase {
    func testCatalogReadsBundlesOnceAndPutsDistractionsFirst() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        func install(_ path: String, _ id: String?, _ category: String? = nil) throws {
            let contents = folder.appendingPathComponent(path).appendingPathComponent("Contents")
            try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
            var info = ["CFBundlePackageType": "APPL"]
            info["CFBundleIdentifier"] = id
            info["LSApplicationCategoryType"] = category.map { "public.app-category." + $0 }
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: contents.appendingPathComponent("Info.plist"))
        }
        try install("Writer.app", "com.example.writer", "productivity")
        try install("Chat.app", "com.example.chat", "social-networking")
        try install("Suite/Blocks.app", "com.example.blocks", "puzzle-games")
        try install("Suite/Writer copy.app", "com.example.Writer")
        try install("Atempo.app", "org.atempo.Atempo", "productivity")
        try install("Broken.app", nil)
        let entries = AppCatalog.installed(in: [folder])
        XCTAssertEqual(entries.map(\.app.name), ["Blocks", "Chat", "Writer"])
        XCTAssertEqual(entries.map(\.distracting), [true, true, false])
    }

    func testEssentialAppsCannotBePaused() {
        for id in ["com.apple.finder", "com.apple.systempreferences", "com.apple.SystemPreferences", "org.atempo.development.mac"] {
            XCTAssertTrue(AppCatalog.essential(id))
        }
        XCTAssertFalse(AppCatalog.essential("com.tinyspeck.slackmacgap"))
    }
}
