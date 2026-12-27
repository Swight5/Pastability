import AppKit
import PastabilityCore
import SwiftUI

// MARK: - Model

/// A color being collected or changed.
struct ColorDraft: Equatable {
    /// Set while changing a color you already have.
    var editing: UUID?
    /// The number in its serial.
    var number: Int
    /// What the code field says. It may not be a color yet.
    var code: String
    private(set) var value: OKLCH
    /// The color exactly as it was picked or typed, until a slider moves.
    private var exact: ParsedColor?
    var name: String
    var note = ""
    var origin: ColorPin.Origin
    var source: String?
    var date = Date()
    /// The name was typed, so a change of color leaves it alone.
    var isNamed = false

    init(number: Int, color: ParsedColor, name: String? = nil, origin: ColorPin.Origin, source: String? = nil) {
        self.number = number
        self.code = color.hexString
        self.value = color.oklch
        self.exact = color
        self.name = name ?? ColorPin.suggestedName(for: color)
        self.isNamed = name != nil
        self.origin = origin
        self.source = source
    }

    init(changing pin: ColorPin) {
        self.init(number: pin.number, color: pin.color, name: pin.name, origin: pin.origin, source: pin.sourceAppName)
        editing = pin.id
        note = pin.note
        date = pin.createdAt
    }

    var color: ParsedColor { exact ?? value.color }
    var serial: String { ColorPin.serial(number) }
    var isCodeValid: Bool { ParsedColor(hex: code)?.hexString == color.hexString }

    mutating func type(_ text: String) {
        code = text
        guard let typed = ParsedColor(hex: text), typed.alpha > 0.99 else { return }
        exact = typed
        let hue = value.hue
        value = typed.oklch
        // A gray has no hue of its own, so the slider stays where it was.
        if value.chroma < 0.004 { value.hue = hue }
        rename()
    }

    mutating func use(_ color: ParsedColor) {
        exact = color
        value = color.oklch
        code = color.hexString
        rename()
    }

    mutating func move(_ change: (inout OKLCH) -> Void) {
        change(&value)
        exact = nil
        code = value.color.hexString
        rename()
    }

    private mutating func rename() {
        if !isNamed { name = ColorPin.suggestedName(for: color) }
    }
}

/// Where you are on the wall, how close, and what is picked.
@Observable
final class ColorWallModel {
    enum Side: Hashable { case wall, mine, copied }

    var side = Side.wall
    /// A serial number on the wall.
    var selected: Int?
    var selectedPin: UUID?
    /// Under the pointer, and where that is.
    private(set) var pointed: Int?
    private(set) var pointer: CGPoint?
    /// The pin is in your hand: the next click drops it.
    var isHoldingPin = false { didSet { if !isHoldingPin { pointer = nil } } }
    /// What a search found. Nil means everything.
    private(set) var matches: Set<Int>?
    private(set) var zoom: CGFloat = 1
    private(set) var center = CGPoint(x: 0.5, y: 0.5)
    private(set) var viewport = CGSize(width: 614, height: 300)
    var draft: ColorDraft?
    var draftSurface = Surface.island
    /// The code or serial that was copied last, shown for a moment.
    private(set) var justCopied: String?
    @ObservationIgnored private var copiedTask: Task<Void, Never>?

    var geometry: WallGeometry { WallGeometry(viewport: viewport, zoom: zoom, center: center) }

    // MARK: Columns

    /// How far the hues are turned, so that your favorite sits in the middle.
    static var turn: Int {
        let columns = ColorAtlas.columns
        return (Int((Theme.shared.look.wallHue / 360 * Double(columns)).rounded()) - columns / 2 + columns * 2) % columns
    }
    /// Grays and named colors have no hue order to turn.
    static let firstFixedRow = ColorAtlas.rooms.first { $0.name == "Grays" }?.rows.lowerBound ?? ColorAtlas.rows

    static func number(column: Int, row: Int) -> Int {
        let columns = ColorAtlas.columns
        return row * columns + (row < firstFixedRow ? (column + turn) % columns : column) + 1
    }

    static func place(of number: Int) -> (column: Int, row: Int) {
        let columns = ColorAtlas.columns, column = (number - 1) % columns, row = (number - 1) / columns
        return (row < firstFixedRow ? (column - turn + columns) % columns : column, row)
    }

    // MARK: Moving

    func resize(_ size: CGSize) {
        guard size.width > 10, size.height > 10, size != viewport else { return }
        viewport = size
        move(to: center, zoom: zoom)
    }

    private func move(to center: CGPoint, zoom: CGFloat) {
        let next = WallGeometry(viewport: viewport, zoom: min(max(zoom, 1), WallGeometry.mostZoom(viewport)), center: center)
        self.zoom = next.zoom
        self.center = next.inside(center)
    }

    func pan(by offset: CGSize) {
        let size = geometry.size
        move(to: CGPoint(x: center.x - offset.width / size.width, y: center.y - offset.height / size.height), zoom: zoom)
    }

    /// Zooms while the spot under the pointer stays put.
    func zoom(by factor: CGFloat, around anchor: CGPoint? = nil) {
        let anchor = anchor ?? CGPoint(x: viewport.width / 2, y: viewport.height / 2)
        let before = geometry
        let spot = CGPoint(x: (anchor.x - before.origin.x) / before.size.width, y: (anchor.y - before.origin.y) / before.size.height)
        let after = WallGeometry(viewport: viewport, zoom: min(max(zoom * factor, 1), WallGeometry.mostZoom(viewport)), center: center)
        move(to: CGPoint(
            x: spot.x + (viewport.width / 2 - anchor.x) / after.size.width,
            y: spot.y + (viewport.height / 2 - anchor.y) / after.size.height
        ), zoom: after.zoom)
    }

    func center(on spot: CGPoint) { move(to: spot, zoom: zoom) }
    func showAll() { move(to: CGPoint(x: 0.5, y: 0.5), zoom: 1) }
    var canZoomIn: Bool { zoom < WallGeometry.mostZoom(viewport) - 0.01 }
    var canZoomOut: Bool { zoom > 1.01 }

    /// Flies to a color and close enough to read its label.
    func fly(to number: Int) {
        selected = number
        let place = Self.place(of: number)
        move(to: WallGeometry.spot(place), zoom: max(zoom, WallGeometry.mostZoom(viewport) * 0.72))
    }

    /// Moves just far enough to bring a color into view.
    private func reveal(_ number: Int) {
        let frame = geometry.frame(Self.place(of: number)).insetBy(dx: -geometry.tile.width, dy: -geometry.tile.height)
        var offset = CGSize.zero
        if frame.minX < 0 { offset.width = -frame.minX } else if frame.maxX > viewport.width { offset.width = viewport.width - frame.maxX }
        if frame.minY < 0 { offset.height = -frame.minY } else if frame.maxY > viewport.height { offset.height = viewport.height - frame.maxY }
        if offset != .zero { pan(by: offset) }
    }

    func step(columns: Int = 0, rows: Int = 0) {
        guard let selected else {
            let middle = geometry.place(at: CGPoint(x: viewport.width / 2, y: viewport.height / 2)) ?? (ColorAtlas.columns / 2, 7)
            self.selected = Self.number(column: middle.column, row: middle.row)
            return
        }
        let place = Self.place(of: selected)
        // Hues go round in a circle.
        let column = (place.column + columns + ColorAtlas.columns) % ColorAtlas.columns
        let row = min(max(place.row + rows, 0), ColorAtlas.rows - 1)
        let next = Self.number(column: column, row: row)
        self.selected = next
        reveal(next)
    }

    // MARK: Searching

    func find(_ query: String) {
        matches = ColorAtlas.matches(for: query)
        guard let matches, !matches.isEmpty else {
            if matches == nil { showAll() }
            return
        }
        if matches.count == 1, let only = matches.first { return fly(to: only) }
        // Come closer if everything that was found hangs together.
        let places = matches.map(Self.place)
        let columns = places.map(\.column), rows = places.map(\.row)
        guard let left = columns.min(), let right = columns.max(), let top = rows.min(), let bottom = rows.max() else { return }
        let wide = CGFloat(right - left + 3), high = CGFloat(bottom - top + 3)
        let middle = CGPoint(x: (CGFloat(left + right) / 2 + 0.5) / WallGeometry.columns, y: (CGFloat(top + bottom) / 2 + 0.5) / WallGeometry.rows)
        var close = min(WallGeometry.columns / wide, WallGeometry.mostZoom(viewport))
        while close > 1, WallGeometry(viewport: viewport, zoom: close, center: middle).tile.height * high > viewport.height { close *= 0.94 }
        move(to: middle, zoom: close)
    }

    // MARK: Pointing

    func point(at spot: CGPoint?) {
        let place = spot.flatMap { geometry.place(at: $0) }
        let number = place.map { Self.number(column: $0.column, row: $0.row) }
        if pointer != spot { pointer = spot }
        if pointed != number { pointed = number }
    }

    func noteCopy(_ text: String) {
        copiedTask?.cancel()
        justCopied = text
        copiedTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1300))
            if !Task.isCancelled { self.justCopied = nil }
        }
    }
}

// MARK: - Geometry

/// The wall seen through a window: which color is where.
struct WallGeometry: Equatable {
    static let columns = CGFloat(ColorAtlas.columns), rows = CGFloat(ColorAtlas.rows)
    /// A color this wide has room for its serial and its code.
    static let widest: CGFloat = 98

    let viewport: CGSize
    let zoom: CGFloat
    let center: CGPoint

    static func mostZoom(_ viewport: CGSize) -> CGFloat { max(widest / (viewport.width / columns), 1.5) }
    static func spot(_ place: (column: Int, row: Int)) -> CGPoint {
        CGPoint(x: (CGFloat(place.column) + 0.5) / columns, y: (CGFloat(place.row) + 0.5) / rows)
    }

    /// At first the whole wall fits the window. Coming closer, the colors take the shape of paint chips.
    var tile: CGSize {
        let width = viewport.width / Self.columns * zoom, fit = viewport.height / Self.rows * zoom
        let close = min(max((zoom - 1) / 3, 0), 1)
        return CGSize(width: width, height: fit + (width / 1.5 - fit) * close)
    }
    var size: CGSize { CGSize(width: tile.width * Self.columns, height: tile.height * Self.rows) }
    var origin: CGPoint { CGPoint(x: viewport.width / 2 - center.x * size.width, y: viewport.height / 2 - center.y * size.height) }

    /// Never shows anything past the edge of the wall.
    func inside(_ center: CGPoint) -> CGPoint {
        let half = CGSize(width: min(viewport.width / size.width / 2, 0.5), height: min(viewport.height / size.height / 2, 0.5))
        return CGPoint(x: min(max(center.x, half.width), 1 - half.width), y: min(max(center.y, half.height), 1 - half.height))
    }

    func frame(_ place: (column: Int, row: Int)) -> CGRect {
        CGRect(x: origin.x + CGFloat(place.column) * tile.width, y: origin.y + CGFloat(place.row) * tile.height, width: tile.width, height: tile.height)
    }

    func place(at point: CGPoint) -> (column: Int, row: Int)? {
        guard point.x >= 0, point.y >= 0, point.x <= viewport.width, point.y <= viewport.height else { return nil }
        let column = Int(((point.x - origin.x) / tile.width).rounded(.down)), row = Int(((point.y - origin.y) / tile.height).rounded(.down))
        guard (0..<ColorAtlas.columns).contains(column), (0..<ColorAtlas.rows).contains(row) else { return nil }
        return (column, row)
    }

    var visibleColumns: ClosedRange<Int> {
        let first = max(Int((-origin.x / tile.width).rounded(.down)), 0)
        return first...max(first, min(Int(((viewport.width - origin.x) / tile.width).rounded(.down)), ColorAtlas.columns - 1))
    }
    var visibleRows: ClosedRange<Int> {
        let first = max(Int((-origin.y / tile.height).rounded(.down)), 0)
        return first...max(first, min(Int(((viewport.height - origin.y) / tile.height).rounded(.down)), ColorAtlas.rows - 1))
    }
}

/// The whole wall as a picture with one pixel for each color. Drawn without smoothing, it stays sharp at any size.
private enum WallPicture {
    private static var wall: (turn: Int, image: CGImage)?
    private static var veil: (turn: Int, matches: Set<Int>, image: CGImage)?

    static func colors() -> CGImage? {
        let turn = ColorWallModel.turn
        if let wall, wall.turn == turn { return wall.image }
        let image = make(.noneSkipFirst) { ColorAtlas.codes[$0 - 1] }
        wall = image.map { (turn, $0) }
        return image
    }

    /// Darkens everything a search didn't find.
    static func shade(besides matches: Set<Int>) -> CGImage? {
        let turn = ColorWallModel.turn
        if let veil, veil.turn == turn, veil.matches == matches { return veil.image }
        let image = make(.premultipliedFirst) { matches.contains($0) ? 0 : 0xDC00_0000 }
        veil = image.map { (turn, matches, $0) }
        return image
    }

    private static func make(_ alpha: CGImageAlphaInfo, _ pixel: (Int) -> UInt32) -> CGImage? {
        let columns = ColorAtlas.columns, rows = ColorAtlas.rows
        var pixels = [UInt32](repeating: 0, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns { pixels[row * columns + column] = pixel(ColorWallModel.number(column: column, row: row)).littleEndian }
        }
        guard let data = CGDataProvider(data: pixels.withUnsafeBufferPointer { Data(buffer: $0) } as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(
            width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: alpha.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}

// MARK: - Drawing

/// The wall, your pins on it and the color you are looking at. Animates between two views of the wall.
private struct WallCanvas: View, nonisolated Animatable {
    nonisolated var zoom: CGFloat
    nonisolated var x: CGFloat
    nonisolated var y: CGFloat
    let wall: ColorWallModel
    let pins: [ColorPin]

    nonisolated var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(zoom, AnimatablePair(x, y)) }
        set { (zoom, x, y) = (newValue.first, newValue.second.first, newValue.second.second) }
    }

    var body: some View {
        let geometry = WallGeometry(viewport: wall.viewport, zoom: zoom, center: CGPoint(x: x, y: y))
        ZStack(alignment: .topLeading) {
            Canvas { context, _ in paint(&context, geometry) }
            if wall.matches == nil { ForEach(places(geometry), id: \.id) { place in
                DoodleView(doodle: .mappin, size: place.size)
                    // The tip of the pin touches the color.
                    .position(x: place.tip.x, y: place.tip.y - place.size * 0.44)
                    .transition(.offset(y: -60).combined(with: .opacity))
            } }
            if let selected = wall.selected, !wall.isHoldingPin {
                PickedChip(number: selected, frame: geometry.frame(ColorWallModel.place(of: selected)), isCopied: wall.justCopied != nil)
            }
        }
        .allowsHitTesting(false)
    }

    private struct Place { let id: UUID; let tip: CGPoint; let size: CGFloat }

    /// The newest pins that are in view.
    private func places(_ geometry: WallGeometry) -> [Place] {
        let size = min(max(geometry.tile.width * 0.42, 17), 34)
        return pins.prefix(80).compactMap { pin in
            let frame = geometry.frame(ColorWallModel.place(of: WallPins.nearest(to: pin.hex)))
            let tip = CGPoint(x: frame.midX + frame.width * (frame.width > 50 ? 0.3 : 0), y: frame.minY + frame.height * 0.5)
            guard CGRect(origin: .zero, size: geometry.viewport).insetBy(dx: -10, dy: -10).contains(tip) else { return nil }
            return Place(id: pin.id, tip: tip, size: size)
        }
    }

    private func paint(_ context: inout GraphicsContext, _ view: WallGeometry) {
        let tile = view.tile, bounds = CGRect(origin: view.origin, size: view.size)
        let columns = view.visibleColumns, rows = view.visibleRows
        if tile.width < 24 {
            guard let picture = WallPicture.colors() else { return }
            context.draw(Image(decorative: picture, scale: 1).interpolation(.none), in: bounds)
            if let matches = wall.matches, let shade = WallPicture.shade(besides: matches) {
                context.draw(Image(decorative: shade, scale: 1).interpolation(.none), in: bounds)
            }
            // Black lines between the colors, thin enough to disappear from far away.
            let gap = min(tile.width * 0.07, 1.6)
            var lines = Path()
            for column in columns { lines.addRect(CGRect(x: view.origin.x + CGFloat(column) * tile.width - gap / 2, y: 0, width: gap, height: view.viewport.height)) }
            for row in rows { lines.addRect(CGRect(x: 0, y: view.origin.y + CGFloat(row) * tile.height - gap / 2, width: view.viewport.width, height: gap)) }
            // The rooms stand a little further apart.
            for room in ColorAtlas.rooms.dropFirst() {
                lines.addRect(CGRect(x: 0, y: view.origin.y + CGFloat(room.rows.lowerBound) * tile.height - gap * 1.5, width: view.viewport.width, height: gap * 3))
            }
            context.fill(lines, with: .color(.black))
            return
        }
        // Close up: separate chips, and closer still, with a paper label like the ones in a paint shop.
        let gap = min(tile.width * 0.05, 3)
        for row in rows {
            for column in columns {
                let number = ColorWallModel.number(column: column, row: row)
                PaintChip.draw(
                    number, in: view.frame((column, row)).insetBy(dx: gap / 2, dy: gap / 2), tile: tile,
                    strength: wall.matches?.contains(number) ?? true ? 1 : 0.14, context: context
                )
            }
        }
    }
}

/// One color as it looks up close.
private enum PaintChip {
    static func radius(_ tile: CGSize) -> CGFloat { min(tile.height * 0.16, 8) }

    static func draw(_ number: Int, in frame: CGRect, tile: CGSize, strength: Double = 1, context: GraphicsContext) {
        let radius = radius(tile), foot = tile.height * 0.46, code = ColorAtlas.codes[number - 1]
        let label = min(max((tile.width - 58) / 12, 0), 1)
        var chip = context
        chip.opacity = strength
        chip.fill(Path(roundedRect: frame, cornerRadius: radius, style: .continuous), with: .color(Color(hex: code)))
        guard label > 0 else { return }
        chip.opacity = strength * label
        let paper = CGRect(x: frame.minX, y: frame.maxY - foot, width: frame.width, height: foot)
        chip.fill(Path(roundedRect: paper, cornerRadii: RectangleCornerRadii(bottomLeading: radius, bottomTrailing: radius), style: .continuous), with: .color(Brand.paper))
        let size = min(tile.width * 0.112, 11)
        chip.draw(
            Text(ColorAtlas.serial(number)).font(.system(size: size, weight: .heavy, design: .rounded)).foregroundStyle(Brand.ink),
            at: CGPoint(x: paper.minX + size * 0.7, y: paper.midY - size * 0.6), anchor: .leading
        )
        chip.draw(
            Text(String(format: "#%06X", code)).font(.system(size: size * 0.88, weight: .medium, design: .rounded)).foregroundStyle(SlipTone.paper.secondary),
            at: CGPoint(x: paper.minX + size * 0.7, y: paper.midY + size * 0.5), anchor: .leading
        )
    }
}

/// Remembers which color on the wall is closest to each pin.
enum WallPins {
    private static var known: [String: Int] = [:]
    static func nearest(to hex: String) -> Int {
        if let number = known[hex] { return number }
        let number = ParsedColor(hex: hex).map { ColorAtlas.nearest(to: $0).number } ?? 1
        known[hex] = number
        return number
    }
}

/// The picked color, lifted off the wall like the front card of the logo.
private struct PickedChip: View {
    let number: Int
    let frame: CGRect
    let isCopied: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isSmall = frame.width < 58
        let size = isSmall ? CGSize(width: max(frame.width * 1.5, 26), height: max(frame.height * 1.5, 18)) : CGSize(width: frame.width + 4, height: frame.height + 4)
        let shape = RoundedRectangle(cornerRadius: min(size.height * 0.2, 9), style: .continuous)
        let line = isSmall ? 1.5 : 2.5
        ZStack {
            shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: line)).offset(x: isSmall ? -2.5 : -4, y: isSmall ? -2.5 : -4)
            if isSmall {
                shape.fill(Color(hex: ColorAtlas.codes[number - 1]))
            } else {
                Canvas { context, size in PaintChip.draw(number, in: CGRect(origin: .zero, size: size), tile: frame.size, context: context) }.clipShape(shape)
            }
            shape.stroke(Brand.ink, lineWidth: line * 2)
            shape.stroke(Brand.paper, lineWidth: line)
        }
        .frame(width: size.width, height: size.height)
        .overlay {
            if isCopied { CopiedBurst(size: 46, seed: Theme.shared.look.bursts ? number : nil).fixedSize().transition(reduceMotion ? .opacity : .scale(scale: 0.3).combined(with: .opacity)) }
        }
        .animation(reduceMotion ? nil : Motion.pop, value: isCopied)
        .position(x: frame.midX, y: frame.midY)
    }
}

// MARK: - The wall you can touch

struct ColorWallSurface: View {
    let controller: PastabilityController
    let surface: Surface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var wall: ColorWallModel { controller.wall }

    var body: some View {
        HStack(spacing: 0) {
            RoomLabels(wall: wall).frame(width: 52)
            GeometryReader { room in
                WallCanvas(zoom: wall.zoom, x: wall.center.x, y: wall.center.y, wall: wall, pins: controller.colors.pins)
                    .overlay { WallTouch(wall: wall, actions: actions) }
                    .overlay(alignment: .bottomTrailing) {
                        if wall.zoom > 1.2 { MiniMap(wall: wall).padding(10).transition(.scale(scale: 0.6, anchor: .bottomTrailing).combined(with: .opacity)) }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay { loupe }
                    .onChange(of: room.size, initial: true) { _, size in wall.resize(size) }
                    .animation(reduceMotion ? nil : Motion.glide, value: wall.zoom > 1.2)
            }
        }
        .onAppear { if !controller.searchQuery.isEmpty || wall.matches != nil { wall.find(controller.searchQuery) } }
        .onChange(of: controller.searchQuery) { _, query in
            withAnimation(reduceMotion ? nil : Motion.glide) { wall.find(query) }
        }
        .accessibilityElement()
        .accessibilityLabel("Color wall with \(ColorAtlas.count) colors")
        .accessibilityValue(wall.selected.flatMap(ColorAtlas.color).map { "\($0.name), \($0.serial), \($0.hexString)" } ?? "Nothing picked")
        .accessibilityAdjustableAction { wall.step(columns: $0 == .increment ? 1 : -1) }
    }

    private var actions: WallTouch.Actions {
        WallTouch.Actions(
            pick: { number in
                withAnimation(reduceMotion ? nil : Motion.snap) { wall.selected = number }
                if wall.isHoldingPin { controller.dropPin(on: number, surface: surface) }
            },
            copy: { controller.copyColor(at: $0) },
            copySerial: { number in
                wall.selected = number
                controller.copySerial(ColorAtlas.serial(number))
            },
            pin: { controller.dropPin(on: $0, surface: surface) }
        )
    }

    /// A name tag next to the pointer, for colors too small to carry their own label.
    @ViewBuilder
    private var loupe: some View {
        if let spot = wall.pointer, let number = wall.pointed {
            if wall.isHoldingPin {
                DoodleView(doodle: .mappin, size: 46, isLively: true)
                    .position(x: spot.x, y: spot.y - 21)
                    .allowsHitTesting(false)
            }
            if wall.geometry.tile.width < 58 || wall.isHoldingPin {
                let size = CGSize(width: 188, height: 50), lift: CGFloat = wall.isHoldingPin ? 78 : 42
                let above = spot.y > lift + size.height / 2 + 4
                ColorTag(number: number)
                    .frame(width: size.width, height: size.height)
                    .position(
                        x: min(max(spot.x, size.width / 2 + 6), wall.viewport.width - size.width / 2 - 4),
                        y: above ? spot.y - lift : spot.y + 44
                    )
                    .allowsHitTesting(false)
            }
        }
    }
}

/// Serial, code and name of one color on a slip of paper.
private struct ColorTag: View {
    let number: Int
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        let color = ColorAtlas.color(number)
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(hex: ColorAtlas.codes[number - 1]))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Brand.ink, lineWidth: 2))
                .frame(width: 38)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(color?.serial ?? "").font(.system(size: 12, weight: .heavy))
                    Text(color?.hexString ?? "").font(.system(size: 11, weight: .semibold)).foregroundStyle(SlipTone.paper.secondary)
                }
                Text(color?.name ?? "").font(.system(size: 11, weight: .semibold)).foregroundStyle(SlipTone.paper.secondary)
            }
            .foregroundStyle(Brand.ink)
            .lineLimit(1)
            .fixedSize()
            Spacer(minLength: 0)
        }
        .padding(7)
        .background {
            ZStack {
                shape.fill(Brand.cobalt).overlay(shape.stroke(Brand.ink, lineWidth: 2)).offset(x: -3, y: -3)
                shape.fill(Brand.paper).overlay(shape.stroke(Brand.ink, lineWidth: 2))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The names of the rooms, down the side. They stay in view while their room is.
private struct RoomLabels: View {
    let wall: ColorWallModel
    @Environment(\.slipTone) private var tone
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: CGFloat = 13

    /// Where each name goes. A name stays with its room, and never covers the next one.
    private var places: [(room: ColorAtlas.Room, y: CGFloat, shows: Bool)] {
        let geometry = wall.geometry
        var limit = geometry.viewport.height - Self.height
        return ColorAtlas.rooms.reversed().map { room in
            let top = geometry.frame((0, room.rows.lowerBound)).minY, bottom = geometry.frame((0, room.rows.upperBound)).minY
            let y = min(max(top, 0), limit)
            let shows = bottom > 4 && top < geometry.viewport.height - 4
            if shows { limit = y - Self.height }
            return (room, y, shows)
        }
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(places, id: \.room.name) { room, y, shows in
                Button {
                    withAnimation(reduceMotion ? nil : Motion.glide) { wall.visit(room) }
                } label: {
                    Text(room.name).font(.system(size: 10.5, weight: .bold)).foregroundStyle(tone.secondary).frame(height: Self.height)
                }
                .buttonStyle(DipButtonStyle())
                .help("Go to \(room.name.lowercased()) colors")
                .padding(.trailing, 7)
                .offset(y: y)
                .opacity(shows ? 1 : 0)
                .disabled(!shows)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        .clipped()
    }
}

extension ColorWallModel {
    /// Fills the window with one room.
    func visit(_ room: ColorAtlas.Room) {
        let middle = CGPoint(x: center.x, y: (CGFloat(room.rows.lowerBound + room.rows.upperBound) / 2) / WallGeometry.rows)
        zoom(by: max(3.4, zoom) / zoom)
        center(on: middle)
    }
}

/// The whole wall in the corner, with a frame around the part you see. Drag the frame to travel.
private struct MiniMap: View {
    let wall: ColorWallModel

    var body: some View {
        let width: CGFloat = 104, height = width * min(max(wall.viewport.height / wall.viewport.width, 0.45), 0.9)
        let geometry = wall.geometry
        let part = CGSize(width: wall.viewport.width / geometry.size.width, height: wall.viewport.height / geometry.size.height)
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        ZStack(alignment: .topLeading) {
            if let picture = WallPicture.colors() { Image(decorative: picture, scale: 1).interpolation(.medium).resizable() }
            Rectangle().stroke(Brand.ink, lineWidth: 3).overlay(Rectangle().stroke(Brand.paper, lineWidth: 1.5))
                .frame(width: max(width * part.width, 8), height: max(height * part.height, 6))
                .position(x: width * wall.center.x, y: height * wall.center.y)
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay(shape.stroke(Brand.paper, lineWidth: 2))
        .background(shape.stroke(Brand.ink, lineWidth: 6))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { wall.center(on: CGPoint(x: $0.location.x / width, y: $0.location.y / height)) })
        .accessibilityHidden(true)
    }
}

/// Turns the pointer, wheel and trackpad into looking around.
private struct WallTouch: NSViewRepresentable {
    struct Actions {
        let pick: (Int) -> Void
        let copy: (Int) -> Void
        let copySerial: (Int) -> Void
        let pin: (Int) -> Void
    }
    let wall: ColorWallModel
    let actions: Actions

    func makeNSView(context: Context) -> WallTouchView { WallTouchView(wall: wall, actions: actions) }
    func updateNSView(_ view: WallTouchView, context: Context) {
        view.actions = actions
        if view.isHoldingPin != wall.isHoldingPin {
            view.isHoldingPin = wall.isHoldingPin
            view.window?.invalidateCursorRects(for: view)
        }
    }

    final class WallTouchView: NSView {
        private let wall: ColorWallModel
        var actions: Actions
        var isHoldingPin = false
        private var pressed: CGPoint?
        private var hasMoved = false
        /// Decided when a swipe starts, so it doesn't change halfway.
        private var swipeZooms = false

        init(wall: ColorWallModel, actions: Actions) {
            self.wall = wall
            self.actions = actions
            super.init(frame: .zero)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }
        required init?(coder: NSCoder) { nil }

        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func resetCursorRects() { addCursorRect(bounds, cursor: isHoldingPin ? .crosshair : (wall.canZoomOut ? .openHand : .pointingHand)) }

        private func spot(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }
        private func number(at spot: CGPoint) -> Int? { wall.geometry.place(at: spot).map { ColorWallModel.number(column: $0.column, row: $0.row) } }

        override func mouseEntered(with event: NSEvent) { wall.point(at: spot(event)) }
        override func mouseMoved(with event: NSEvent) { wall.point(at: spot(event)) }
        override func mouseExited(with event: NSEvent) { wall.point(at: nil) }

        override func mouseDown(with event: NSEvent) {
            pressed = spot(event)
            hasMoved = false
        }

        override func mouseDragged(with event: NSEvent) {
            guard let pressed else { return }
            let spot = spot(event)
            if !hasMoved, hypot(spot.x - pressed.x, spot.y - pressed.y) < 4 { return }
            hasMoved = true
            if isHoldingPin { return wall.point(at: spot) }
            NSCursor.closedHand.set()
            wall.point(at: nil)
            wall.pan(by: CGSize(width: event.deltaX, height: event.deltaY))
        }

        override func mouseUp(with event: NSEvent) {
            defer { pressed = nil }
            let spot = spot(event)
            window?.invalidateCursorRects(for: self)
            wall.point(at: spot)
            guard !hasMoved || isHoldingPin, let number = number(at: spot) else { return }
            if event.clickCount == 2, !isHoldingPin { actions.copy(number) } else { actions.pick(number) }
        }

        override func scrollWheel(with event: NSEvent) {
            let isWheel = !event.hasPreciseScrollingDeltas
            if isWheel || event.phase == .began || (event.phase == [] && event.momentumPhase == []) {
                swipeZooms = isWheel || event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option)
                    || (!wall.canZoomOut && abs(event.scrollingDeltaY) >= abs(event.scrollingDeltaX))
            }
            if swipeZooms {
                // Letting go of a zoom shouldn't keep it going.
                guard event.momentumPhase == [] else { return }
                wall.zoom(by: exp(event.scrollingDeltaY * (isWheel ? 0.09 : 0.008)), around: spot(event))
            } else {
                wall.pan(by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY))
            }
            wall.point(at: spot(event))
        }

        override func magnify(with event: NSEvent) {
            wall.zoom(by: 1 + event.magnification, around: spot(event))
            wall.point(at: spot(event))
        }

        override func smartMagnify(with event: NSEvent) {
            withAnimation(Motion.glide) {
                if wall.zoom > 3 { wall.showAll() } else { wall.zoom(by: 5, around: spot(event)) }
            }
        }

        override func menu(for event: NSEvent) -> NSMenu? {
            guard let number = number(at: spot(event)) else { return nil }
            wall.selected = number
            let menu = NSMenu()
            menu.addItem(ClosureItem.make("Copy Code") { [actions] in actions.copy(number) })
            menu.addItem(ClosureItem.make("Copy Serial Number") { [actions] in actions.copySerial(number) })
            menu.addItem(.separator())
            menu.addItem(ClosureItem.make("Pin This Color…") { [actions] in actions.pin(number) })
            return menu
        }
    }
}

/// A menu item that runs a closure.
enum ClosureItem {
    private final class Runner: NSObject {
        let run: () -> Void
        init(_ run: @escaping () -> Void) { self.run = run }
        @objc func fire() { run() }
    }

    static func make(_ title: String, _ run: @escaping () -> Void) -> NSMenuItem {
        let runner = Runner(run)
        let item = NSMenuItem(title: title, action: #selector(Runner.fire), keyEquivalent: "")
        item.target = runner
        // A menu item only borrows its target, so it also holds on to it here.
        item.representedObject = runner
        return item
    }
}
