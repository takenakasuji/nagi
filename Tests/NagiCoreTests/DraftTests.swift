import Foundation
import Testing
@testable import NagiCore

@Suite("Draft")
struct DraftTests {
    @Test("本文の見出しは最初の非空行、なければ nil")
    func firstBodyLine() {
        #expect(Draft(filename: "ignored", body: "# 会議メモ\n本文が続く").firstBodyLine == "# 会議メモ")
        #expect(Draft(body: "\n  \n 実質の1行目 \n二行目").firstBodyLine == "実質の1行目")
        #expect(Draft(filename: "名前だけ", body: "   \n  ").firstBodyLine == nil)
    }

    @Test("ファイル名は前後の空白を落とし、空なら nil")
    func trimmedFilename() {
        #expect(Draft(filename: " 定例 ").trimmedFilename == "定例")
        #expect(Draft(filename: "  ", body: "本文").trimmedFilename == nil)
    }

    @Test("isEmpty は両フィールドの空白を無視する")
    func isEmptyIgnoresWhitespace() {
        #expect(Draft(filename: " ", body: " \n\t").isEmpty)
        #expect(!Draft(filename: "", body: "a").isEmpty)
        #expect(!Draft(filename: "a", body: "").isEmpty)
    }
}
