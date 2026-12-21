import CoreGraphics
import Testing
@testable import IslaCore

// A 13" MacBook Air at its default scaled resolution, with a 200pt-wide notch.
private let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)

@Test func notchSitsBetweenTheMenuBarAreas() {
    let notch = NotchGeometry.notchRect(screenFrame: screen, topInset: 32, leftWidth: 635, rightWidth: 635)
    #expect(notch == CGRect(x: 635, y: 924, width: 200, height: 32))
}

@Test func notchFollowsScreenOffset() {
    let external = CGRect(x: -1470, y: 200, width: 1470, height: 956)
    let notch = NotchGeometry.notchRect(screenFrame: external, topInset: 32, leftWidth: 635, rightWidth: 635)
    #expect(notch == CGRect(x: -835, y: 1124, width: 200, height: 32))
}

@Test func noNotchWithoutInsetOrAreas() {
    #expect(NotchGeometry.notchRect(screenFrame: screen, topInset: 0, leftWidth: 635, rightWidth: 635) == nil)
    #expect(NotchGeometry.notchRect(screenFrame: screen, topInset: 32, leftWidth: nil, rightWidth: 635) == nil)
    #expect(NotchGeometry.notchRect(screenFrame: screen, topInset: 32, leftWidth: 800, rightWidth: 800) == nil)
}

@Test func fallbackIsCenteredAtTop() {
    let rect = NotchGeometry.fallbackRect(screenFrame: screen)
    #expect(rect.midX == screen.midX)
    #expect(rect.maxY == screen.maxY)
}

@Test func floatingPillSitsInsideTheMenuBar() {
    // A 20 pt pill with 2 pt clear above and below in the 24 pt menu bar of a screen without a notch.
    let pill = NotchGeometry.fallbackSize.height - NotchGeometry.floatGap
    #expect(pill == 20)
    #expect(24 - NotchGeometry.fallbackSize.height == NotchGeometry.floatGap)
}

@Test func panelIsCenteredOnIslandAndTouchesTop() {
    let notch = CGRect(x: 635, y: 924, width: 200, height: 32)
    let frame = NotchGeometry.panelFrame(around: notch, size: CGSize(width: 400, height: 130), screenFrame: screen)
    #expect(frame.midX == notch.midX)
    #expect(frame.maxY == screen.maxY)
    #expect(frame.size == CGSize(width: 400, height: 130))
}

@Test func expandedHeightFitsContentWithinLimits() {
    #expect(NotchGeometry.expandedHeight(content: 40, chrome: 58, min: 130, max: 300) == 130)
    #expect(NotchGeometry.expandedHeight(content: 150, chrome: 58, min: 130, max: 300) == 208)
    #expect(NotchGeometry.expandedHeight(content: 900, chrome: 58, min: 130, max: 300) == 300)
    #expect(NotchGeometry.expandedHeight(content: nil, chrome: 58, min: 130, max: 300) == 130)
}

@Test func extraHeightGrowsDownAndIsClamped() {
    let notch = CGRect(x: 645.5, y: 924, width: 179, height: 32)
    let taller = NotchGeometry.adjusted(notch, extraHeight: 2)
    #expect(taller.maxY == notch.maxY && taller.height == 34)
    #expect(NotchGeometry.adjusted(notch, extraHeight: 50).height == 38)
}
