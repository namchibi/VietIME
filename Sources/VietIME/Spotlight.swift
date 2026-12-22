import AppKit
import ApplicationServices

/// Spotlight's search field, asked through Accessibility.
///
/// Spotlight is a floating panel: opening it never makes it the frontmost app,
/// so `AppTracker` still reports the app underneath.
///
/// Main thread only, and called from inside the event tap, but only when a word
/// is rewritten or deleted from (~0.1 ms per question).
enum Spotlight {
    private static var app: NSRunningApplication?
    private static var element: AXUIElement?

    /// Whether the keys go to Spotlight with the caret at the end of its text,
    /// the only place it shows an inline completion. In the middle of the text, or
    /// with text selected, a forward delete would remove real characters. (The
    /// completion itself is not reported as a selection.)
    static var mayShowCompletion: Bool {
        guard let element = appElement(), let focused = value(of: element, kAXFocusedUIElementAttribute),
              CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let field = focused as! AXUIElement
        // Without an answer assume the end: that is where nearly all typing happens.
        guard let text = value(of: field, kAXValueAttribute) as? String,
              let rangeValue = value(of: field, kAXSelectedTextRangeAttribute),
              CFGetTypeID(rangeValue) == AXValueGetTypeID() else { return true }
        var range = CFRange()
        guard AXValueGetValue(rangeValue as! AXValue, .cfRange, &range) else { return true }
        return range.length == 0 && range.location >= text.utf16.count
    }

    private static func appElement() -> AXUIElement? {
        if let app, !app.isTerminated { return element }
        app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Spotlight").first
        element = app.map { AXUIElementCreateApplication($0.processIdentifier) }
        // A hung Spotlight must not stall the event tap (the default is seconds).
        if let element { AXUIElementSetMessagingTimeout(element, 0.1) }
        return element
    }

    private static func value(of element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}
