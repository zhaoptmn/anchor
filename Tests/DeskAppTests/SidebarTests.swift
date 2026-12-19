import Testing
@testable import DeskApp

@Suite("V2：侧栏收纳")
struct SidebarLayoutTests {
    @Test("展开与收起使用不同宽度")
    func widths() {
        #expect(SidebarLayout.width(collapsed: false) == 180)
        #expect(SidebarLayout.width(collapsed: true) == 60)
    }
}
