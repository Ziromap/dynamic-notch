import AppKit
import IslaCore
import SwiftUI

/// The promo video's scenes (ISLA_PROMO, only in the unbundled binary): each one plays a short script with
/// made-up data on the real views. Nothing reads the clipboard, the camera, a player or the keyboard.
extension IslandModel {
    func playPromo(_ scene: String) {
        let env = QA.env
        func files(_ key: String) -> [URL] { (env[key] ?? "").split(separator: ":").map { URL(fileURLWithPath: String($0)) } }
        let smooth = Animation.spring(response: 0.4, dampingFraction: 1)
        switch scene {
        case "music":
            media.demo(); lyrics = false; coverFlow = false
        case "clipboard":
            for url in files("ISLA_PROMO_IMAGES") {
                if let data = try? Data(contentsOf: url) { record(.image(data, type: "public.png")) }
            }
            for text in [tr("Reunión el jueves a las 10", "Meeting on Thursday at 10"), "https://forum.example/widgets", "#5E5CE6",
                         tr("Gracias, me sirvió mucho.", "Thanks, this helped a lot.")] { record(.text(text)) }
        case "system": power.demo(); storage.demo(); performance.demo() // all of it: never this Mac's own data
        case "colors": tools.demo(.colors)
        case "qr": tools.demo(.qr); tools.qr.style = .square
        case "tools": tools.demo(.qr); tools.qr.style = .square; tools.demo(.colors)
        default: break
        }
        Task {
            func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
            @MainActor func open(_ tab: IslandTab) { clearAlert(); select(tab); expanded = true }
            @MainActor func calculator() async {
                tools.mode = .calculator; tools.expression = ""
                open(.tools)
                await wait(1.1)
                for text in ["1", "16"] { tools.expression = text; await wait(0.22) }
            }
            @MainActor func colors() async {
                open(.tools)
                await wait(1.3)
                withAnimation(smooth) { tools.add(ColorCode(hex: "#7570B9")!, save: false) }
            }
            @MainActor func qr() async {
                let logos = files("ISLA_PROMO_LOGOS"), qr = tools.qr
                qr.demoLogo(nil); qr.ink = .chosen; qr.foreground = ColorCode(hex: "#000000")!; qr.background = ColorCode(hex: "#FFFFFF")!
                open(.tools)
                await wait(1.1); qr.style = .rounded
                await wait(0.7); qr.style = .dots
                await wait(0.7); qr.foreground = ColorCode(hex: "#0A5BD8")!
                await wait(0.7); qr.foreground = ColorCode(hex: "#B3246B")!
                for (logo, ink) in zip(logos, [QRTool.Ink.logo, .gradient]) {
                    await wait(0.9); qr.demoLogo(logo); qr.ink = ink; qr.style = ink == .logo ? .rounded : .dots
                }
            }
            /// Sistema glides down to its end. Placed by the clock, not by counting steps, so a late frame never shows.
            @MainActor func scrollToEnd(over seconds: Double) async {
                func find(_ view: NSView) -> NSScrollView? { (view as? NSScrollView) ?? view.subviews.lazy.compactMap(find).first }
                guard let list = NSApp.windows.lazy.compactMap({ $0.contentView.flatMap(find) }).first, let page = list.documentView else { return }
                let end = max(0, page.frame.height - list.contentView.bounds.height), start = CACurrentMediaTime()
                while true {
                    let x = min(1, (CACurrentMediaTime() - start) / seconds), eased = x * x * x * (x * (6 * x - 15) + 10)
                    list.contentView.scroll(to: NSPoint(x: 0, y: end * eased)); list.reflectScrolledClipView(list.contentView)
                    if x == 1 { return }
                    await wait(1 / 120)
                }
            }
            await wait(env["ISLA_DEMO_DELAY"].flatMap(Double.init) ?? 2)
            switch scene {
            case "music":
                open(.music)
                await wait(1.6)
                for step in 1...14 { media.seek(to: 61 + Double(step) * 4.5); await wait(0.04) } // dragging the bar
                await wait(0.9)
                if let now = media.nowPlaying { lyricsStore.demo(for: now, from: 118) }
                withAnimation(smooth) { lyrics = true }
                await wait(3.2)
                withAnimation(smooth) { lyrics = false; coverFlow = true }
                await wait(1.2)
                for index in [4, 5, 6, 7, 6, 5] { media.demoCentre(index); await wait(index == 7 ? 0.5 : 0.24) }
                await wait(0.7)
                withAnimation(smooth) { media.demoPlay(5, title: "Paper Lanterns", colors: [.purple, .indigo, .blue]) }
                await wait(1.8)
                expanded = false
            case "clipboard":
                record(.text("https://forum.example/t/notch-tips"))
                open(.clipboard) // as copying in any app does
                await wait(1.5); justCopied = clipboard.items.first?.id // a click on the link's card: "Copiado"
                await wait(1.5); justCopied = nil
                await wait(1.2)
                expanded = false
            case "calculator": await calculator()
            case "colors": await colors()
            case "qr": await qr()
            case "tools": // calculator, colours and QR in one take
                await calculator()
                await wait(2.1); withAnimation(smooth) { tools.mode = .colors }
                await colors()
                await wait(1.7); withAnimation(smooth) { tools.mode = .qr }
                await qr()
                await wait(1.8)
                expanded = false
            case "system":
                open(.battery)
                await wait(1.7); await scrollToEnd(over: 12) // recorded slow, sped up in the edit: smoother
                await wait(2.0)
                expanded = false
            case "mirror": open(.mirror)
            default: break
            }
        }
    }
}
