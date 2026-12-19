import Testing
@testable import DeskApp

@Suite("V2/V5：数据与设置尺寸")
struct DataPageMetricsTests {
    @Test("1024 预览基准宽度不变")
    func referenceWidth() {
        #expect(DataPageMetrics.contentWidth == 780)
        #expect(DataPageMetrics.totalWidth == 844)
        #expect(DataPageMetrics.totalWidth
                == DataPageMetrics.contentWidth + DataPageMetrics.horizontalPadding * 2)
    }

    @Test("V5：内容宽度随窗口增长，不再固定左对齐")
    func fluidWidth() {
        // 1180 默认窗口：侧栏 180 后主区约 999，左右各留 32。
        #expect(DataPageMetrics.contentWidth(forAvailable: 935) == 935)
        #expect(DataPageMetrics.contentWidth(forAvailable: 935)
                > DataPageMetrics.contentWidth)
        // 更宽的窗口使用更大的内容区，但有上限并居中。
        #expect(DataPageMetrics.contentWidth(forAvailable: 1200)
                == DataPageMetrics.maximumContentWidth)
        #expect(DataPageMetrics.contentWidth(forAvailable: 0) == 0)
        #expect(DataPageMetrics.maximumPageWidth
                == DataPageMetrics.maximumContentWidth + DataPageMetrics.horizontalPadding * 2)
    }
}
