import AppKit
import SwiftUI

/// The measures of a dialog's card.
enum DialogMetrics {
    static let width: CGFloat = 400
    /// Round the card's rows, whose corners follow its own.
    static let inset: CGFloat = 8
    static let corner: CGFloat = 18
    /// Between a dialog's parts: its heading, what it asks and its buttons.
    static let gap: CGFloat = 8
    /// Between rows of one part: two fields, two buttons.
    static let rowGap: CGFloat = 6
    static let rowHeight: CGFloat = 44
    static let fieldHeight: CGFloat = 42
    static let fieldCorner: CGFloat = 10
    /// How far a row's words stand in.
    static let rowInset: CGFloat = 14
    static let tile: CGFloat = 48
}

private struct DialogPaletteKey: EnvironmentKey {
    static let defaultValue = DialogPalette.dark
}

extension EnvironmentValues {
    /// The colours a dialog's card and buttons draw in: the dark ones unless the dialog sets the light ones (bug-990).
    var dialogPalette: DialogPalette {
        get { self[DialogPaletteKey.self] }
        set { self[DialogPaletteKey.self] = newValue }
    }
}

/// Whether a dialog's parts are in their places. Off for the moment before it moves in (DialogPanel.show).
@Observable
final class DialogArrival {
    var isDone = true
}

private struct DialogArrivalKey: EnvironmentKey {
    static let defaultValue: DialogArrival? = nil
}

extension EnvironmentValues {
    var dialogArrival: DialogArrival? {
        get { self[DialogArrivalKey.self] }
        set { self[DialogArrivalKey.self] = newValue }
    }
}

extension MotionStep {
    var animation: Animation { .timingCurve(curve.x1, curve.y1, curve.x2, curve.y2, duration: duration).delay(delay) }
    /// The same, or none with Reduce motion.
    var moving: Animation? { ReduceMotion.isOn ? nil : animation }
}

/// One of a dialog's parts, from the top: they rise into place one after another.
private struct DialogPart: ViewModifier {
    let index: Int
    @Environment(\.dialogArrival) private var arrival

    func body(content: Content) -> some View {
        let done = arrival?.isDone ?? true
        content.opacity(done ? 1 : 0).offset(y: done ? 0 : DialogMotion.partDrop)
            .animation(done ? DialogMotion.part(index).animation : nil, value: done)
    }
}

extension View {
    func dialogPart(_ index: Int) -> some View { modifier(DialogPart(index: index)) }
}

/// Text on lines `line` tall, the room shared above and below each as a design's line height does.
private struct LineHeight: ViewModifier {
    let font: NSFont
    let line: CGFloat
    func body(content: Content) -> some View {
        let extra = max(0, line - ceil(font.ascender - font.descender + font.leading))
        content.font(Font(font)).lineSpacing(extra).padding(.vertical, extra / 2)
    }
}

extension View {
    func textLine(_ size: CGFloat, _ line: CGFloat, weight: NSFont.Weight = .regular) -> some View {
        modifier(LineHeight(font: .systemFont(ofSize: size, weight: weight), line: line))
    }
}

extension NSFont.Weight {
    /// Between semibold and bold: the title of a dialog, a page of Settings and its sections.
    static let title = NSFont.Weight(0.35)
}

/// An SF Symbol, through NSImage: SwiftUI's Image(systemName:) draws nothing in a view cached to a bitmap (the dialog
/// snapshots).
struct PestoSymbol: View {
    let name: String
    let size: CGFloat
    var weight = NSFont.Weight.medium

    var body: some View {
        Image(nsImage: Self.image(name, size, weight)).renderingMode(.template)
    }

    static func image(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight) -> NSImage {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: size, weight: weight)) ?? NSImage()
    }
}

/// The card a dialog draws on.
struct DialogSurface: ViewModifier {
    @Environment(\.dialogPalette) private var palette

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.corner, style: .continuous)
        content
            .background(GlassSurface(corner: DialogMetrics.corner, dark: palette.isDark))
            .overlay(shape.strokeBorder(palette.edge, lineWidth: 1).allowsHitTesting(false))
            .environment(\.colorScheme, palette.isDark ? .dark : .light)
    }
}

/// A line glyph at rest, in the foreground's colour.
struct GlyphView: View {
    let glyph: LineGlyph
    let size: CGFloat
    /// Its line's width on the glyph's own 24 pt.
    let line: CGFloat

    private struct Piece: Shape {
        let path: CGPath
        func path(in rect: CGRect) -> Path {
            Path(path).applying(.init(scaleX: rect.width / LineGlyph.side, y: rect.height / LineGlyph.side))
        }
    }

    var body: some View {
        ZStack {
            ForEach(glyph.pieces.indices, id: \.self) { i in
                let piece = glyph.pieces[i]
                Piece(path: piece.outline).stroke(style: StrokeStyle(lineWidth: (piece.width ?? line) * size / LineGlyph.side, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
    }
}

/// What a dialog is about, at its right.
enum DialogPicture: Equatable {
    case glyph(LineGlyph)
    /// An SF Symbol, for what no glyph is drawn for.
    case symbol(String)
    /// A site's first letter, and what it is asked for on its corner.
    case letter(String, badge: LineGlyph? = nil)
    /// A space's emoji.
    case emoji(String)
    /// Pesto's ravioli, without a tile.
    case pesto
    /// An app's, an extension's or a space's picture.
    case image(NSImage)
    /// The ring of a running download.
    case downloading

    /// Something Pesto says that didn't work.
    static let problem = DialogPicture.glyph(.problem)
    static let delete = DialogPicture.symbol("trash")

    static func space(_ icon: SpaceIcon) -> DialogPicture {
        switch icon {
        case .emoji(let e): return .emoji(e)
        case .symbol(let name): return .symbol(name)
        case .image(let data): return NSImage(data: data).map(DialogPicture.image) ?? .symbol(SpaceDraft.symbols[0])
        case .none: return .symbol(SpaceDraft.symbols[0])
        }
    }
}

struct DialogPictureView: View {
    let picture: DialogPicture
    @Environment(\.dialogPalette) private var palette
    @Environment(\.dialogArrival) private var arrival

    var body: some View {
        let done = arrival?.isDone ?? true
        drawn
            .frame(width: DialogMetrics.tile, height: DialogMetrics.tile)
            .foregroundStyle(Color(palette.tile.glyph))
            .scaleEffect(done ? 1 : DialogMotion.pictureScale)
            .opacity(done ? 1 : 0)
            .animation(done ? DialogMotion.picture.animation : nil, value: done)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var drawn: some View {
        switch picture {
        case .glyph(let glyph): DialogTile { GlyphView(glyph: glyph, size: 27, line: 1.8) }
        case .symbol(let name): DialogTile { PestoSymbol(name: name, size: 20, weight: .regular) }
        case .emoji(let e): DialogTile { Text(e).font(.system(size: 24)) }
        case .letter(let letter, let badge):
            DialogTile { Text(letter).font(.system(size: 22, weight: .bold)).tracking(-0.44) }
                .overlay(alignment: .bottomTrailing) { if let badge { DialogBadge(glyph: badge).offset(x: 7, y: 7) } }
        case .image(let image): Image(nsImage: image).resizable().interpolation(.high).scaledToFit()
        case .pesto:
            if let ravioli = BrandMark.ravioli { Image(nsImage: ravioli).resizable().interpolation(.high).scaledToFit().frame(width: 54, height: 49) }
            else { Image(nsImage: NSApp.applicationIconImage).resizable().interpolation(.high) }
        case .downloading: DialogDownloadRing()
        }
    }
}

/// The square a dialog's glyph or letter stands on.
struct DialogTile<Content: View>: View {
    var fill: Color?
    @ViewBuilder let content: Content
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous).fill(fill ?? Color(palette.tile.fill))
            .frame(width: DialogMetrics.tile, height: DialogMetrics.tile)
            .overlay { content }
    }
}

/// On the corner of a dialog's picture: a key, a camera, a pencil.
struct DialogBadge: View {
    let glyph: LineGlyph
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        // The ring is the card's own colour where the picture meets it.
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        GlyphView(glyph: glyph, size: 14, line: 2.1).foregroundStyle(Color(palette.mainInk))
            .frame(width: 22, height: 22)
            .background(shape.fill(Color(palette.main)))
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(palette.tile.fill.over(palette.card))).padding(-3))
    }
}

private struct DialogDownloadRing: View {
    @Environment(\.dialogPalette) private var palette
    @Environment(\.dialogArrival) private var arrival

    var body: some View {
        let done = arrival?.isDone ?? true
        ZStack {
            Circle().stroke(Color(palette.tile.fill), lineWidth: 5)
            Circle().trim(from: 0, to: done ? 86.0 / 139 : 0).stroke(style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
                .animation(done ? DialogMotion.ring.animation : nil, value: done)
            Path { path in
                path.move(to: CGPoint(x: 22, y: 13))
                path.addLine(to: CGPoint(x: 22, y: 29))
                path.move(to: CGPoint(x: 15.5, y: 23))
                path.addLine(to: CGPoint(x: 22, y: 29.5))
                path.addLine(to: CGPoint(x: 28.5, y: 23))
            }
            .stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 44, height: 44)
    }
}

/// A dialog's title and one line under it, and at the right what it is about.
struct DialogHeading: View {
    let title: String
    let message: String
    var picture: DialogPicture?
    /// Under the title in the message's place.
    var link: AppDialog.Link?
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let alone = picture == nil && message.isEmpty && link == nil
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 3) {
                // A site's own hyphen is no place to break its name.
                Text(title.replacingOccurrences(of: "-", with: "\u{2011}")).textLine(15.5, 20, weight: .title).tracking(-0.217).foregroundStyle(Color(palette.title))
                    .accessibilityLabel(title)
                    .accessibilityAddTraits(.isHeader)
                if !message.isEmpty { Text(message).textLine(13, 18).foregroundStyle(Color(palette.body)) }
                if let link { DialogLinkButton(link: link).padding(.leading, -8) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let picture { DialogPictureView(picture: picture) }
        }
        .padding(alone ? EdgeInsets(top: 10, leading: 14, bottom: 6, trailing: 14) : EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: picture == nil ? 14 : 10))
    }
}

/// "Release notes" under the title of "Pesto … is available".
private struct DialogLinkButton: View {
    let link: AppDialog.Link
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        Button(action: link.open) {
            Text(link.title).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color(palette.body))
        }
        .buttonStyle(PestoButtonStyle(kind: .quiet, size: ButtonSize(height: 24, padding: 8, font: 12.5, icon: 14, gap: 6, corner: 8)))
        .fixedSize()
        .clickTarget(link.title)
    }
}

/// A dialog's card: its parts one under another, in the app's colours.
struct DialogCard<Content: View>: View {
    var width: CGFloat = DialogMetrics.width
    var palette = DialogPalette.app
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DialogMetrics.gap) { content }
            .padding(DialogMetrics.inset)
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(DialogSurface())
            .environment(\.dialogPalette, palette)
    }
}

/// Cancel and the one button that goes ahead, each half as wide as the card.
struct DialogAnswers: View {
    let action: String
    let enabled: Bool
    let onAction: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: DialogMetrics.rowGap) {
            DialogButton(title: "Cancel", key: "esc", size: .dialog, fills: true, action: onCancel).keyboardShortcut(.cancelAction)
            DialogButton(title: action, key: "↩", enabled: enabled, kind: .main, size: .dialog, fills: true, action: onAction).keyboardShortcut(.defaultAction)
        }
        .dialogPart(2)
    }
}

/// A dialog that asks for something: heading, what it asks, and Cancel and one button.
struct DialogForm<Content: View>: View {
    let title: String
    var message = ""
    var picture: DialogPicture?
    let action: String
    let enabled: Bool
    var width: CGFloat = DialogMetrics.width
    let onAction: () -> Void
    let onCancel: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        DialogCard(width: width) {
            DialogHeading(title: title, message: message, picture: picture).dialogPart(0)
            VStack(alignment: .leading, spacing: DialogMetrics.rowGap) { content }.dialogPart(1)
            DialogAnswers(action: action, enabled: enabled, onAction: onAction, onCancel: onCancel)
        }
    }
}

/// A line under a field, or what is wrong with it.
struct DialogNote: View {
    let text: String
    var isError = false
    @Environment(\.dialogPalette) private var palette
    init(_ text: String, isError: Bool = false) {
        self.text = text
        self.isError = isError
    }
    var body: some View {
        Text(text).textLine(12, 16).foregroundStyle(Color(isError ? palette.error : palette.faint)).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DialogMetrics.rowInset).padding(.vertical, 2)
    }
}

/// A dialog's text field, let into the card with its name inside at the left, ringed while it has the keys and in red while its
/// text can't be used. The first takes the keys as the dialog opens.
struct DialogTextField: View {
    @Binding var text: String
    var label = ""
    var placeholder = ""
    /// What the text is of, on a small tile before it: a tab's letter.
    var letter = ""
    var kind = DialogInputKind.text
    /// Off for a form's second field.
    var opensFocused = true
    var isError = false
    var onSubmit: (() -> Void)?
    @Environment(\.dialogPalette) private var palette
    @State private var focused: Bool?

    private static let labelFont = NSFont.systemFont(ofSize: 13)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DialogMetrics.fieldCorner, style: .continuous)
        let ringed = isError || focused ?? opensFocused
        // The names of a form's fields take the same room, so the texts start in line.
        let named = label.isEmpty ? 0 : max(70, ceil((label as NSString).size(withAttributes: [.font: Self.labelFont]).width)) + 10
        let tiled: CGFloat = letter.isEmpty ? 0 : 22 + 12
        DialogInputField(text: $text, placeholder: placeholder, name: label, leading: DialogMetrics.rowInset + named + tiled, ink: NSColor(palette.title),
                         placeholderInk: NSColor(palette.wellPlaceholder), kind: kind, opensFocused: opensFocused, onFocus: { focused = $0 }, onSubmit: onSubmit)
            .frame(maxWidth: .infinity)
            .frame(height: DialogMetrics.fieldHeight)
            .overlay(alignment: .leading) {
                Group {
                    if !label.isEmpty { Text(label).font(Font(Self.labelFont)).foregroundStyle(Color(palette.body)) }
                    if !letter.isEmpty { LetterTile(letter: letter) }
                }
                .padding(.leading, DialogMetrics.rowInset).allowsHitTesting(false).accessibilityHidden(true)
            }
            .background(shape.fill(Color(palette.well)))
            .overlay(shape.strokeBorder(Color(isError ? palette.errorRing : palette.main), lineWidth: 2).opacity(ringed ? 1 : 0).allowsHitTesting(false))
            .animation(.easeOut(duration: 0.15), value: ringed)
    }
}

/// A letter on a small tile, for a tab or a profile without a picture.
struct LetterTile: View {
    let letter: String
    var side: CGFloat = 22
    var size: CGFloat = 12
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        Text(letter).font(.system(size: size, weight: .bold)).foregroundStyle(Color(palette.title))
            .frame(width: side, height: side)
            .background(RoundedRectangle(cornerRadius: side == 22 ? 7 : 8, style: .continuous).fill(Color(palette.button(.grey).hover)))
            .accessibilityHidden(true)
    }
}

/// A code's digits in boxes of their own, over the one field that takes them and that macOS offers to fill.
struct DialogCodeField: View {
    @Binding var text: String
    @Environment(\.dialogPalette) private var palette
    @State private var focused: Bool?

    var body: some View {
        let digits = text.map(String.init), count = max(VerificationCodeText.usual, digits.count)
        ZStack {
            DialogInputField(text: $text, placeholder: "", name: "Verification code", leading: 0, ink: .clear, placeholderInk: .clear, kind: .oneTimeCode,
                             opensFocused: true, onFocus: { focused = $0 })
                .opacity(0.02)
            HStack(spacing: DialogMetrics.rowGap) {
                ForEach(0..<count, id: \.self) { i in
                    let shape = RoundedRectangle(cornerRadius: DialogMetrics.fieldCorner, style: .continuous)
                    let active = (focused ?? true) && i == min(digits.count, count - 1)
                    ZStack {
                        shape.fill(Color(palette.well))
                        shape.strokeBorder(Color(palette.main), lineWidth: 2).opacity(active ? 1 : 0).animation(.easeOut(duration: 0.15), value: active)
                        if i < digits.count {
                            Text(digits[i]).font(.system(size: 24, weight: .semibold).monospacedDigit()).foregroundStyle(Color(palette.title))
                                .transition(ReduceMotion.isOn ? .identity : .scale(scale: DialogMotion.pictureScale).combined(with: .opacity))
                        }
                    }
                    .animation(DialogMotion.pop.moving, value: digits.count)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .frame(height: 56)
    }
}

/// A line a dialog shows and doesn't ask for: whose password it is.
struct DialogDetailRow: View {
    let label: String
    let value: String
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        HStack(spacing: 10) {
            Text(label).font(.system(size: 13)).foregroundStyle(Color(palette.body)).frame(width: 70, alignment: .leading)
            Text(value).font(.system(size: 13.5)).foregroundStyle(Color(palette.title)).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, DialogMetrics.rowInset)
        .frame(height: DialogMetrics.fieldHeight)
        .background(RoundedRectangle(cornerRadius: DialogMetrics.fieldCorner, style: .continuous).fill(Color(palette.well)))
        .accessibilityElement(children: .combine)
    }
}

/// Pesto's switch: ink while it is on, its knob the other way round.
struct PestoSwitchStyle: ToggleStyle {
    var size = CGSize(width: 34, height: 20)
    /// Off where the row says it already: a style draws its label under `labelsHidden()` too.
    var showsLabel = true
    @Environment(\.dialogPalette) private var palette
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            if showsLabel { configuration.label }
            Capsule().fill(configuration.isOn ? Color(palette.main) : Color(palette.switchOff))
                .frame(width: size.width, height: size.height)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                    Circle().fill(configuration.isOn ? Color(palette.mainInk) : .white).padding(2).shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                }
                .opacity(enabled ? 1 : 0.45)
        }
        .animation(still ? nil : .easeOut(duration: 0.14), value: configuration.isOn)
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// A row with a box to tick at its end ("Don’t show this again"); a click anywhere on it ticks it.
struct DialogTickRow: View {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(spacing: 10) {
                Text(title).font(.system(size: 13.5, weight: .medium)).tracking(-0.08).frame(maxWidth: .infinity, alignment: .leading)
                let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                ZStack {
                    shape.fill(Color(palette.main)).opacity(isOn ? 1 : 0)
                    shape.strokeBorder(Color(isOn ? palette.main : palette.faint), lineWidth: 1.5)
                    DrawnTick(line: 3.2, part: isOn ? 1 : 0).frame(width: 15, height: 15).foregroundStyle(Color(palette.mainInk))
                        .animation(ReduceMotion.isOn ? nil : .easeOut(duration: 0.2), value: isOn)
                }
                .frame(width: 18, height: 18)
                .animation(.easeOut(duration: 0.15), value: isOn)
            }
        }
        .buttonStyle(PestoButtonStyle(kind: .quiet, size: ButtonSize(height: 36, padding: 14, font: 13.5, icon: 17, gap: 10, corner: 10), fills: true))
        .accessibilityRepresentation { Toggle(title, isOn: $isOn) }
        .clickTarget(title)
    }
}

/// A tick as far as it is drawn.
struct DrawnTick: View {
    var line: CGFloat
    var part: CGFloat

    private struct Line: Shape {
        var part: CGFloat
        var animatableData: CGFloat {
            get { part }
            set { part = newValue }
        }
        func path(in rect: CGRect) -> Path {
            Path(LineGlyph.tick.pieces[0].outline).trimmedPath(from: 0, to: max(0, min(1, part)))
                .applying(.init(scaleX: rect.width / LineGlyph.side, y: rect.height / LineGlyph.side))
        }
    }

    var body: some View {
        GeometryReader { room in
            Line(part: part).stroke(style: StrokeStyle(lineWidth: line * room.size.width / LineGlyph.side, lineCap: .round, lineJoin: .round))
        }
    }
}

/// How a space's colour shows in a menu.
enum SpaceColorSwatch {
    static func image(_ c: SpaceColor) -> NSImage {
        NSImage(size: NSSize(width: 14, height: 14), flipped: false) { rect in
            NSColor(Color(hex: c.hex)).setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
    }
}

/// Pesto's button for any SwiftUI button: flat, one of the palette's kinds, whose corners spring round under the pointer.
struct PestoButtonStyle: ButtonStyle {
    var kind = ButtonKind.grey
    var size = ButtonSize.large
    /// As wide as the room it gets.
    var fills = false
    /// What it stands on at rest instead of its kind's own: a row let into the card.
    var rest: ButtonColors.Fill?
    /// Under the pointer too: a colour to choose.
    var keepsRest = false
    /// Round without the pointer too: a colour that is chosen.
    var isRound = false
    @Environment(\.dialogPalette) private var palette
    @Environment(\.dialogArrival) private var arrival
    @Environment(\.isEnabled) private var enabled
    @Environment(\.isFocused) private var focused
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let colors = enabled ? palette.button(kind) : palette.offButton(size), lit = hovered && enabled, done = arrival?.isDone ?? true
        let corner = lit || isRound || !done ? size.hoverCorner : size.corner
        let answers = lit || configuration.isPressed || !enabled
        let fill = answers && !keepsRest ? colors.fill(hovered: lit, pressed: configuration.isPressed) : rest ?? colors.rest
        configuration.label
            .font(.system(size: size.font, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(Color(colors.label))
            .padding(.horizontal, size.padding)
            .frame(maxWidth: fills ? .infinity : nil)
            .frame(height: size.height)
            .background {
                Rectangle().fill(Color(fill))
                    .animation(ButtonMotion.fill.animation, value: fill)
                    .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
                    .animation(ButtonMotion.corner.moving, value: lit || isRound)
                    .animation(done ? DialogMotion.settle.moving : nil, value: done)
            }
            .overlay {
                if focused {
                    RoundedRectangle(cornerRadius: corner + 4, style: .continuous).strokeBorder(Color(palette.main), lineWidth: 2).padding(-4)
                        .animation(ButtonMotion.corner.moving, value: lit)
                }
            }
            .scaleEffect(configuration.isPressed ? ButtonMotion.pressedScale : 1)
            .animation(ButtonMotion.fill.animation, value: configuration.isPressed)
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }
}

/// A key at the right of a button: Return as its arrow, any other as its letters.
struct KeyMark: View {
    let key: String
    let ink: Color

    var body: some View {
        Group {
            if key == "↩" { GlyphView(glyph: .returnKey, size: 15, line: 2) }
            // Its letters have no capitals: half a point up, they stand in the middle.
            else { Text(key).font(.system(size: 12, weight: .medium)).offset(y: key == "esc" ? -0.5 : 0) }
        }
        .foregroundStyle(ink)
        .accessibilityHidden(true)
    }
}

struct DialogButton: View {
    let title: String
    var key = ""
    var enabled = true
    var kind = ButtonKind.grey
    var size = ButtonSize.large
    /// An SF Symbol before the title. Never with a key: one thing beside a title is enough.
    var symbol: String?
    var fills = false
    /// Never narrower than its title: a row of buttons that can't hold them all stacks instead.
    var keepsTitle = false
    /// Its title at the left without a key too, as the buttons under it have theirs.
    var leads = false
    let action: () -> Void
    @Environment(\.dialogPalette) private var palette

    var body: some View {
        let colors = enabled ? palette.button(kind) : palette.offButton(size)
        Button(action: action) {
            HStack(spacing: size.gap) {
                if let symbol, key.isEmpty { PestoSymbol(name: symbol, size: size.icon * 0.8, weight: .semibold) }
                Text(title).tracking(-0.08).fixedSize(horizontal: keepsTitle, vertical: false)
                if fills, leads || !key.isEmpty { Spacer(minLength: 0) }
                if !key.isEmpty { KeyMark(key: key, ink: Color(colors.keyLabel)).fixedSize() }
            }
        }
        .buttonStyle(PestoButtonStyle(kind: kind, size: size, fills: fills))
        .disabled(!enabled)
        .accessibilityLabel(title)
        .fixedSize(horizontal: !fills, vertical: true)
        .clickTarget(title)
    }
}

/// What an extension can do, on its install sheet (bug-998): a ticked line for each permission, the lines Chromium puts under
/// one (its sites) under it.
struct DialogPermissionList: View {
    let lines: [ExtensionInstallAsk.Permission]
    @Environment(\.dialogPalette) private var palette
    @Environment(\.dialogArrival) private var arrival

    var body: some View {
        let done = arrival?.isDone ?? true
        VStack(alignment: .leading, spacing: 8) {
            ForEach(lines.indices, id: \.self) { i in
                HStack(alignment: .top, spacing: 10) {
                    DrawnTick(line: 2, part: done ? 1 : 0).frame(width: 15, height: 15).padding(.top, 1.5).foregroundStyle(Color(palette.body))
                        .animation(done ? DialogMotion.tick(i).animation : nil, value: done)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lines[i].line).textLine(13, 18).foregroundStyle(Color(palette.title))
                        ForEach(lines[i].details.indices, id: \.self) { Text(lines[i].details[$0]).textLine(12, 16).foregroundStyle(Color(palette.faint)) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(EdgeInsets(top: 0, leading: 14, bottom: 10, trailing: 14))
    }
}

struct DialogScrollContent<Content: View>: NSViewRepresentable {
    let width: CGFloat
    let maximumHeight: CGFloat
    let content: () -> Content

    init(width: CGFloat, maximumHeight: CGFloat, @ViewBuilder content: @escaping () -> Content) {
        self.width = width
        self.maximumHeight = maximumHeight
        self.content = content
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        scroll.borderType = .noBorder
        scroll.horizontalScrollElasticity = .none
        scroll.documentView = NSHostingView(rootView: rooted(context))
        return scroll
    }

    /// A hosting view of its own starts from SwiftUI's defaults: the light card's words were drawn in the dark one's white.
    private func rooted(_ context: Context) -> AnyView {
        AnyView(content().frame(width: width, alignment: .leading).environment(\.dialogPalette, context.environment.dialogPalette)
            .environment(\.dialogArrival, context.environment.dialogArrival))
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let host = scroll.documentView as? NSHostingView<AnyView> else { return }
        host.rootView = rooted(context)
        resize(scroll)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView scroll: NSScrollView, context: Context) -> CGSize? {
        resize(scroll)
    }

    @discardableResult
    private func resize(_ scroll: NSScrollView) -> CGSize {
        guard let host = scroll.documentView else { return .zero }
        let height = host.fittingSize.height
        // Only a new height goes back to the top: a tick in a long list leaves it where it was read.
        if height != host.frame.height {
            host.setFrameSize(NSSize(width: width, height: height))
            scroll.hasVerticalScroller = height > maximumHeight
            scroll.contentView.scroll(to: NSPoint(x: 0, y: host.isFlipped ? 0 : max(0, height - maximumHeight)))
        }
        return CGSize(width: width, height: min(height, maximumHeight))
    }
}

final class DialogPanel: NSPanel, SidebarAskedSheet {
    var onDismiss: (() -> Void)?
    /// Asked for over the floating sidebar's panel and hung on its browser window instead (bug-1519, bug-1841).
    private(set) var askedFromSidebar = false
    var handleKey: ((NSEvent) -> Bool)?
    private weak var owner: NSWindow?
    /// The browser window macOS dims too while this is up on a page's window over it.
    private weak var dimmed: NSWindow?
    private var isDimOff = false
    private var parentObserver: NSObjectProtocol?
    private(set) var isDismissing = false
    private var isClosed = false
    private let arrival = DialogArrival()

    override var canBecomeKey: Bool { true }

    convenience init<Content: View>(over parent: NSWindow?, content: Content) {
        // Borderless: a titled sheet's own frame is light and rounds at 10 pt on macOS 14 and 15, so it showed white in the
        // card's rounder corners (bug-753). The shadow follows what the card draws.
        self.init(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        let host = NSHostingView(rootView: content.environment(\.dialogArrival, arrival))
        contentView = host
        setContentSize(host.fittingSize)
        // A child panel, the floating sidebar's, hands its sheets to the browser window (`host(for:)`).
        askedFromSidebar = parent.map { Self.host(for: $0) !== $0 } ?? false
        let parent = parent.map(Self.host(for:))
        owner = parent
        if let parent {
            parentObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: parent, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.close() }
            }
        } else {
            center()
        }
    }

    /// The window a sheet asked for over `window` hangs on: a child panel's browser window (the floating sidebar's, bug-1519).
    static func host(for window: NSWindow) -> NSWindow {
        // A panel whose content is drawn in another window (the floating sidebar in the browser window) hangs its sheets there.
        var window = (window as? DialogHostingPanel)?.dialogHost ?? window
        if !((window as? DialogHostingPanel)?.coversParent ?? false),
           DialogHost.hangsOnParent(isPanel: window is NSPanel, hasParent: window.parent != nil), let parent = window.parent { window = parent }
        // Settings over the browser window holds its sheets while it is up.
        return window.childWindows?.first { ($0 as? DialogHostingPanel)?.coversParent == true } ?? window
    }

    func show() {
        let moves = owner?.isVisible ?? true
        if moves { arrival.isDone = ReduceMotion.isOn }
        if let owner {
            // The window the engine hangs a page's dialog on has nobody to say where.
            if owner.delegate == nil { owner.delegate = DialogPlacer.shared }
            dimmed = owner.parent
            let ownMotion = turnOffSheetMotion()
            if moves, ownMotion { alphaValue = 0 }
            // The floating sidebar reads at willBeginSheet which sheet is coming (bug-1841).
            SheetBeginning.hanging(self) { owner.beginSheet(self) { [weak self] _ in self?.finishClose() } }
            // macOS lays a plate of its own under a sheet, square where the card is round and still while it moves.
            for view in contentView?.superview?.subviews ?? [] where view is NSVisualEffectView { view.isHidden = true }
            if moves, ownMotion {
                arrive()
                Self.dims(of: [owner, dimmed]).compactMap(\.layer).forEach { Self.fade($0, from: 0, to: 1, over: DialogMotion.dimIn) }
            }
        } else {
            alphaValue = 0
            makeKeyAndOrderFront(nil)
            arrive()
        }
        guard moves else { return }
        // Once the parts were drawn out of their places.
        DispatchQueue.main.async { [arrival] in arrival.isDone = true }
    }

    // MARK: Coming and going

    /// A sheet drops from its window's top, and AppKit has no public switch for that. Whether it is off now.
    private func turnOffSheetMotion() -> Bool {
        set("_setDisableSheetAnimation:", true)
    }

    /// The engine takes a page's window off the browser window while the page is hidden, and its dialog with it. macOS leaves
    /// its dim there, over the next tab (bug-2304), so it goes and comes back here. It is only ever over the window the dialog
    /// opened in: a page dragged to another window has none.
    func dimFollowsPage() {
        guard let owner else { return }
        let off = dimmed == nil || owner.parent !== dimmed
        guard off != isDimOff, set("_setDisableParentSheetDimming:", off) else { return }
        isDimOff = off
    }

    /// Sets a switch of AppKit's own. False when this macOS doesn't have it.
    private func set(_ setter: String, _ value: Bool) -> Bool {
        let name = NSSelectorFromString(setter)
        guard let method = class_getInstanceMethod(NSWindow.self, name) else { return false }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        unsafeBitCast(method_getImplementation(method), to: Setter.self)(self, name, value)
        return true
    }

    private func arrive() { Self.arrive(self) }

    /// What macOS lays over `windows` while a sheet is up on them.
    private static func dims(of windows: [NSWindow?]) -> [NSView] {
        windows.compactMap { $0?.contentView?.superview }.flatMap(\.subviews).filter { $0.className.contains("Dimming") && !$0.isHidden }
    }

    /// The colours of `dim`, which loses them when macOS takes it away, as strong as they show now.
    private static func standIn(for dim: NSView) -> CALayer? {
        guard let from = dim.layer else { return nil }
        let copy = CALayer()
        copy.frame = from.frame
        copy.opacity = from.presentation()?.opacity ?? from.opacity
        func take(_ layer: CALayer) {
            if layer.backgroundColor != nil, !layer.isHidden, !layer.bounds.isEmpty {
                let color = CALayer()
                color.frame = from.convert(layer.bounds, from: layer)
                color.backgroundColor = layer.backgroundColor
                color.opacity = layer === from ? 1 : layer.opacity
                copy.addSublayer(color)
            }
            layer.sublayers?.forEach(take)
        }
        take(from)
        return copy
    }

    private static func fade(_ layer: CALayer, from: Float, to: Float, over time: Double, done: @escaping () -> Void = {}) {
        CATransaction.begin()
        CATransaction.setCompletionBlock { MainActor.assumeIsolated(done) }
        let fade = CABasicAnimation(keyPath: "opacity")
        (fade.fromValue, fade.toValue, fade.duration) = (from, to, time)
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        fade.fillMode = .forwards
        fade.isRemovedOnCompletion = to == 1
        layer.add(fade, forKey: "dim")
        CATransaction.commit()
    }

    /// `window`, which is on screen at no alpha, comes in as a dialog does.
    static func arrive(_ window: NSWindow) {
        fade(window, to: 1, over: ReduceMotion.isOn ? ToastPose.fades : DialogMotion.arrive.duration, DialogMotion.arrive.curve)
        if !ReduceMotion.isOn, let card = window.contentView {
            move(card, away: DialogMotion.arriveDrop, scale: DialogMotion.arriveScale, DialogMotion.arrive)
        }
    }

    /// The card of `window` goes on its own once `window` is over: the one it was up over has its keys and its clicks back at once.
    static func leave(_ window: NSWindow, over owner: NSWindow?) {
        guard window.isVisible, window.alphaValue > 0, owner?.isVisible ?? true, let card = window.contentView else { return }
        // Closed while it still comes in, it goes from where it is.
        let shown = card.layer?.presentation()?.transform ?? CATransform3DIdentity
        let ghost = NSPanel(contentRect: window.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        ghost.isOpaque = false
        ghost.backgroundColor = .clear
        ghost.hasShadow = true
        ghost.ignoresMouseEvents = true
        ghost.isReleasedWhenClosed = false
        ghost.animationBehavior = .none
        ghost.level = window.level
        window.contentView = nil
        ghost.contentView = card
        ghost.alphaValue = window.alphaValue
        if let owner { owner.addChildWindow(ghost, ordered: .above) } else { ghost.orderFront(nil) }
        let time = DialogMotion.leave.duration
        fade(ghost, to: 0, over: time, DialogMotion.leave.curve)
        if !ReduceMotion.isOn { move(card, away: DialogMotion.leaveDrop, scale: DialogMotion.leaveScale, DialogMotion.leave, leaving: shown) }
        DispatchQueue.main.asyncAfter(deadline: .now() + time) {
            ghost.parent?.removeChildWindow(ghost)
            ghost.orderOut(nil)
            ghost.contentView = nil
        }
    }

    private static func fade(_ window: NSWindow, to alpha: CGFloat, over time: Double, _ curve: MotionCurve) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = time
            context.timingFunction = CAMediaTimingFunction(controlPoints: Float(curve.x1), Float(curve.y1), Float(curve.x2), Float(curve.y2))
            window.animator().alphaValue = alpha
        }
    }

    /// `leaving`: from there. About the card's middle: a view's layer turns about its corner. It never goes past its own window, which would cut it.
    private static func move(_ card: NSView, away drop: Double, scale: Double, _ step: MotionStep, leaving: CATransform3D? = nil) {
        card.wantsLayer = true
        guard let layer = card.layer else { return }
        let size = card.bounds.size, side = size.width * CGFloat(1 - scale) / 2, end = size.height * CGFloat(1 - scale) / 2
        let off = CATransform3DScale(CATransform3DMakeTranslation(side, end - min(CGFloat(drop), end), 0), scale, scale, 1)
        let move = CABasicAnimation(keyPath: "transform")
        move.fromValue = leaving ?? off
        move.toValue = leaving == nil ? CATransform3DIdentity : off
        move.duration = step.duration
        move.timingFunction = CAMediaTimingFunction(controlPoints: Float(step.curve.x1), Float(step.curve.y1), Float(step.curve.x2), Float(step.curve.y2))
        move.isRemovedOnCompletion = leaving == nil
        move.fillMode = .forwards
        layer.add(move, forKey: "dialog")
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, handleKey?(event) == true { return }
        super.sendEvent(event)
    }

    override func close() {
        guard !isClosed, !isDismissing else { return }
        isDismissing = true
        if let parent = sheetParent {
            parent.endSheet(self)
        } else {
            finishClose()
        }
    }

    private func finishClose() {
        guard !isClosed else { return }
        isClosed = true
        let dismissed = onDismiss
        onDismiss = nil
        handleKey = nil
        if let parentObserver { NotificationCenter.default.removeObserver(parentObserver) }
        parentObserver = nil
        Self.leave(self, over: owner)
        // macOS takes its dim away with the sheet, from one frame to the next: its colours stay to fade (bug-2318).
        let stay = Self.dims(of: [owner, dimmed]).compactMap { dim in dim.superview.flatMap { frame in Self.standIn(for: dim).map { (dim, frame, $0) } } }
        orderOut(nil)
        super.close()
        for (dim, frame, colors) in stay where dim.superview == nil && frame.window?.isVisible == true {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            // AppKit puts its views' layers over one that is not a view's.
            colors.zPosition = 1000
            frame.layer?.addSublayer(colors)
            CATransaction.commit()
            Self.fade(colors, from: colors.opacity, to: 0, over: DialogMotion.leave.duration) { colors.removeFromSuperlayer() }
        }
        dismissed?()
    }

    @discardableResult
    static func present<Content: View>(over parent: NSWindow, _ content: (@escaping () -> Void) -> Content) -> Bool {
        guard host(for: parent).attachedSheet == nil else { return false }
        var panel: DialogPanel?
        let window = DialogPanel(over: parent, content: content { panel?.close() })
        panel = window
        window.onDismiss = { panel = nil }
        window.show()
        return true
    }
}

private final class DialogPlacer: NSObject, NSWindowDelegate {
    static let shared = DialogPlacer()
    func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
        guard sheet is DialogPanel else { return rect }
        return DialogPlacement.line(for: sheet.frame.size, page: NSRect(origin: .zero, size: window.frame.size), window: window.frame.size)
    }
}

/// A panel whose content may be drawn in another window, which then holds its sheets (DialogPanel.host(for:)).
protocol DialogHostingPanel: NSWindow {
    var dialogHost: NSWindow? { get }
    /// It lies over all of its browser window (Settings), so what is asked there is asked on it.
    var coversParent: Bool { get }
}

extension DialogHostingPanel {
    var coversParent: Bool { false }
}
