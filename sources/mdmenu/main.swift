import AppKit

var caseInsensitive = false
var monitorIndex: Int? = nil

extension NSColor {
    convenience init?(hex: String?) {
        guard let hex = hex, !hex.isEmpty else { return nil }
        let hexSanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(
            of: "#", with: "")
        var rgb: UInt64 = 0
        guard Scanner(string: hexSanitized).scanHexInt64(&rgb) else { return nil }
        self.init(
            red: CGFloat((rgb & 0xFF0000) >> 16) / 255.0,
            green: CGFloat((rgb & 0x00FF00) >> 8) / 255.0,
            blue: CGFloat(rgb & 0x0000FF) / 255.0,
            alpha: 1.0
        )
    }
}

let args = CommandLine.arguments

if args.contains("-v") {
    print("mdmenu 1.0.0")
    exit(0)
}

if let pIndex = args.firstIndex(of: "-p"), pIndex + 1 < args.count {
    promptText = args[pIndex + 1]
}
if let lIndex = args.firstIndex(of: "-l"), lIndex + 1 < args.count,
    let lines = Int(args[lIndex + 1])
{
    listLines = lines
}

if let nbIndex = args.firstIndex(of: "-nb"), nbIndex + 1 < args.count {
    colors[.norm] = (fg: colors[.norm]?.fg ?? "", bg: args[nbIndex + 1])
}
if let sbIndex = args.firstIndex(of: "-sb"), sbIndex + 1 < args.count {
    colors[.sel] = (fg: colors[.sel]?.fg ?? "", bg: args[sbIndex + 1])
}
if let nfIndex = args.firstIndex(of: "-nf"), nfIndex + 1 < args.count {
    colors[.norm] = (fg: args[nfIndex + 1], bg: colors[.norm]?.bg ?? "")
}
if let sfIndex = args.firstIndex(of: "-sf"), sfIndex + 1 < args.count {
    colors[.sel] = (fg: args[sfIndex + 1], bg: colors[.sel]?.bg ?? "")
}

if args.contains("-b") {
    topbar = false
}
if args.contains("-i") {
    caseInsensitive = true
}
if let mIndex = args.firstIndex(of: "-m"), mIndex + 1 < args.count, let m = Int(args[mIndex + 1]) {
    monitorIndex = m
}
if let fnIndex = args.firstIndex(of: "-fn"), fnIndex + 1 < args.count {
    fonts = [args[fnIndex + 1]]
}

func parseFont(from string: String) -> NSFont? {
    var fontName = ""
    var fontSize: CGFloat = 14.0

    if let size = Double(string) {
        return NSFont.systemFont(ofSize: CGFloat(size))
    }

    let parts = string.components(separatedBy: ":")
    if let first = parts.first, !first.isEmpty {
        fontName = first
    }

    for part in parts.dropFirst() {
        if part.hasPrefix("size=") {
            let sizeStr = part.dropFirst(5)
            if let size = Double(sizeStr) {
                fontSize = CGFloat(size)
            }
        }
    }

    if fontName.lowercased() == "monospace" {
        return NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
    }

    if !fontName.isEmpty, let font = NSFont(name: fontName, size: fontSize) {
        return font
    }

    return nil
}

var menuFont: NSFont = NSFont.systemFont(ofSize: 14)
for fontStr in fonts {
    if let font = parseFont(from: fontStr) {
        menuFont = font
        break
    }
}

func optionWidth(_ text: String) -> CGFloat {
    ceil((text as NSString).size(withAttributes: [.font: menuFont]).width) + 20
}

class BorderlessWindow: NSWindow {
    override var canBecomeKey: Bool { return true }
    override var canBecomeMain: Bool { return true }
}

class WindowDelegate: NSObject, NSWindowDelegate {
    func windowDidResignKey(_ notification: Notification) {
        exit(1)
    }
}
let windowDelegate = WindowDelegate()

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let screens = NSScreen.screens
var activeScreen = NSScreen.main ?? screens.first!

if let mIndex = monitorIndex, mIndex >= 0, mIndex < screens.count {
    activeScreen = screens[mIndex]
}

let screenFrame = activeScreen.frame
let fontHeight = ceil(menuFont.ascender - menuFont.descender + menuFont.leading)
let listItemHeight = max(24, fontHeight + 6)
let menuBarHeight = screenFrame.maxY - activeScreen.visibleFrame.maxY
let windowHeight = max(menuBarHeight, listItemHeight)

let initialY = topbar ? (screenFrame.maxY - windowHeight) : screenFrame.minY

let window = BorderlessWindow(
    contentRect: NSRect(
        x: screenFrame.minX, y: initialY, width: screenFrame.width, height: windowHeight),
    styleMask: [.borderless],
    backing: .buffered,
    defer: false
)

window.level = .statusBar
window.isOpaque = false
window.delegate = windowDelegate

let normBgColor = NSColor(hex: colors[.norm]?.bg)
let normFgColor = NSColor(hex: colors[.norm]?.fg) ?? .labelColor

window.backgroundColor = normBgColor ?? .clear

let containerView = NSView()

if normBgColor == nil {
    let visualEffectView = NSVisualEffectView()
    visualEffectView.material = .popover
    visualEffectView.blendingMode = .behindWindow
    visualEffectView.state = .active
    window.contentView = visualEffectView

    containerView.translatesAutoresizingMaskIntoConstraints = false
    visualEffectView.addSubview(containerView)

    NSLayoutConstraint.activate([
        containerView.leadingAnchor.constraint(equalTo: visualEffectView.leadingAnchor),
        containerView.trailingAnchor.constraint(equalTo: visualEffectView.trailingAnchor),
        containerView.topAnchor.constraint(equalTo: visualEffectView.topAnchor),
        containerView.bottomAnchor.constraint(equalTo: visualEffectView.bottomAnchor),
    ])
} else {
    window.contentView = containerView
}

var notchRect: NSRect? = nil
if #available(macOS 12.0, *) {
    if let leftArea = activeScreen.auxiliaryTopLeftArea,
        let rightArea = activeScreen.auxiliaryTopRightArea
    {
        let notchX = leftArea.width - 12
        let notchWidth = screenFrame.width - leftArea.width - rightArea.width + 24
        notchRect = NSRect(x: notchX, y: 0, width: notchWidth, height: windowHeight)
    }
}

class MenuLayoutView: NSView {
    var spacing: CGFloat = 8
    var notch: NSRect?
    var listLines: Int = 0

    var topRowHeight: CGFloat = 0
    var listItemHeight: CGFloat = 0

    let inputWidth: CGFloat = 250
    let arrowWidth = optionWidth("<")

    private func originX(for width: CGFloat, at x: CGFloat) -> CGFloat {
        if let notch = notch, x + width > notch.minX, x < notch.maxX {
            return notch.maxX + spacing
        }
        return x
    }

    func fitCount(_ texts: ArraySlice<String>) -> Int {
        let width = window?.frame.width ?? bounds.width
        let limit = width - 16 - arrowWidth - spacing
        var x = originX(for: inputWidth, at: 16) + inputWidth + spacing
        x = originX(for: arrowWidth, at: x) + arrowWidth + spacing
        var count = 0
        for text in texts {
            let w = optionWidth(text)
            x = originX(for: w, at: x) + w
            if x > limit { break }
            x += spacing
            count += 1
        }
        return max(count, 1)
    }

    override func layout() {
        super.layout()
        var currentX: CGFloat = 16
        var listY: CGFloat = bounds.height - topRowHeight - listItemHeight

        for view in subviews {
            let isInput = view is NSTextField && !(view.className.contains("NSBox"))

            if listLines > 0, !isInput {
                view.frame = NSRect(
                    x: 16, y: listY, width: bounds.width - 32, height: listItemHeight)
                listY -= listItemHeight
            } else {
                let width = isInput ? inputWidth : view.frame.width
                let height = view.fittingSize.height
                currentX = originX(for: width, at: currentX)

                let viewY = bounds.height - topRowHeight + (topRowHeight - height) / 2
                view.frame = NSRect(x: currentX, y: viewY, width: width, height: height)
                currentX += width + spacing
            }
        }
    }
}

let menuLayoutView = MenuLayoutView()
menuLayoutView.notch = notchRect
menuLayoutView.listLines = listLines
menuLayoutView.topRowHeight = windowHeight
menuLayoutView.listItemHeight = listItemHeight
menuLayoutView.translatesAutoresizingMaskIntoConstraints = false
containerView.addSubview(menuLayoutView)

NSLayoutConstraint.activate([
    menuLayoutView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
    menuLayoutView.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
    menuLayoutView.topAnchor.constraint(equalTo: containerView.topAnchor),
    menuLayoutView.bottomAnchor.constraint(equalTo: containerView.bottomAnchor),
])

let textField = NSTextField()
textField.isBordered = false
textField.backgroundColor = .clear
textField.focusRingType = .none

if let text = promptText {
    let placeholderAttributes: [NSAttributedString.Key: Any] = [
        .foregroundColor: normFgColor.withAlphaComponent(0.5),
        .font: menuFont,
    ]
    textField.placeholderAttributedString = NSAttributedString(
        string: text, attributes: placeholderAttributes)
}

textField.font = menuFont
textField.textColor = normFgColor
menuLayoutView.addSubview(textField)

var optionsArray: [String] = []

class MenuState: NSObject, NSTextFieldDelegate {
    var allOptions: [String] = []
    var filteredOptions: [String] = []

    var selectedIndex = 0
    var visibleStartIndex = 0
    var listLines: Int = 0

    weak var container: MenuLayoutView?
    weak var textField: NSTextField?

    func setup(
        with options: [String], listLines: Int, container: MenuLayoutView, textField: NSTextField
    ) {
        self.allOptions = options
        self.filteredOptions = options
        self.listLines = listLines
        self.container = container
        self.textField = textField
        renderOptions()
    }

    func filterOptions(resetSelection: Bool = true) {
        guard let textField = textField else { return }
        let rawQuery = textField.stringValue

        if rawQuery.isEmpty {
            filteredOptions = allOptions
        } else {
            let tokens = rawQuery.split(separator: " ").map { String($0) }

            var exactAndFullPrefixMatches: [String] = []
            var tokenPrefixMatches: [String] = []
            var substringMatches: [String] = []

            let checkQuery = caseInsensitive ? rawQuery.lowercased() : rawQuery
            let firstToken = tokens.first.map { caseInsensitive ? $0.lowercased() : $0 }

            for option in allOptions {
                var matchesAll = true
                let checkOption = caseInsensitive ? option.lowercased() : option

                for token in tokens {
                    let checkToken = caseInsensitive ? token.lowercased() : token
                    if !checkOption.contains(checkToken) {
                        matchesAll = false
                        break
                    }
                }

                if matchesAll {
                    if checkOption.hasPrefix(checkQuery) {
                        exactAndFullPrefixMatches.append(option)
                    } else if let ft = firstToken, checkOption.hasPrefix(ft) {
                        tokenPrefixMatches.append(option)
                    } else {
                        substringMatches.append(option)
                    }
                }
            }
            filteredOptions = exactAndFullPrefixMatches + tokenPrefixMatches + substringMatches
        }

        if resetSelection {
            selectedIndex = 0
            visibleStartIndex = 0
        }
        renderOptions()
    }

    func controlTextDidChange(_ obj: Notification) {
        filterOptions(resetSelection: true)
    }

    func addOptions(_ newOptions: [String]) {
        allOptions.append(contentsOf: newOptions)
        filterOptions(resetSelection: false)
    }

    func moveSelection(by offset: Int) {
        guard !filteredOptions.isEmpty else { return }
        selectedIndex += offset

        if selectedIndex < 0 {
            selectedIndex = 0
        } else if selectedIndex >= filteredOptions.count {
            selectedIndex = filteredOptions.count - 1
        }

        if listLines > 0 {
            if selectedIndex < visibleStartIndex {
                visibleStartIndex = selectedIndex
            } else if selectedIndex >= visibleStartIndex + listLines {
                visibleStartIndex = selectedIndex - listLines + 1
            }
        } else {
            while selectedIndex < visibleStartIndex {
                visibleStartIndex = previousPageStart(visibleStartIndex)
            }
            while selectedIndex >= pageEnd(visibleStartIndex) {
                visibleStartIndex = pageEnd(visibleStartIndex)
            }
        }
        renderOptions()
    }

    func movePage(_ direction: Int) {
        if listLines > 0 {
            moveSelection(by: direction * listLines)
            return
        }
        if direction > 0 {
            let end = pageEnd(visibleStartIndex)
            guard end < filteredOptions.count else { return }
            visibleStartIndex = end
        } else {
            guard visibleStartIndex > 0 else { return }
            visibleStartIndex = previousPageStart(visibleStartIndex)
        }
        selectedIndex = visibleStartIndex
        renderOptions()
    }

    private func pageEnd(_ start: Int) -> Int {
        guard let container = container, start < filteredOptions.count else { return start }
        return start + container.fitCount(filteredOptions[start...])
    }

    private func previousPageStart(_ start: Int) -> Int {
        var s = start - 1
        while s > 0, pageEnd(s - 1) >= start {
            s -= 1
        }
        return s
    }

    private func renderOptions() {
        guard let container = container else { return }

        for view in container.subviews {
            if view is NSBox {
                view.removeFromSuperview()
            }
        }

        let end =
            listLines > 0
            ? min(visibleStartIndex + listLines, filteredOptions.count)
            : pageEnd(visibleStartIndex)

        if listLines == 0, visibleStartIndex > 0 {
            container.addSubview(createOptionView(text: "<", isSelected: false))
        }
        for i in visibleStartIndex..<max(end, visibleStartIndex) {
            container.addSubview(
                createOptionView(text: filteredOptions[i], isSelected: i == selectedIndex))
        }
        if listLines == 0, end < filteredOptions.count {
            container.addSubview(createOptionView(text: ">", isSelected: false))
        }

        if listLines > 0, let window = container.window {
            let itemsToShow = min(listLines, filteredOptions.count)
            let bottomPadding: CGFloat = itemsToShow > 0 ? 8 : 0
            let newHeight =
                container.topRowHeight + (CGFloat(itemsToShow) * container.listItemHeight)
                + bottomPadding

            if window.frame.height != newHeight {
                let screenRect = window.screen?.frame ?? NSScreen.main!.frame
                let newY = topbar ? (screenRect.maxY - newHeight) : screenRect.minY

                let newRect = NSRect(
                    x: window.frame.minX, y: newY, width: window.frame.width, height: newHeight)
                window.setFrame(newRect, display: true)
            }
        }
        container.needsLayout = true
    }

    private func createOptionView(text: String, isSelected: Bool) -> NSView {
        let box = NSBox()
        box.boxType = .custom
        box.borderWidth = 0
        box.cornerRadius = 4
        box.frame.size.width = optionWidth(text)

        let bgColor: NSColor
        if isSelected {
            bgColor = NSColor(hex: colors[.sel]?.bg) ?? .controlAccentColor
        } else {
            bgColor = NSColor(hex: colors[.norm]?.bg) ?? .clear
        }
        box.fillColor = bgColor

        let label = NSTextField(labelWithString: text)
        label.isBordered = false
        label.isEditable = false
        label.isSelectable = false
        label.backgroundColor = .clear
        label.font = menuFont

        let fgColor: NSColor
        if isSelected {
            fgColor = NSColor(hex: colors[.sel]?.fg) ?? .white
        } else {
            fgColor = NSColor(hex: colors[.norm]?.fg) ?? .labelColor
        }
        label.textColor = fgColor
        label.translatesAutoresizingMaskIntoConstraints = false

        box.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            box.heightAnchor.constraint(greaterThanOrEqualTo: label.heightAnchor, constant: 6),
        ])

        return box
    }
}

let menuState = MenuState()
textField.delegate = menuState
menuState.setup(
    with: optionsArray, listLines: listLines, container: menuLayoutView, textField: textField)

if isatty(STDIN_FILENO) == 0 {
    if #available(macOS 12.0, *) {
        Task {
            var newOptions: [String] = []
            var lastUpdate = Date()

            for try await line in FileHandle.standardInput.bytes.lines {
                newOptions.append(line)

                let now = Date()
                if now.timeIntervalSince(lastUpdate) > 0.05 {
                    let chunk = newOptions
                    newOptions = []
                    await MainActor.run {
                        menuState.addOptions(chunk)
                    }
                    lastUpdate = now
                }
            }

            if !newOptions.isEmpty {
                let chunk = newOptions
                await MainActor.run {
                    menuState.addOptions(chunk)
                }
            }
        }
    } else {
        DispatchQueue.global(qos: .userInitiated).async {
            var newOptions: [String] = []
            var lastUpdate = Date()

            while let line = readLine(strippingNewline: true) {
                newOptions.append(line)

                let now = Date()
                if now.timeIntervalSince(lastUpdate) > 0.05 {
                    let chunk = newOptions
                    newOptions = []
                    DispatchQueue.main.async {
                        menuState.addOptions(chunk)
                    }
                    lastUpdate = now
                }
            }

            if !newOptions.isEmpty {
                let chunk = newOptions
                DispatchQueue.main.async {
                    menuState.addOptions(chunk)
                }
            }
        }
    }
}

NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
    let isControl = event.modifierFlags.contains(.control)
    let isShift = event.modifierFlags.contains(.shift)
    let isOption = event.modifierFlags.contains(.option)
    let isCommand = event.modifierFlags.contains(.command)
    let keyCode = event.keyCode
    let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
    let char = chars.isEmpty ? nil : chars.first

    // Command combinations (Cmd-A, Cmd-C, Cmd-V, Cmd-X, Cmd-Z)
    if isCommand {
        if char == "a" {
            if let editor = window.firstResponder as? NSTextView {
                editor.selectAll(nil)
            }
            return nil
        } else if char == "c" {
            if let editor = window.firstResponder as? NSTextView {
                editor.copy(nil)
            }
            return nil
        } else if char == "x" {
            if let editor = window.firstResponder as? NSTextView {
                editor.cut(nil)
                NotificationCenter.default.post(
                    name: NSControl.textDidChangeNotification, object: textField)
            }
            return nil
        } else if char == "v" {
            if let editor = window.firstResponder as? NSTextView {
                editor.paste(nil)
                NotificationCenter.default.post(
                    name: NSControl.textDidChangeNotification, object: textField)
            }
            return nil
        } else if char == "z" {
            if let editor = window.firstResponder as? NSTextView {
                editor.undoManager?.undo()
                NotificationCenter.default.post(
                    name: NSControl.textDidChangeNotification, object: textField)
            }
            return nil
        }
    }

    // C-c, C-g, Escape (53)
    if keyCode == 53 || (isControl && (char == "c" || char == "g")) {
        exit(1)
    }

    // Return (36), C-j, C-m
    if keyCode == 36 || (isControl && (char == "j" || char == "m")) {
        if isControl && keyCode == 36 {  // Ctrl-Return
            if !menuState.filteredOptions.isEmpty {
                print(menuState.filteredOptions[menuState.selectedIndex])
                fflush(stdout)
            } else {
                print(textField.stringValue)
                fflush(stdout)
            }
            return nil
        } else if isShift || (isControl && isShift && (char == "j" || char == "m")) {  // Shift-Return, C-J, C-M
            print(textField.stringValue)
            exit(0)
        } else {
            if !menuState.filteredOptions.isEmpty {
                print(menuState.filteredOptions[menuState.selectedIndex])
            } else {
                print(textField.stringValue)
            }
            exit(0)
        }
    }

    // Tab (48), C-i
    if keyCode == 48 || (isControl && char == "i") {
        if !menuState.filteredOptions.isEmpty {
            textField.stringValue = menuState.filteredOptions[menuState.selectedIndex]
            if let editor = window.firstResponder as? NSTextView {
                editor.selectedRange = NSRange(location: editor.string.count, length: 0)
            }
            NotificationCenter.default.post(
                name: NSControl.textDidChangeNotification, object: textField)
        }
        return nil
    }

    // C-u Delete line left
    if isControl && char == "u" {
        if let editor = window.firstResponder as? NSTextView {
            let range = editor.selectedRange()
            if range.location > 0 {
                editor.replaceCharacters(in: NSRange(location: 0, length: range.location), with: "")
                NotificationCenter.default.post(
                    name: NSControl.textDidChangeNotification, object: textField)
            }
        }
        return nil
    }

    // C-w Delete word left
    if isControl && char == "w" {
        if let editor = window.firstResponder as? NSTextView {
            let string = editor.string as NSString
            let range = editor.selectedRange()
            if range.location > 0 {
                var searchRange = range.location - 1
                while searchRange >= 0,
                    wordDelimiters.contains(
                        Character(UnicodeScalar(string.character(at: searchRange))!))
                {
                    searchRange -= 1
                }
                while searchRange >= 0,
                    !wordDelimiters.contains(
                        Character(UnicodeScalar(string.character(at: searchRange))!))
                {
                    searchRange -= 1
                }
                let delLength = range.location - (searchRange + 1)
                editor.replaceCharacters(
                    in: NSRange(location: searchRange + 1, length: delLength), with: "")
                NotificationCenter.default.post(
                    name: NSControl.textDidChangeNotification, object: textField)
            }
        }
        return nil
    }

    // C-y Paste from macOS clipboard
    if isControl && char == "y" {
        if let editor = window.firstResponder as? NSTextView {
            editor.paste(nil)
            NotificationCenter.default.post(
                name: NSControl.textDidChangeNotification, object: textField)
        }
        return nil
    }

    // Left/Right Word movement: M-b, M-f, Ctrl-Left, Ctrl-Right
    if (isOption && char == "b") || (isControl && keyCode == 123) {
        if let editor = window.firstResponder as? NSTextView {
            editor.moveWordLeft(nil)
        }
        return nil
    }
    if (isOption && char == "f") || (isControl && keyCode == 124) {
        if let editor = window.firstResponder as? NSTextView {
            editor.moveWordRight(nil)
        }
        return nil
    }

    // Up: C-p, M-h, UpArrow
    if (isControl && char == "p") || (isOption && char == "h") || keyCode == 126 {
        menuState.moveSelection(by: -1)
        return nil
    }
    // Down: C-n, M-l, DownArrow
    if (isControl && char == "n") || (isOption && char == "l") || keyCode == 125 {
        menuState.moveSelection(by: 1)
        return nil
    }
    // PageUp: M-k, PageUp
    if (isOption && char == "k") || keyCode == 116 {
        menuState.movePage(-1)
        return nil
    }
    // PageDown: M-j, PageDown
    if (isOption && char == "j" && !isControl) || keyCode == 121 {
        menuState.movePage(1)
        return nil
    }
    // Home List: M-g, Home
    if (!isShift && isOption && char == "g") || keyCode == 115 {
        menuState.moveSelection(by: -menuState.filteredOptions.count)
        return nil
    }
    // End List: M-G, End
    if (isShift && isOption && char == "g") || keyCode == 119 {
        menuState.moveSelection(by: menuState.filteredOptions.count)
        return nil
    }

    // Left/Right Arrow fallbacks for items if cursor is at bounds
    if keyCode == 123 && !isControl {  // Left Arrow
        if let editor = window.firstResponder as? NSTextView, editor.selectedRange().location == 0 {
            menuState.moveSelection(by: -1)
            return nil
        }
    }
    if keyCode == 124 && !isControl {  // Right Arrow
        if let editor = window.firstResponder as? NSTextView,
            editor.selectedRange().location == editor.string.count
        {
            menuState.moveSelection(by: 1)
            return nil
        }
    }

    return event
}

window.makeKeyAndOrderFront(nil)
window.makeFirstResponder(textField)

app.activate(ignoringOtherApps: true)
app.run()
