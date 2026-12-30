import IslaCore
import SwiftUI

/// The Música tab's landscape album view: the playlist's covers in a row, the centre one facing you and the
/// others turned toward it, with a reflection. A native horizontal scroll gives the trackpad's momentum and
/// snaps to a cover; where each cover sits comes from the scroll offset (CoverFlow.placement), so a cover
/// you grab mid-flight just follows your fingers.
struct CoverFlowPlayer<Controls: View>: View {
    let media: MediaMonitor
    let now: NowPlaying
    @ViewBuilder let controls: Controls

    @State private var centred: String?
    private let w: CGFloat = 96

    private var albums: [CoverFlow.Album] {
        media.albums.isEmpty
            ? [CoverFlow.Album(key: media.currentAlbumKey ?? "", title: now.album, artist: now.artist, firstTrack: 0)]
            : media.albums
    }

    var body: some View {
        let albums = albums
        let index = albums.firstIndex { $0.id == centred }
        VStack(spacing: 6) {
            CoverRow(media: media, albums: albums, centred: $centred, w: w) { tap($0) }
                // Room above the covers: a turned cover's near edge grows past its square, and the fade mask
                // below would cut it.
                .padding(.top, w * 0.14)
                .frame(height: w * 1.44)
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                             .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
                                     startPoint: .leading, endPoint: .trailing))
                // One album back or on, at the ends of the row.
                .overlay {
                    HStack {
                        step(-1, symbol: "chevron.left", label: tr("Álbum anterior", "Previous album"),
                             enabled: (index ?? 0) > 0)
                        Spacer()
                        step(1, symbol: "chevron.right", label: tr("Álbum siguiente", "Next album"),
                             enabled: (index ?? albums.count) < albums.count - 1)
                    }
                    .padding(.horizontal, 6)
                }
            // The song opens its player, as in the classic view.
            Button { media.openPlayer() } label: { ZStack { caption } }
                .buttonStyle(PressScale())
                .animation(.easeOut(duration: 0.2), value: now.trackKey)
                .accessibilityHint(tr("Abre \(now.player.displayName)", "Opens \(now.player.displayName)"))
            controls
        }
        .onAppear {
            centred = home(albums)
            media.loadAlbums()
            loadCovers()
        }
        .onDisappear { media.stopAlbums() }
        // Covers follow your eyes: the ones around the album you scrolled to.
        .onChange(of: centred) { loadCovers() }
        .onChange(of: media.demoCentred) { _, id in centred = id } // promo video only
        // A new song: read the row again only if the playlist moved on.
        .onChange(of: now.trackKey) { media.loadAlbums() }
        // Another album started: follow it only if you were watching the one before (or the album you picked
        // starts playing); an album you scrolled to stays put.
        .onChange(of: media.currentAlbumKey) { old, new in
            guard centred == old || centred == nil, albums.contains(where: { $0.key == new }) else { return }
            centred = new
        }
        .onChange(of: media.albums) { // a new row (another playlist): its covers, around where you are
            if !albums.contains(where: { $0.id == centred }) { centred = home(albums) }
            loadCovers()
        }
    }

    private func loadCovers() {
        if let i = media.albums.firstIndex(where: { $0.id == centred }) { media.loadCovers(around: i) }
    }

    /// The album playing, or the first one if it isn't in the row.
    private func home(_ albums: [CoverFlow.Album]) -> String? {
        albums.contains { $0.key == media.currentAlbumKey } ? media.currentAlbumKey : albums.first?.id
    }

    private func step(_ delta: Int, symbol: String, label: String, enabled: Bool) -> some View {
        MediaButton(symbol: symbol, label: label, size: 13) {
            let albums = albums
            guard let i = albums.firstIndex(where: { $0.id == centred }) else { return }
            centred = albums[min(max(i + delta, 0), albums.count - 1)].id
        }
        .opacity(enabled ? 0.7 : 0)
        .disabled(!enabled)
        .allowsHitTesting(enabled) // hidden, it mustn't take clicks meant for the edge covers
    }

    /// A side cover comes to the middle; the middle one plays (or pauses, if it's the album playing).
    private func tap(_ album: CoverFlow.Album) {
        if album.id != centred {
            centred = album.id
        } else if album.key == media.currentAlbumKey {
            media.send(.playpause)
        } else {
            media.play(album)
        }
    }

    /// Always the song playing, as in the classic player; the album you look at is named on hover.
    private var caption: some View {
        let title = now.title
        let detail = [now.artist, now.album].filter { !$0.isEmpty }.joined(separator: " — ")
        return VStack(spacing: 1) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
            Text(detail).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55))
        }
        .lineLimit(1)
        .padding(.horizontal, 40)
        .contentShape(Rectangle())
        .id(title + detail)
        .transition(.opacity)
    }
}

/// The covers themselves. The scroll view only holds empty slots (one per album, for the snapping
/// and the momentum); the covers are drawn over them, and only the ~19 you can see, so a playlist of hundreds
/// of albums costs the same as a short one, when the island opens and on every frame of a scroll.
private struct CoverRow: View {
    let media: MediaMonitor
    let albums: [CoverFlow.Album]
    @Binding var centred: String?
    let w: CGFloat
    let tap: (CoverFlow.Album) -> Void
    @State private var position = ScrollPosition(idType: String.self)
    /// Scroll offset in points, 0 with the first cover in the middle. Read only by the covers layer, so a scroll
    /// frame redraws those ~19 covers and not the scroll view and its hundreds of slots.
    @State private var scroll = ScrollOffset()
    @State private var placed = false
    /// The album the scroll itself last settled on: centring it again would fight the momentum.
    @State private var scrolledTo: String?
    /// A click-and-drag moves only the drawing (`drag` points behind the scroll), never the scroll view itself:
    /// a scroll view moved by points drifts by its margins. When the throw has landed, the scroll view catches up
    /// to the album the drawing shows (`settling`) and the drag shrinks back to 0 as it does.
    @State private var drag: CGFloat = 0
    @State private var dragging = false
    @State private var settling: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal, showsIndicators: false) {
                // Not lazy: the empty slots cost nothing, and scrolling to an album lands exactly only when its
                // slot is really laid out.
                HStack(spacing: 0) {
                    ForEach(albums) { Color.clear.frame(width: w, height: w * 1.3).id($0.id) }
                }
                .scrollTargetLayout()
                .overlay(alignment: .topLeading) {
                    CoverLayer(media: media, albums: albums, centred: centred, w: w, scroll: scroll, drag: drag, tap: tap)
                        .contentShape(Rectangle())
                        // Click and drag, as with a finger: the row follows the mouse and lands where the throw would.
                        .gesture(DragGesture(minimumDistance: 4)
                            .onChanged { dragged($0.translation.width) }
                            .onEnded { thrown($0.predictedEndTranslation.width) })
                }
            }
            .contentMargins(.horizontal, max(0, (geo.size.width - w) / 2), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition($position, anchor: .center)
            .scrollClipDisabled() // the stacks spill past the row's edges, as they fade out
            .onScrollGeometryChange(for: CGRect.self) {
                CGRect(x: $0.contentOffset.x + $0.contentInsets.leading, y: 0, width: $0.contentSize.width, height: $0.contentInsets.leading)
            } action: { old, new in
                scroll.offset = new.minX
                if let settling { // keep the drawing where the throw landed while the scroll view catches up
                    drag = abs(new.minX - settling) < 0.5 ? 0 : new.minX - settling
                    if drag == 0 { self.settling = nil }
                }
                // Laid out, or a new row laid out (the playlist arrived after the first cover): only now does a jump
                // to the centred album land where it should.
                if new.height > 0, !dragging, !placed || new.width != old.width {
                    placed = true
                    go(to: centred, animated: false)
                }
            }
        }
        // The scroll settled on an album: that's the one in the middle now.
        .onChange(of: position.viewID(type: String.self)) { _, id in
            guard let id, id != centred else { return }
            scrolledTo = id
            centred = id
        }
        // Moved from outside (a click, the arrows, a new song): glide there.
        // The first one (as the island opens) jumps there: gliding from album 1 would sweep the whole row.
        .onChange(of: centred) { old, new in if placed, new != scrolledTo { go(to: new, animated: old != nil) } }
    }

    private func dragged(_ x: CGFloat) {
        dragging = true
        settling = nil
        let top = CGFloat(albums.count - 1) * w
        // Past the ends it gives, more and more stiffly, like the trackpad's rubber band.
        let v = scroll.offset - x
        let over = v < 0 ? v : v > top ? v - top : 0
        drag = x + over - over / (1 + abs(over) / 120)
    }

    private func thrown(_ x: CGFloat) {
        dragging = false
        let index = min(max(Int(((scroll.offset - x) / w).rounded()), 0), albums.count - 1)
        let target = CGFloat(index) * w
        withAnimation(reduceMotion ? IslandMotion.reduced : .spring(response: 0.4, dampingFraction: 1)) {
            drag = scroll.offset - target
        } completion: {
            guard !dragging else { return }
            // The drawing sits on the album: now the scroll view moves under it, unseen.
            settling = target
            scrolledTo = albums[index].id
            centred = albums[index].id
            go(to: albums[index].id, animated: false)
        }
    }

    /// Scrolls to an album by its id, not a point: SwiftUI keeps re-applying the position while the island
    /// grows and bounces open, and a point would then drift by the row's margin.
    private func go(to id: String?, animated: Bool = true) {
        guard let id, let index = albums.firstIndex(where: { $0.id == id }), abs(scroll.offset - CGFloat(index) * w) > 0.5 else {
            if settling != nil { settling = nil; drag = 0 } // already there: nothing to catch up
            return
        }
        // Already the stored id (a new row laid out under it): SwiftUI would skip the same id again, so this
        // update points near it, and the next one lands on it.
        if position.viewID(type: String.self) == id {
            position.scrollTo(x: CGFloat(index) * w)
            Task { position.scrollTo(id: id, anchor: .center) }
            return
        }
        withAnimation(animated ? (reduceMotion ? IslandMotion.reduced : .spring(response: 0.4, dampingFraction: 1)) : nil) {
            position.scrollTo(id: id, anchor: .center)
        }
    }
}

@MainActor @Observable private final class ScrollOffset { var offset: CGFloat = 0 }

/// The covers you can see, each placed from its distance to the middle, nearest on top.
private struct CoverLayer: View, @MainActor Animatable {
    let media: MediaMonitor
    let albums: [CoverFlow.Album]
    let centred: String?
    let w: CGFloat
    let scroll: ScrollOffset
    /// Points the drawing sits behind the scroll (a click-and-drag); animated, so a throw glides to its album.
    var drag: CGFloat
    let tap: (CoverFlow.Album) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: CGFloat {
        get { drag }
        set { drag = newValue }
    }

    var body: some View {
        let offset = scroll.offset
        let shown = offset - drag // the row as drawn
        let middle = Int((shown / w).rounded())
        let low = min(max(0, middle - 9), albums.count)
        ZStack(alignment: .topLeading) {
            ForEach(low..<max(low, min(albums.count, middle + 10)), id: \.self) { index in
                let d = Double(index) - Double(shown / w)
                let p = CoverFlow.placement(distance: d, width: w, maxDegrees: reduceMotion ? 0 : 62)
                cover(albums[index], distance: d, placement: p)
                    .offset(x: offset + p.x)
                    .zIndex(-abs(d)) // nearer the middle draws (and takes clicks) on top
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func cover(_ album: CoverFlow.Album, distance d: Double, placement p: CoverFlow.Placement) -> some View {
        let image = media.covers[album.key] ?? (album.key == media.currentAlbumKey ? media.artwork : nil)
        return VStack(spacing: 2) {
            Artwork(image: image, size: w, radius: 5)
            // The reflection: the cover's lower part, flipped and fading into the island.
            Artwork(image: image, size: w, radius: 5)
                .scaleEffect(x: 1, y: -1)
                .frame(height: w * 0.28, alignment: .top)
                .clipped()
                .mask(LinearGradient(colors: [.white.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
                .accessibilityHidden(true)
        }
        .scaleEffect(p.scale)
        .rotation3DEffect(.degrees(p.degrees), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
        .brightness(-min(abs(d), 3) * 0.08) // the stack darkens away from the light, like the iPod
        .frame(width: w)
        .contentShape(Rectangle())
        .onTapGesture { tap(album) }
        .help(album.artist.isEmpty ? album.title : "\(album.title) — \(album.artist)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(album.artist.isEmpty ? album.title : "\(album.title), \(album.artist)")
        .accessibilityAddTraits(album.id == centred ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(album.id == centred ? tr("Reproduce este álbum", "Plays this album") : tr("Lo muestra en el centro", "Brings it to the middle"))
        .accessibilityAction { tap(album) }
    }
}
