import CoreGraphics
import Testing
@testable import IslaCore

private let screen = CGRect(x: 0, y: 0, width: 1470, height: 956)
private let belowNotch = CGRect(x: 0, y: 32, width: 1470, height: 924)
private let menuBar = FullScreen.Window(pid: 1, owner: "Window Server", layer: 24, bounds: CGRect(x: 0, y: 0, width: 1470, height: 33))

@Test func fullScreenWindowOfFrontAppCovers() {
    let game = FullScreen.Window(pid: 7, layer: 0, bounds: screen)
    #expect(FullScreen.covers([game, menuBar], frontPID: 7, screen: screen))
    #expect(!FullScreen.covers([game], frontPID: 8, screen: screen)) // another app is in front
}

@Test func nativeFullScreenBelowTheNotchCoversOnlyWithoutMenuBar() {
    let video = FullScreen.Window(pid: 7, layer: 0, bounds: belowNotch)
    #expect(FullScreen.covers([video], frontPID: 7, screen: screen)) // full-screen space: no menu bar
    #expect(!FullScreen.covers([video, menuBar], frontPID: 7, screen: screen)) // a maximised window
}

@Test func smallerWindowsDoNotCover() {
    let window = FullScreen.Window(pid: 7, layer: 0, bounds: CGRect(x: 100, y: 100, width: 800, height: 600))
    #expect(!FullScreen.covers([window], frontPID: 7, screen: screen))
}
