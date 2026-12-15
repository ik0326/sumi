import XCTest

final class LeaderTests: XCTestCase {
    private func map(_ vimrc: String) -> LeaderMap { LeaderMap(vimrc: vimrc) }
    private func action(_ map: LeaderMap, _ keys: String...) -> LeaderEntry.Action? { map.entries.first { $0.keys == keys }?.action }

    func testDefaults() {
        let m = map("\" a comment\nset wrap\nnmap H ^")
        XCTAssertEqual(m.leader, " ")
        XCTAssertEqual(m.entries, LeaderMap.defaults)
        XCTAssertEqual(action(m, "f", "f"), .command("core:show-telescope"))
    }

    func testDefaultsHaveNoClashes() {
        let all = LeaderMap.defaults.map(\.keys)
        XCTAssertEqual(Set(all).count, all.count)
        for a in all { for b in all where a != b { XCTAssertFalse(b.starts(with: a), "\(a) hides \(b)") } }
        for keys in all where keys.count > 1 {
            for n in 1..<keys.count { XCTAssertNotNil(LeaderMap.groups[keys.prefix(n).joined()], "no name for \(keys.prefix(n))") }
        }
    }

    func testMapleader() {
        XCTAssertEqual(map(#"let mapleader = ",""#).leader, ",")
        XCTAssertEqual(map(#"let g:mapleader="\<Space>""#).leader, " ")
        XCTAssertEqual(map(#"let mapleader = '\' " comment"#).leader, "\\")
        XCTAssertEqual(map(#"let mapleader = "\\""#).leader, "\\")
    }

    func testOverrideWithACommand() {
        let m = map("nnoremap <leader>ff :cmd core:find<CR>\nnnoremap <silent> <Leader>g<Tab> <cmd>cmd view:toggle-preview<cr>")
        XCTAssertEqual(action(m, "f", "f"), .command("core:find"))
        XCTAssertEqual(action(m, "g", "<tab>"), .command("view:toggle-preview"))
        XCTAssertEqual(m.entries.filter { $0.keys == ["f", "f"] }.count, 1)
    }

    func testVimKeys() {
        let m = map("vnoremap <leader>y \"+y\nmap <leader>w :w<CR>\nnmap <leader>x <cmd>w<cr>")
        XCTAssertEqual(m.entries.first { $0.keys == ["y"] }, LeaderEntry(["y"], .vim("\"+y", remap: false), modes: "v"))
        XCTAssertEqual(action(m, "w"), .vim(":w<CR>", remap: true))
        XCTAssertEqual(action(m, "x"), .vim(":w<cr>", remap: true))
        XCTAssertNil(action(m, "w", "l"), "a key of its own replaces the default group")
    }

    func testLongerKeysReplaceAShorterDefault() {
        let m = map("nnoremap <leader>/n :cmd core:find<CR>")
        XCTAssertNil(action(m, "/"))
        XCTAssertEqual(action(m, "/", "n"), .command("core:find"))
    }

    func testRemoving() {
        XCTAssertNil(action(map("nnoremap <leader>ff <Nop>"), "f", "f"))
        XCTAssertNil(action(map("nunmap <leader>ff"), "f", "f"))
        XCTAssertEqual(map("let g:sumi_leader_defaults = 0\nnmap <leader>a :cmd ai:menu<CR>").entries.map(\.keys), [["a"]])
    }

    func testOneModeOfAKeyCanBeReplaced() {
        let m = map("vnoremap <leader>ff d")
        XCTAssertEqual(m.entries.filter { $0.keys == ["f", "f"] }.map(\.modes).sorted(), ["n", "v"])
    }

    func testSpaceWrittenOut() {
        XCTAssertEqual(action(map("nnoremap <Space>zz :cmd core:find<CR>"), "z", "z"), .command("core:find"))
        XCTAssertEqual(map("nnoremap <Space> <Nop>").leader, " ")
        XCTAssertNil(map("nnoremap <Space> :").leader)
        XCTAssertEqual(map("let mapleader=','\nnnoremap <Space> :").leader, ",")
    }

    func testLinesAboutTheLeaderAreNotForVim() {
        let vimrc = "nmap H ^\nnmap <leader>a b\nnmap <Space>a b\nnmap <Space> <Nop>\nlet mapleader = ' '\nset wrap"
        XCTAssertEqual(LeaderMap(vimrc: vimrc).rest, "nmap H ^\nset wrap")
    }

    func testACommandHasOneKeyOrOneMoreAfterTheLeader() {
        var keys: [String: [[String]]] = [:]
        for entry in LeaderMap.defaults { if case .command(let id) = entry.action { keys[id, default: []].append(entry.keys) } }
        for (id, all) in keys where all.count > 1 {
            XCTAssertEqual(all.map(\.count).sorted(), [1, 2], "\(id): \(all)")
        }
    }
}
