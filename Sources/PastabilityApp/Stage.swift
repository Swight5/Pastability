import AppKit
import SwiftUI

/// Sizes and positions on the stage: full size in the middle, smaller toward the sides, with even gaps all the way.
nonisolated struct StageGeometry: Sendable {
    let card: CGSize
    var side: CGFloat = 0.56
    /// How many cards from the middle it takes to reach the smallest size.
    var reach: CGFloat = 2
    var gap: CGFloat = 10
    /// Degrees each card turns for every step from the middle, like a hand of cards.
    var lean: CGFloat = 0

    /// The scroll distance from one card to the next.
    var pitch: CGFloat { card.width * side + gap }

    func scale(at distance: CGFloat) -> CGFloat {
        let near = min(abs(distance), reach)
        return side + (1 - side) * (1 + cos(.pi * near / reach)) / 2
    }

    /// How far a card moves from its even place in the row to make room for the larger ones beside it.
    /// This is the extra width of every card between it and the middle.
    func shift(at distance: CGFloat) -> CGFloat {
        let near = min(max(distance, -reach), reach)
        return card.width * (1 - side) / 2 * (near + reach / .pi * sin(.pi * near / reach))
    }

    /// Where the middle of a card ends up, measured from the middle of the stage.
    func position(at distance: CGFloat) -> CGFloat { distance * pitch + shift(at: distance) }

    func angle(at distance: CGFloat) -> CGFloat { lean * min(max(distance, -reach), reach) }

    /// Leaning cards also sink a little, along the arc of the hand.
    func drop(at distance: CGFloat) -> CGFloat {
        let near = min(abs(distance), reach + 1)
        return lean * near * near * 0.7
    }

    func opacity(at distance: CGFloat) -> CGFloat {
        1 - 0.72 * min(max(abs(distance) - 0.7, 0) / 2.3, 1)
    }
}

/// Lets go of a swipe with a card exactly in the middle.
private nonisolated struct CenterSnap: ScrollTargetBehavior {
    let pitch: CGFloat
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        target.rect.origin.x = (target.rect.origin.x / pitch).rounded() * pitch
    }
}

/// 0 while the cards are gathered in the middle, 1 once they are dealt out to the sides.
private final class StageDeal: ObservableObject {
    @Published var spread: CGFloat = 0
}

/// A row of cards with one in the middle at full size. Scrolling grows the next card as it arrives.
struct Stage<Item, ID: Hashable & Sendable, Card: View>: View {
    let items: [Item]
    let id: KeyPath<Item, ID>
    let geometry: StageGeometry
    @Binding var center: ID?
    @ViewBuilder let card: (Item) -> Card

    @StateObject private var deal = StageDeal()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let geometry = geometry
        let spread = reduceMotion ? 1 : deal.spread
        GeometryReader { room in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(items, id: id) { item in
                        card(item)
                            .frame(width: geometry.card.width, height: geometry.card.height)
                            .visualEffect { content, proxy in
                                let middle = (proxy.bounds(of: .scrollView)?.width ?? 0) / 2
                                let away = (proxy.frame(in: .scrollView).midX - middle) / geometry.pitch
                                let gathered = -away * geometry.pitch
                                return content
                                    .scaleEffect(geometry.scale(at: away) * (0.7 + 0.3 * spread))
                                    .rotationEffect(.degrees(geometry.angle(at: away) * spread))
                                    .offset(x: gathered + (geometry.shift(at: away) - gathered) * spread, y: geometry.drop(at: away) * spread)
                                    .opacity(geometry.opacity(at: away) * spread)
                            }
                            // Cards take the space of a small one, and the stage moves them apart from there.
                            .frame(width: geometry.pitch)
                    }
                }
                .frame(height: room.size.height)
                .padding(.horizontal, max((room.size.width - geometry.pitch) / 2, 0))
                .background {
                    let ids = items.map { $0[keyPath: id] }
                    StageScroller(
                        index: center.flatMap(ids.firstIndex) ?? 0, count: ids.count, pitch: geometry.pitch, animates: !reduceMotion
                    ) { if ids.indices.contains($0) { center = ids[$0] } }
                }
                .animation(reduceMotion ? nil : Motion.glide, value: items.map { $0[keyPath: id] })
            }
            .scrollTargetBehavior(CenterSnap(pitch: geometry.pitch))
            .scrollIndicators(.never)
            .scrollClipDisabled()
        }
        .onAppear { withAnimation(reduceMotion ? nil : Motion.deal) { deal.spread = 1 } }
    }
}

// MARK: - Moving the stage

/// Keeps the middle card and the scroll position in step, whoever moves first:
/// a new middle card springs into place, and scrolling reports which card has arrived.
private struct StageScroller: NSViewRepresentable {
    let index: Int
    let count: Int
    let pitch: CGFloat
    let animates: Bool
    let onArrive: (Int) -> Void

    func makeNSView(context: Context) -> StageDriver { StageDriver() }
    func updateNSView(_ driver: StageDriver, context: Context) {
        driver.onArrive = onArrive
        driver.show(index, of: count, pitch: pitch, animates: animates)
    }
}

final class StageDriver: NSView {
    fileprivate var onArrive: (Int) -> Void = { _ in }
    private var index = 0, count = 0
    private var pitch: CGFloat = 1
    private var isPlaced = false
    private var isDriving = false
    /// Fingers are on the row, or a flick is still carrying it.
    private var isSwiped = false
    /// The swipe runs up and down, so the row is moved by hand.
    private var isUpright = false
    private var wheel: Any?
    private var settling: Task<Void, Never>?
    private var link: CADisplayLink?
    private var speed: CGFloat = 0
    private var lastFrame: CFTimeInterval = 0

    private var clip: NSClipView? { enclosingScrollView?.contentView }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    static func inside(_ view: NSView?) -> StageDriver? {
        guard let view else { return nil }
        return view as? StageDriver ?? view.subviews.lazy.compactMap { inside($0) }.first
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        if let wheel { NSEvent.removeMonitor(wheel) }
        wheel = nil
        settling?.cancel()
        halt()
        guard window != nil, let scroll = enclosingScrollView else { return }
        wheel = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in self?.handle(event) == true ? nil : event }
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(swipeBegan), name: NSScrollView.willStartLiveScrollNotification, object: scroll)
        NotificationCenter.default.addObserver(self, selector: #selector(letGo), name: NSScrollView.didEndLiveScrollNotification, object: scroll)
        needsLayout = true
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        // The row has its real width now, so there is somewhere to scroll to.
        if !isPlaced, clip != nil, size.width >= CGFloat(count) * pitch { place() }
    }

    override func layout() {
        super.layout()
        if !isPlaced, clip != nil, frame.width >= CGFloat(count) * pitch { place() }
    }

    fileprivate func show(_ index: Int, of count: Int, pitch: CGFloat, animates: Bool) {
        let isSameSize = abs(pitch - self.pitch) < 0.01
        let isSameCard = index == self.index
        (self.index, self.count, self.pitch) = (index, count, pitch)
        guard isPlaced else { return }
        if !isSameSize || (!isSameCard && !animates) {
            place()
        } else if !isSameCard {
            spring()
        }
    }

    @objc private func swipeBegan() {
        settling?.cancel()
        halt()
        isSwiped = true
    }

    /// Slides the nearest card to the middle once a swipe is over.
    @objc func letGo() {
        isSwiped = false
        guard let clip, link == nil, abs(clip.bounds.minX - target) > 0.5 else { return }
        spring()
    }

    private var target: CGFloat { CGFloat(index) * pitch }

    private func place() {
        halt()
        isPlaced = true
        scroll(to: target)
    }

    private func scroll(to x: CGFloat) {
        guard let clip, let scroll = enclosingScrollView else { return }
        isDriving = true
        clip.scroll(to: NSPoint(x: x, y: clip.bounds.minY))
        scroll.reflectScrolledClipView(clip)
        isDriving = false
    }

    /// Only a swipe picks a card. SwiftUI also moves the row while laying it out, and then it goes back where it was.
    @objc private func moved() {
        guard isPlaced, !isDriving, let clip else { return }
        if isSwiped {
            pickNearest()
        } else if link == nil, abs(clip.bounds.minX - target) > 0.5 {
            scroll(to: target)
        }
    }

    private func pickNearest() {
        guard let clip, count > 0 else { return }
        let nearest = min(max(Int((clip.bounds.minX / pitch).rounded()), 0), count - 1)
        guard nearest != index else { return }
        index = nearest
        onArrive(nearest)
    }

    // MARK: Wheel

    /// The row runs sideways, so an ordinary wheel or an up-and-down swipe moves it too.
    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === window, let scroll = enclosingScrollView, let content = window?.contentView,
              content.hitTest(content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow)?.isDescendant(of: scroll) == true
        else { return false }
        let x = event.scrollingDeltaX, y = event.scrollingDeltaY
        guard event.hasPreciseScrollingDeltas else {
            // One click of the wheel, one card.
            let turn = abs(y) > abs(x) ? y : x
            let next = min(max(index + (turn < 0 ? 1 : -1), 0), count - 1)
            if turn != 0, next != index { onArrive(next) }
            return true
        }
        if event.phase == .began || (event.phase == [] && event.momentumPhase == []) { isUpright = abs(y) > abs(x) }
        guard isUpright else { return false }
        swipe(by: -y)
        // A flick carries on by itself just after the fingers lift.
        if event.momentumPhase == .ended || event.phase == .cancelled {
            letGo()
        } else if event.phase == .ended || (event.phase == [] && event.momentumPhase == []) {
            settling = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(80))
                if !Task.isCancelled { self?.letGo() }
            }
        }
        return true
    }

    func swipe(by distance: CGFloat) {
        guard isPlaced, let clip else { return }
        swipeBegan()
        scroll(to: min(max(clip.bounds.minX + distance, 0), CGFloat(count - 1) * pitch))
        pickNearest()
    }

    // MARK: Spring

    private func spring() {
        guard link == nil else { return }  // Already moving: it carries its speed to the new target.
        speed = 0
        lastFrame = 0
        let link = displayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func halt() {
        link?.invalidate()
        link = nil
        speed = 0
    }

    @objc private func step(_ link: CADisplayLink) {
        guard let clip else { return halt() }
        let elapsed = lastFrame == 0 ? 1 / 120 : min(link.timestamp - lastFrame, 1 / 20)
        lastFrame = link.timestamp
        var x = clip.bounds.minX
        // Settles in about a third of a second, with a hint of give.
        let stiffness: CGFloat = 270, damping: CGFloat = 27
        for _ in 0..<4 {
            let slice = CGFloat(elapsed) / 4
            speed += (stiffness * (target - x) - damping * speed) * slice
            x += speed * slice
        }
        if abs(target - x) < 0.3, abs(speed) < 6 {
            halt()
            x = target
        }
        scroll(to: x)
    }
}
