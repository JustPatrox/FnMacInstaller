import AppKit

// Draw the exact received/total fraction. A known-length transfer never uses
// NSProgressIndicator's animated bar cell or any position/width animation.
final class InstallerProgressBar: NSView {
    private let activity = NSProgressIndicator()
    private var animating = false
    private var paused = false
    var minValue: Double = 0 { didSet { refresh() } }
    var maxValue: Double = 100 { didSet { refresh() } }
    var doubleValue: Double = 0 { didSet { refresh() } }
    var isIndeterminate = false { didSet { refresh() } }
    var boundedValue: Double {
        guard doubleValue.isFinite, minValue.isFinite, maxValue.isFinite, maxValue > minValue else { return 0 }
        return min(maxValue, max(minValue, doubleValue))
    }
    var fraction: Double {
        guard !isIndeterminate, maxValue > minValue else { return 0 }
        return min(1, max(0, (boundedValue-minValue)/(maxValue-minValue)))
    }
    var trackRect: NSRect {
        NSRect(x: bounds.minX, y: bounds.midY-4, width: max(0, bounds.width-(isIndeterminate ? 20 : 0)), height: 8)
    }
    var filledRect: NSRect {
        var rect = trackRect; rect.size.width *= fraction; return rect
    }
    var activityVisible: Bool { !activity.isHidden }
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 14) }
    override init(frame: NSRect) {
        super.init(frame: frame)
        activity.style = .spinning; activity.controlSize = .small; activity.isIndeterminate = true
        activity.isDisplayedWhenStopped = false; activity.isHidden = true
        activity.setAccessibilityElement(false)
        addSubview(activity)
        setAccessibilityElement(true); setAccessibilityRole(.progressIndicator)
        setAccessibilityLabel("Transfer progress")
        setContentCompressionResistancePriority(.required, for: .vertical)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }
    override func layout() {
        super.layout()
        activity.frame = NSRect(x: max(0, bounds.maxX-14), y: bounds.midY-7, width: 14, height: 14)
    }
    func reset() {
        paused = false; doubleValue = 0; isIndeterminate = true; startAnimation(nil)
    }
    func setDownloadProgress(received: Int64, total: Int64) {
        if total > 0 {
            animating = false; isIndeterminate = false
            doubleValue = min(100, max(0, 100*Double(received)/Double(total)))
        } else {
            doubleValue = 0; isIndeterminate = true; startAnimation(nil)
        }
    }
    func setPaused(_ value: Bool) { paused = value; refresh() }
    func startAnimation(_ sender: Any?) { animating = true; refresh() }
    func stopAnimation(_ sender: Any?) { animating = false; refresh() }
    private func refresh() {
        let showActivity = isIndeterminate && animating && !paused
        activity.isHidden = !showActivity
        if showActivity { activity.startAnimation(nil) } else { activity.stopAnimation(nil) }
        setAccessibilityMinValue(NSNumber(value: minValue))
        setAccessibilityMaxValue(NSNumber(value: maxValue))
        setAccessibilityValue(isIndeterminate ? nil : NSNumber(value: boundedValue))
        needsDisplay = true; needsLayout = true
    }
    override func draw(_ dirtyRect: NSRect) {
        let track = NSBezierPath(roundedRect: trackRect, xRadius: 4, yRadius: 4)
        NSColor.labelColor.withAlphaComponent(0.14).setFill(); track.fill()
        guard filledRect.width > 0 else { return }
        NSGraphicsContext.saveGraphicsState(); track.addClip()
        NSColor.systemPurple.setFill()
        NSBezierPath(roundedRect: filledRect, xRadius: min(4, filledRect.width/2), yRadius: 4).fill()
        NSGraphicsContext.restoreGraphicsState()
    }
}
