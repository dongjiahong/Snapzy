//
//  QuickAccessCoreTests.swift
//  SnapzyTests
//
//  Unit tests for Quick Access models and countdown behavior.
//

import AppKit
import Carbon.HIToolbox
import XCTest
@testable import Snapzy

@MainActor
final class QuickAccessCoreTests: XCTestCase {
  // Keep MainActor ObservableObjects alive for the test process; XCTest scope
  // cleanup can crash while deinitializing app-level observable stores.
  private static var retainedActionStores: [QuickAccessActionConfigurationStore] = []
  private static var retainedPinWindowStates: [QuickAccessPinWindowState] = []

  func testQuickAccessItem_formatsVideoDurationAndOmitsInvalidDurations() {
    let thumbnail = NSImage(size: CGSize(width: 16, height: 16))
    let video = QuickAccessItem(
      url: URL(fileURLWithPath: "/tmp/demo.mov"),
      thumbnail: thumbnail,
      duration: 90.9
    )
    let invalidVideo = QuickAccessItem(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/bad.mov"),
      thumbnail: thumbnail,
      capturedAt: Date(),
      itemType: .video,
      duration: -.infinity
    )
    let screenshot = QuickAccessItem(
      url: URL(fileURLWithPath: "/tmp/demo.png"),
      thumbnail: thumbnail
    )

    XCTAssertTrue(video.isVideo)
    XCTAssertEqual(video.formattedDuration, "01:30s")
    // Durations >= 1 hour surface the hours field instead of overflowing minutes.
    let hourLongVideo = QuickAccessItem(
      url: URL(fileURLWithPath: "/tmp/long.mov"),
      thumbnail: thumbnail,
      duration: 3661
    )
    XCTAssertEqual(hourLongVideo.formattedDuration, "1:01:01s")
    XCTAssertNil(invalidVideo.formattedDuration)
    XCTAssertFalse(screenshot.isVideo)
    XCTAssertNil(screenshot.formattedDuration)
  }

  func testQuickAccessProcessingState_identifiesProcessingOnly() {
    XCTAssertFalse(QuickAccessProcessingState.idle.isProcessing)
    XCTAssertTrue(QuickAccessProcessingState.processing(progress: nil).isProcessing)
    XCTAssertTrue(QuickAccessProcessingState.processing(progress: 0.4).isProcessing)
    XCTAssertFalse(QuickAccessProcessingState.complete.isProcessing)
    XCTAssertFalse(QuickAccessProcessingState.failed.isProcessing)
  }

  func testQuickAccessCardDragPolicy_classifiesRightPanelDirections() {
    let policy = QuickAccessCardDragPolicy(dismissDirection: 1)

    XCTAssertEqual(policy.intent(forHorizontalTranslation: 30), .undetermined)
    XCTAssertEqual(policy.intent(forHorizontalTranslation: 31), .swipeToDismiss)
    XCTAssertEqual(policy.intent(forHorizontalTranslation: -31), .dragToApp)
  }

  func testQuickAccessCardDragPolicy_classifiesLeftPanelDirections() {
    let policy = QuickAccessCardDragPolicy(dismissDirection: -1)

    XCTAssertEqual(policy.intent(forHorizontalTranslation: -31), .swipeToDismiss)
    XCTAssertEqual(policy.intent(forHorizontalTranslation: 31), .dragToApp)
  }

  func testQuickAccessCardDragPolicy_dismissesByDistanceOrVelocity() {
    let policy = QuickAccessCardDragPolicy(dismissDirection: 1)

    XCTAssertFalse(policy.shouldDismiss(horizontalTranslation: 80, horizontalVelocity: 300))
    XCTAssertTrue(policy.shouldDismiss(horizontalTranslation: 81, horizontalVelocity: 0))
    XCTAssertTrue(policy.shouldDismiss(horizontalTranslation: 10, horizontalVelocity: 301))
    XCTAssertFalse(policy.shouldDismiss(horizontalTranslation: -81, horizontalVelocity: 0))
    XCTAssertFalse(policy.shouldDismiss(horizontalTranslation: -10, horizontalVelocity: -301))
  }

  func testQuickAccessTrackpadSwipeHelpers_requiresPreciseDominantHorizontalScroll() {
    XCTAssertEqual(
      QuickAccessTrackpadSwipeHelpers.horizontalDelta(
        scrollingDeltaX: 12,
        scrollingDeltaY: 2,
        hasPreciseScrollingDeltas: true,
        sensitivityMultiplier: 1.0
      ),
      12
    )
    XCTAssertNil(
      QuickAccessTrackpadSwipeHelpers.horizontalDelta(
        scrollingDeltaX: 12,
        scrollingDeltaY: 10,
        hasPreciseScrollingDeltas: true,
        sensitivityMultiplier: 1.0
      )
    )
    XCTAssertNil(
      QuickAccessTrackpadSwipeHelpers.horizontalDelta(
        scrollingDeltaX: 0.25,
        scrollingDeltaY: 0,
        hasPreciseScrollingDeltas: true,
        sensitivityMultiplier: 1.0
      )
    )
    XCTAssertNil(
      QuickAccessTrackpadSwipeHelpers.horizontalDelta(
        scrollingDeltaX: 12,
        scrollingDeltaY: 0,
        hasPreciseScrollingDeltas: false,
        sensitivityMultiplier: 1.0
      )
    )
    XCTAssertNil(
      QuickAccessTrackpadSwipeHelpers.horizontalDelta(
        scrollingDeltaX: .nan,
        scrollingDeltaY: 0,
        hasPreciseScrollingDeltas: true,
        sensitivityMultiplier: 1.0
      )
    )
  }

  func testQuickAccessTrackpadSwipeHelpers_sensitivityMultiplierAmplifiesDelta() {
    XCTAssertEqual(
      QuickAccessTrackpadSwipeHelpers.horizontalDelta(
        scrollingDeltaX: 10,
        scrollingDeltaY: 1,
        hasPreciseScrollingDeltas: true,
        sensitivityMultiplier: 0.5
      ),
      5
    )
    XCTAssertEqual(
      QuickAccessTrackpadSwipeHelpers.horizontalDelta(
        scrollingDeltaX: 10,
        scrollingDeltaY: 1,
        hasPreciseScrollingDeltas: true,
        sensitivityMultiplier: 3.0
      ),
      30
    )
    XCTAssertNil(
      QuickAccessTrackpadSwipeHelpers.horizontalDelta(
        scrollingDeltaX: 10,
        scrollingDeltaY: 1,
        hasPreciseScrollingDeltas: false,
        sensitivityMultiplier: 3.0
      )
    )
  }

  func testQuickAccessTrackpadSwipeHelpers_dismissesByDistanceOrVelocity() {
    XCTAssertFalse(
      QuickAccessTrackpadSwipeHelpers.shouldDismiss(
        horizontalTranslation: 80,
        horizontalVelocity: 300
      )
    )
    XCTAssertTrue(
      QuickAccessTrackpadSwipeHelpers.shouldDismiss(
        horizontalTranslation: 81,
        horizontalVelocity: 0
      )
    )
    XCTAssertTrue(
      QuickAccessTrackpadSwipeHelpers.shouldDismiss(
        horizontalTranslation: 10,
        horizontalVelocity: 301
      )
    )
  }

  func testQuickAccessTrackpadSwipeModeStore_persistsMode() {
    let defaults = makeIsolatedDefaults()

    let store = QuickAccessTrackpadSwipeModeStore(defaults: defaults)
    XCTAssertEqual(store.mode, .inverted)

    store.setMode(.natural)
    XCTAssertEqual(store.mode, .natural)

    let reloadedStore = QuickAccessTrackpadSwipeModeStore(defaults: defaults)
    XCTAssertEqual(reloadedStore.mode, .natural)
  }

  func testQuickAccessTrackpadSwipeModeStore_resetToDefault() {
    let defaults = makeIsolatedDefaults()

    let store = QuickAccessTrackpadSwipeModeStore(defaults: defaults)
    store.setMode(.natural)
    store.resetToDefault()

    XCTAssertEqual(store.mode, .inverted)
  }

  func testQuickAccessDragMonitorView_scopesScrollEventsToCardBounds() {
    final class MockLocationEvent: NSEvent {
      private let point: NSPoint

      init(point: NSPoint) {
        self.point = point
        super.init()
      }

      @available(*, unavailable)
      required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
      }

      override var locationInWindow: NSPoint { point }
    }

    let monitor = QuickAccessDragMonitorView(
      fileURL: URL(fileURLWithPath: "/tmp/demo.png"),
      thumbnail: NSImage(size: CGSize(width: 16, height: 16)),
      dismissDirection: 1,
      dragDropEnabled: true,
      twoFingerSwipeToDismissEnabled: true,
      swipeMode: .natural,
      swipeSensitivity: 1.0,
      onDragStarted: {},
      onDragEnded: { _ in },
      onSwipeChanged: { _ in },
      onSwipeEnded: { _, _ in }
    )
    monitor.frame = NSRect(x: 0, y: 0, width: 180, height: 112)

    XCTAssertTrue(monitor.containsEventLocation(MockLocationEvent(point: NSPoint(x: 90, y: 56))))
    XCTAssertFalse(monitor.containsEventLocation(MockLocationEvent(point: NSPoint(x: 200, y: 56))))
    XCTAssertFalse(monitor.containsEventLocation(MockLocationEvent(point: NSPoint(x: 90, y: 140))))
  }

  func testQuickAccessItemEquality_tracksMutablePresentationState() {
    let id = UUID()
    let thumbnail = NSImage(size: CGSize(width: 16, height: 16))
    let capturedAt = Date()
    let thumbnailVersion = UUID()
    let base = QuickAccessItem(
      id: id,
      url: URL(fileURLWithPath: "/tmp/demo.png"),
      thumbnail: thumbnail,
      capturedAt: capturedAt,
      itemType: .screenshot,
      duration: nil,
      thumbnailVersion: thumbnailVersion
    )
    var uploaded = base
    uploaded.cloudURL = URL(string: "https://cdn.example.com/demo.png")

    XCTAssertEqual(base, base)
    XCTAssertNotEqual(base, uploaded)

    var pinned = base
    pinned.isPinned = true
    XCTAssertNotEqual(base, pinned)
  }

  func testQuickAccessPinWindowSizing_baseSizeMatchesCapturedImage() {
    let large = QuickAccessPinWindowSizing.baseSize(for: CGSize(width: 3000, height: 2000))
    XCTAssertEqual(large.width, 3000, accuracy: 0.001)
    XCTAssertEqual(large.height, 2000, accuracy: 0.001)

    let tiny = QuickAccessPinWindowSizing.baseSize(for: CGSize(width: 24, height: 16))
    XCTAssertEqual(tiny.width, 24, accuracy: 0.001)
    XCTAssertEqual(tiny.height, 16, accuracy: 0.001)
  }

  func testQuickAccessPinWindowState_allowsZoomingBeyondScreenSize() {
    let image = NSImage(size: CGSize(width: 400, height: 300))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/pinned.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 400, height: 300)
    )
    Self.retainedPinWindowStates.append(state)

    var displaySize = state.applyZoomStep(0.35)

    XCTAssertEqual(state.zoomPercent, 135)
    XCTAssertEqual(displaySize.width, 540, accuracy: 0.001)
    XCTAssertEqual(displaySize.height, 405, accuracy: 0.001)

    displaySize = state.applyZoomStep(4)

    XCTAssertEqual(state.zoomPercent, 535)
    XCTAssertEqual(displaySize.width, 2140, accuracy: 0.001)
    XCTAssertEqual(displaySize.height, 1605, accuracy: 0.001)
  }

  func testQuickAccessPinWindowState_shrinkStopsAtInteractiveEdge() {
    let image = NSImage(size: CGSize(width: 400, height: 300))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/pinned.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 400, height: 300)
    )
    Self.retainedPinWindowStates.append(state)

    let displaySize = state.applyZoomStep(-10)

    XCTAssertEqual(displaySize.height, QuickAccessPinWindowSizing.minimumInteractiveEdge, accuracy: 0.001)
  }

  func testQuickAccessPinWindowState_tinyImageDoesNotUpscaleWhenShrinking() {
    let image = NSImage(size: CGSize(width: 24, height: 16))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/tiny.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 24, height: 16)
    )
    Self.retainedPinWindowStates.append(state)

    let displaySize = state.setZoomPercent(50)

    XCTAssertEqual(state.zoomPercent, 100)
    XCTAssertEqual(displaySize.width, 24, accuracy: 0.001)
  }

  func testQuickAccessPinWindowSizing_constrainedFrameKeepsOversizedWindowSize() {
    let frame = NSRect(x: 100, y: 100, width: 900, height: 700)
    let visibleFrame = NSRect(x: 0, y: 0, width: 800, height: 600)

    let constrainedFrame = QuickAccessPinWindowSizing.constrainedFrame(
      frame,
      visibleFrame: visibleFrame
    )

    XCTAssertEqual(constrainedFrame.width, 900, accuracy: 0.001)
    XCTAssertEqual(constrainedFrame.height, 700, accuracy: 0.001)
  }

  func testQuickAccessPinWindowSizing_constrainedFrameKeepsFittingWindowOnScreen() {
    let frame = NSRect(x: -50, y: 580, width: 200, height: 100)
    let visibleFrame = NSRect(x: 0, y: 0, width: 800, height: 600)

    let constrainedFrame = QuickAccessPinWindowSizing.constrainedFrame(
      frame,
      visibleFrame: visibleFrame
    )

    XCTAssertEqual(constrainedFrame.minX, 24, accuracy: 0.001)
    XCTAssertEqual(constrainedFrame.maxY, 576, accuracy: 0.001)
  }

  func testQuickAccessPinWindowSizing_placesPinOverCapturedRegion() {
    let visibleFrame = NSRect(x: 0, y: 0, width: 1440, height: 900)
    let captureRect = NSRect(x: 100, y: 200, width: 400, height: 300)

    let frame = QuickAccessPinWindowSizing.frame(
      placingCapturedRegion: captureRect,
      size: captureRect.size,
      visibleFrame: visibleFrame
    )

    XCTAssertEqual(frame.origin.x, captureRect.origin.x, accuracy: 0.001)
    XCTAssertEqual(frame.origin.y, captureRect.origin.y, accuracy: 0.001)
    XCTAssertEqual(frame.size, captureRect.size)
  }

  func testQuickAccessPinWindowSizing_centersLargerPinOnCapturedRegion() {
    let visibleFrame = NSRect(x: 0, y: 0, width: 1440, height: 900)
    let captureRect = NSRect(x: 100, y: 200, width: 400, height: 300)
    let pinSize = CGSize(width: 500, height: 400)

    let frame = QuickAccessPinWindowSizing.frame(
      placingCapturedRegion: captureRect,
      size: pinSize,
      visibleFrame: visibleFrame
    )

    XCTAssertEqual(frame.midX, captureRect.midX, accuracy: 0.001)
    XCTAssertEqual(frame.midY, captureRect.midY, accuracy: 0.001)
  }

  func testQuickAccessPinWindowSizing_keepsCapturedRegionPinOnScreen() {
    let visibleFrame = NSRect(x: 0, y: 0, width: 1440, height: 900)
    let captureRect = NSRect(x: 1380, y: 100, width: 400, height: 300)

    let frame = QuickAccessPinWindowSizing.frame(
      placingCapturedRegion: captureRect,
      size: captureRect.size,
      visibleFrame: visibleFrame
    )

    XCTAssertEqual(frame.maxX, visibleFrame.maxX - 24, accuracy: 0.001)
    XCTAssertEqual(frame.origin.y, 100, accuracy: 0.001)
  }

  func testQuickAccessPinWindow_scrollZoomStepIgnoresInvalidDeltas() throws {
    let step = QuickAccessPinWindow.scrollZoomStep(
      scrollingDeltaY: 2,
      hasPreciseScrollingDeltas: false
    )

    let unwrappedStep = try XCTUnwrap(step)
    XCTAssertEqual(unwrappedStep, 2.0 * QuickAccessPinWindow.scrollZoomSensitivityCoarse, accuracy: 0.001)
    XCTAssertNil(
      QuickAccessPinWindow.scrollZoomStep(
        scrollingDeltaY: .infinity,
        hasPreciseScrollingDeltas: false
      )
    )

    let stepPrecise = QuickAccessPinWindow.scrollZoomStep(
      scrollingDeltaY: 2,
      hasPreciseScrollingDeltas: true
    )
    let unwrappedPrecise = try XCTUnwrap(stepPrecise)
    XCTAssertEqual(unwrappedPrecise, 2.0 * QuickAccessPinWindow.scrollZoomSensitivityPrecise, accuracy: 0.001)

    let stepDiagonal = QuickAccessPinWindow.scrollZoomStep(
      scrollingDeltaX: 3,
      scrollingDeltaY: 4,
      hasPreciseScrollingDeltas: true
    )
    let unwrappedDiagonal = try XCTUnwrap(stepDiagonal)
    XCTAssertEqual(unwrappedDiagonal, 5.0 * QuickAccessPinWindow.scrollZoomSensitivityPrecise, accuracy: 0.001)

    let stepHorizontal = QuickAccessPinWindow.scrollZoomStep(
      scrollingDeltaX: -5,
      scrollingDeltaY: 0,
      hasPreciseScrollingDeltas: true
    )
    let unwrappedHorizontal = try XCTUnwrap(stepHorizontal)
    XCTAssertEqual(unwrappedHorizontal, -5.0 * QuickAccessPinWindow.scrollZoomSensitivityPrecise, accuracy: 0.001)
  }

  func testQuickAccessPinWindow_magnifyZoomStepRequiresFiniteDelta() {
    XCTAssertEqual(
      QuickAccessPinWindow.magnifyZoomStep(magnification: 0.18),
      0.18 * QuickAccessPinWindow.magnificationZoomSensitivity
    )
    XCTAssertNil(
      QuickAccessPinWindow.magnifyZoomStep(magnification: .nan)
    )
  }

  func testQuickAccessPinWindow_requestMagnifyZoomRoutesFiniteSteps() {
    let image = NSImage(size: CGSize(width: 24, height: 16))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/pinned.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 320, height: 220)
    )
    Self.retainedPinWindowStates.append(state)

    let window = QuickAccessPinWindow(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
      state: state
    )
    defer { window.close() }

    var steps: [CGFloat] = []
    window.onZoomStepRequested = { steps.append($0) }

    XCTAssertTrue(window.requestMagnifyZoom(magnification: 0.14))
    XCTAssertEqual(steps.count, 1)
    XCTAssertEqual(steps[0], 0.14 * QuickAccessPinWindow.magnificationZoomSensitivity, accuracy: 0.001)

    XCTAssertFalse(window.requestMagnifyZoom(magnification: 0))
    XCTAssertEqual(steps.count, 1)
  }

  func testQuickAccessPinWindow_sendEventInterceptorsScrollWheel() throws {
    let image = NSImage(size: CGSize(width: 24, height: 16))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/pinned.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 320, height: 220)
    )
    Self.retainedPinWindowStates.append(state)

    let window = QuickAccessPinWindow(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
      state: state
    )
    defer { window.close() }

    var steps: [CGFloat] = []
    window.onZoomStepRequested = { steps.append($0) }

    class MockScrollWheelEvent: NSEvent {
      private var _deltaX: CGFloat = 0.0
      private var _deltaY: CGFloat = 0.0
      private var _modifierFlags: NSEvent.ModifierFlags = []
      private var _hasPreciseDeltas: Bool = false

      static func make(deltaX: CGFloat = 0.0, deltaY: CGFloat, modifierFlags: NSEvent.ModifierFlags, hasPreciseDeltas: Bool = false) -> MockScrollWheelEvent {
        let event = MockScrollWheelEvent()
        event._deltaX = deltaX
        event._deltaY = deltaY
        event._modifierFlags = modifierFlags
        event._hasPreciseDeltas = hasPreciseDeltas
        return event
      }

      override var type: NSEvent.EventType { return .scrollWheel }
      override var scrollingDeltaX: CGFloat { return _deltaX }
      override var scrollingDeltaY: CGFloat { return _deltaY }
      override var modifierFlags: NSEvent.ModifierFlags { return _modifierFlags }
      override var hasPreciseScrollingDeltas: Bool { return _hasPreciseDeltas }
    }

    let eventWithCmd = MockScrollWheelEvent.make(deltaY: 2.0, modifierFlags: [.command])
    window.sendEvent(eventWithCmd)
    XCTAssertEqual(steps.count, 1)
    XCTAssertEqual(steps[0], 2.0 * QuickAccessPinWindow.scrollZoomSensitivityCoarse, accuracy: 0.001)

    let eventWithoutCmd = MockScrollWheelEvent.make(deltaY: 2.0, modifierFlags: [])
    window.sendEvent(eventWithoutCmd)
    XCTAssertEqual(steps.count, 2)
    XCTAssertEqual(steps[1], 2.0 * QuickAccessPinWindow.scrollZoomSensitivityCoarse, accuracy: 0.001)

    let eventPrecise = MockScrollWheelEvent.make(deltaY: 10.0, modifierFlags: [], hasPreciseDeltas: true)
    window.sendEvent(eventPrecise)
    XCTAssertEqual(steps.count, 3)
    XCTAssertEqual(steps[2], 10.0 * QuickAccessPinWindow.scrollZoomSensitivityPrecise, accuracy: 0.001)

    let eventDiagonal = MockScrollWheelEvent.make(deltaX: 6.0, deltaY: 8.0, modifierFlags: [], hasPreciseDeltas: true)
    window.sendEvent(eventDiagonal)
    XCTAssertEqual(steps.count, 4)
    XCTAssertEqual(steps[3], 10.0 * QuickAccessPinWindow.scrollZoomSensitivityPrecise, accuracy: 0.001)
  }

  func testQuickAccessPinWindow_controlCCopiesPinnedImage() {
    let window = makePinWindow()
    defer { window.close() }

    var copyCount = 0
    window.onCopyRequested = { copyCount += 1 }

    let copied = window.handleKeyDownIfNeeded(
      MockKeyDownEvent.make(keyCode: UInt16(kVK_ANSI_C), modifierFlags: [.control])
    )
    XCTAssertTrue(copied)
    XCTAssertEqual(copyCount, 1)

    let commandC = window.handleKeyDownIfNeeded(
      MockKeyDownEvent.make(keyCode: UInt16(kVK_ANSI_C), modifierFlags: [.command])
    )
    XCTAssertFalse(commandC)
    XCTAssertEqual(copyCount, 1)
  }

  func testQuickAccessPinWindow_commandERequestsAnnotate() {
    let window = makePinWindow()
    defer { window.close() }

    var editCount = 0
    window.onEditRequested = { editCount += 1 }

    let edited = window.handleKeyDownIfNeeded(
      MockKeyDownEvent.make(keyCode: UInt16(kVK_ANSI_E), modifierFlags: [.command])
    )
    XCTAssertTrue(edited)
    XCTAssertEqual(editCount, 1)

    // Modified combos and other keys must fall through rather than hijack ⌘E.
    XCTAssertFalse(
      window.handleKeyDownIfNeeded(
        MockKeyDownEvent.make(keyCode: UInt16(kVK_ANSI_E), modifierFlags: [.command, .shift])
      )
    )
    XCTAssertFalse(
      window.handleKeyDownIfNeeded(
        MockKeyDownEvent.make(keyCode: UInt16(kVK_ANSI_E), modifierFlags: [.control])
      )
    )
    XCTAssertFalse(
      window.handleKeyDownIfNeeded(
        MockKeyDownEvent.make(keyCode: UInt16(kVK_ANSI_C), modifierFlags: [.command])
      )
    )
    XCTAssertEqual(editCount, 1)
  }

  func testQuickAccessPinWindowManager_refreshReloadsPinsWithoutQuickAccessItem() throws {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("pin-refresh-\(UUID().uuidString).png")
    defer { try? FileManager.default.removeItem(at: url) }

    func writePNG(width: Int, height: Int) throws {
      let cgImage = try XCTUnwrap(TestImageFactory.solidColor(width: width, height: height))
      let data = try XCTUnwrap(
        NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:])
      )
      try data.write(to: url, options: .atomic)
    }

    try writePNG(width: 300, height: 200)
    let item = QuickAccessItem(url: url, thumbnail: NSImage(size: CGSize(width: 16, height: 16)))
    let manager = QuickAccessPinWindowManager.shared
    // Not closed on purpose: deallocating the controller inside XCTest aborts in the
    // Swift runtime (same MainActor-deinit hazard as the retained stores above).
    XCTAssertTrue(manager.show(item: item) { _ in })
    XCTAssertEqual(manager.pinnedImage(forURL: url)?.size, CGSize(width: 300, height: 200))

    // The editor saves over the pinned file; the pin has no Quick Access item to hear about it.
    try writePNG(width: 600, height: 400)
    manager.refresh(url: url)

    XCTAssertEqual(manager.pinnedImage(forURL: url)?.size, CGSize(width: 600, height: 400))
  }

  func testQuickAccessPinWindow_doubleClickRequestsClose() {
    let window = makePinWindow()
    defer { window.close() }

    var closeCount = 0
    window.onDoubleClickRequested = { closeCount += 1 }

    XCTAssertFalse(window.handleDoubleClickIfNeeded(MockMouseUpEvent.make(clickCount: 1)))
    XCTAssertEqual(closeCount, 0)

    XCTAssertTrue(window.handleDoubleClickIfNeeded(MockMouseUpEvent.make(clickCount: 2)))
    XCTAssertEqual(closeCount, 1)
  }

  func testQuickAccessPinWindow_allowsMovingAboveTopScreenEdge() {
    let window = makePinWindow()
    defer { window.close() }

    let screen = NSScreen.main ?? NSScreen.screens.first
    let topMaxY = screen?.frame.maxY ?? 900
    let aboveTopFrame = NSRect(x: 120, y: topMaxY - 40, width: 320, height: 220)

    XCTAssertFalse(window.isMovableByWindowBackground)
    XCTAssertEqual(window.constrainFrameRect(aboveTopFrame, to: screen), aboveTopFrame)

    window.setFrameOrigin(NSPoint(x: 120, y: topMaxY - 300))
    window.beginWindowDrag(mouseLocation: NSPoint(x: 200, y: topMaxY - 200))
    XCTAssertTrue(window.updateWindowDrag(mouseLocation: NSPoint(x: 200, y: topMaxY + 60)))
    XCTAssertTrue(window.endWindowDrag())
    XCTAssertEqual(window.frame.origin.y, topMaxY - 40, accuracy: 0.5)
    XCTAssertGreaterThan(window.frame.maxY, topMaxY)
  }

  func testQuickAccessPinWindow_requestMagnifyZoomDirectCall() throws {
    let image = NSImage(size: CGSize(width: 24, height: 16))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/pinned.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 320, height: 220)
    )
    Self.retainedPinWindowStates.append(state)

    let window = QuickAccessPinWindow(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
      state: state
    )
    defer { window.close() }

    var steps: [CGFloat] = []
    window.onZoomStepRequested = { steps.append($0) }

    XCTAssertTrue(window.requestMagnifyZoom(magnification: 0.15))
    XCTAssertEqual(steps.count, 1)
    XCTAssertEqual(steps[0], 0.15 * QuickAccessPinWindow.magnificationZoomSensitivity, accuracy: 0.001)
  }


  func testQuickAccessPinWindow_levelSurvivesFloatingPanelConfiguration() {
    let image = NSImage(size: CGSize(width: 24, height: 16))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/pinned.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 320, height: 220)
    )
    Self.retainedPinWindowStates.append(state)

    let window = QuickAccessPinWindow(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
      state: state
    )
    defer { window.close() }

    XCTAssertTrue(window.isFloatingPanel)
    XCTAssertGreaterThan(window.level.rawValue, NSWindow.Level.floating.rawValue + 1)
  }

  func testQuickAccessWindowLevels_keepActiveEditorsAboveCardsAndBelowPins() {
    let panel = QuickAccessPanel(
      contentRect: NSRect(x: 0, y: 0, width: 204, height: 520)
    )
    defer { panel.close() }

    let pinWindow = makePinWindow()
    defer { pinWindow.close() }

    let annotateWindow = AnnotateWindow(
      contentRect: NSRect(x: 0, y: 0, width: 800, height: 600)
    )
    defer { annotateWindow.close() }

    let videoEditorWindow = VideoEditorWindow(
      contentRect: NSRect(x: 0, y: 0, width: 800, height: 600)
    )
    defer { videoEditorWindow.close() }

    annotateWindow.applyActiveEditorLevel()
    videoEditorWindow.applyActiveEditorLevel()

    XCTAssertEqual(panel.level, .floating)
    XCTAssertGreaterThan(annotateWindow.level.rawValue, panel.level.rawValue)
    XCTAssertGreaterThan(videoEditorWindow.level.rawValue, panel.level.rawValue)
    XCTAssertEqual(annotateWindow.level, videoEditorWindow.level)
    XCTAssertGreaterThan(pinWindow.level.rawValue, annotateWindow.level.rawValue)
    XCTAssertGreaterThan(pinWindow.level.rawValue, videoEditorWindow.level.rawValue)
  }

  func testQuickAccessPanel_interactiveRegionTracksVisibleCardsOnly() {
    let panelHeight =
      QuickAccessLayout.scaledCardHeight(1) * 5
      + QuickAccessLayout.cardSpacing * 4
      + QuickAccessLayout.containerPadding * 2
    let panel = QuickAccessPanel(
      contentRect: NSRect(x: 100, y: 100, width: 204, height: panelHeight)
    )
    defer { panel.close() }

    panel.updatePassthroughRegion(itemCount: 1, scale: 1)

    XCTAssertEqual(
      QuickAccessPanel.interactiveContentHeight(itemCount: 1, scale: 1, panelHeight: panelHeight),
      QuickAccessLayout.cardHeight + QuickAccessLayout.containerPadding * 2,
      accuracy: 0.001
    )
    XCTAssertTrue(panel.containsInteractivePoint(NSPoint(x: 150, y: 120)))
    XCTAssertFalse(panel.containsInteractivePoint(NSPoint(x: 150, y: panel.frame.maxY - 10)))
  }

  func testQuickAccessActionConfigurationStore_usesDefaultOrderAndEnabledActions() {
    let defaults = makeIsolatedDefaults()
    let store = makeActionConfigurationStore(defaults: defaults)

    XCTAssertEqual(store.actionOrder, QuickAccessActionKind.defaultOrder)
    XCTAssertEqual(store.orderedActions(includeDisabled: false), QuickAccessActionKind.defaultOrder)
    XCTAssertEqual(store.slotAssignments, QuickAccessActionSlot.defaultAssignments)
    XCTAssertTrue(store.isEnabled(.pinToScreen))
  }

  func testQuickAccessActionKind_contextMenuOrderKeepsCloseAndDeleteAtEnd() {
    let configuredOrder: [QuickAccessActionKind] = [
      .copy,
      .saveOrOpen,
      .dismiss,
      .delete,
      .edit,
      .uploadToCloud,
      .pinToScreen,
    ]

    XCTAssertEqual(
      QuickAccessActionKind.contextMenuOrder(from: configuredOrder),
      [.copy, .saveOrOpen, .edit, .uploadToCloud, .pinToScreen, .dismiss, .delete]
    )
  }

  func testQuickAccessActionConfigurationStore_filtersUnknownIdsAndAppendsMissingActions() {
    let defaults = makeIsolatedDefaults()
    defaults.set(
      [
        QuickAccessActionKind.delete.rawValue,
        "future-action",
        QuickAccessActionKind.copy.rawValue,
        QuickAccessActionKind.copy.rawValue,
      ],
      forKey: PreferencesKeys.quickAccessActionOrder
    )
    defaults.set(
      [
        QuickAccessActionKind.copy.rawValue,
        "future-action",
      ],
      forKey: PreferencesKeys.quickAccessEnabledActions
    )

    let store = makeActionConfigurationStore(defaults: defaults)

    XCTAssertEqual(
      store.actionOrder,
      [.delete, .copy, .saveOrOpen, .dismiss, .edit, .uploadToCloud, .pinToScreen]
    )
    XCTAssertEqual(store.orderedActions(includeDisabled: false), [.copy])
  }

  func testQuickAccessActionConfigurationStore_preservesExplicitPinToScreenDisable() {
    let defaults = makeIsolatedDefaults()
    defaults.set(
      QuickAccessActionKind.defaultOrder.map(\.rawValue),
      forKey: PreferencesKeys.quickAccessActionOrder
    )
    defaults.set(
      QuickAccessActionKind.defaultOrder
        .filter { $0 != .pinToScreen }
        .map(\.rawValue),
      forKey: PreferencesKeys.quickAccessEnabledActions
    )

    let store = makeActionConfigurationStore(defaults: defaults)

    XCTAssertFalse(store.isEnabled(.pinToScreen))
    XCTAssertFalse(store.orderedActions(includeDisabled: false).contains(.pinToScreen))
  }

  func testQuickAccessActionConfigurationStore_togglesMovesAndPersistsActions() {
    let defaults = makeIsolatedDefaults()
    let store = makeActionConfigurationStore(defaults: defaults)

    store.setEnabled(.uploadToCloud, enabled: false)
    store.moveAction(from: IndexSet(integer: 0), to: 3)

    XCTAssertFalse(store.isEnabled(.uploadToCloud))
    XCTAssertEqual(
      store.actionOrder,
      [.saveOrOpen, .dismiss, .copy, .delete, .edit, .uploadToCloud, .pinToScreen]
    )
    XCTAssertEqual(store.slotAssignments, QuickAccessActionSlot.defaultAssignments)

    let reloadedStore = makeActionConfigurationStore(defaults: defaults)
    XCTAssertFalse(reloadedStore.isEnabled(.uploadToCloud))
    XCTAssertEqual(reloadedStore.actionOrder, store.actionOrder)
    XCTAssertEqual(reloadedStore.slotAssignments, QuickAccessActionSlot.defaultAssignments)

    reloadedStore.assignAction(.uploadToCloud, to: .centerTop)
    reloadedStore.clearSlot(.bottomLeading)

    XCTAssertEqual(reloadedStore.action(in: .centerTop), .uploadToCloud)
    XCTAssertNil(reloadedStore.action(in: .bottomTrailing))
    XCTAssertNil(reloadedStore.action(in: .bottomLeading))

    let placementReload = makeActionConfigurationStore(defaults: defaults)
    XCTAssertEqual(placementReload.action(in: .centerTop), .uploadToCloud)
    XCTAssertNil(placementReload.action(in: .bottomTrailing))
    XCTAssertNil(placementReload.action(in: .bottomLeading))

    placementReload.resetToDefaults()
    XCTAssertEqual(placementReload.actionOrder, QuickAccessActionKind.defaultOrder)
    XCTAssertEqual(placementReload.orderedActions(includeDisabled: false), QuickAccessActionKind.defaultOrder)
    XCTAssertEqual(placementReload.slotAssignments, QuickAccessActionSlot.defaultAssignments)
  }

  func testQuickAccessActionConfigurationStore_filtersSlotAssignmentsAndPreservesEmptySlots() {
    let defaults = makeIsolatedDefaults()
    defaults.set(
      [
        QuickAccessActionSlot.centerTop.rawValue: "future-action",
        QuickAccessActionSlot.centerBottom.rawValue: "",
        QuickAccessActionSlot.topTrailing.rawValue: QuickAccessActionKind.delete.rawValue,
        QuickAccessActionSlot.topLeading.rawValue: QuickAccessActionKind.delete.rawValue,
      ],
      forKey: PreferencesKeys.quickAccessActionSlotAssignments
    )

    let store = makeActionConfigurationStore(defaults: defaults)

    XCTAssertNil(store.action(in: .centerTop))
    XCTAssertNil(store.action(in: .centerBottom))
    XCTAssertEqual(store.action(in: .topTrailing), .delete)
    XCTAssertNil(store.action(in: .topLeading))
    XCTAssertEqual(store.action(in: .bottomLeading), .edit)
    XCTAssertEqual(store.action(in: .bottomTrailing), .uploadToCloud)
  }

  func testQuickAccessCountdownTimer_pauseResumePreservesRemainingTime() async throws {
    try skipIfRunningInCI()
    var didExpire = false
    let expiration = expectation(description: "timer expires after resume")
    let clock = ManualQuickAccessCountdownTimerClock()
    let timer = QuickAccessCountdownTimer(duration: 0.08, clock: clock) {
      didExpire = true
      expiration.fulfill()
    }

    timer.start()
    await clock.waitForSleepCallCount(1)
    clock.advance(by: 0.03)
    timer.pause()

    XCTAssertTrue(timer.isPaused)
    XCTAssertFalse(timer.isRunning)

    clock.advance(by: 0.12)
    await Task.yield()
    XCTAssertFalse(didExpire)

    timer.resume()
    XCTAssertTrue(timer.isRunning)

    await clock.waitForSleepCallCount(2)
    clock.advance(by: 0.05)

    await fulfillment(of: [expiration], timeout: 1.0)
    XCTAssertTrue(didExpire)
  }

  func testQuickAccessCountdownTimer_cancelPreventsExpiration() async throws {
    try skipIfRunningInCI()
    var didExpire = false
    let clock = ManualQuickAccessCountdownTimerClock()
    let timer = QuickAccessCountdownTimer(duration: 0.03, clock: clock) {
      didExpire = true
    }

    timer.start()
    await clock.waitForSleepCallCount(1)
    timer.cancel()
    clock.advance(by: 0.08)
    await Task.yield()

    XCTAssertFalse(didExpire)
    XCTAssertFalse(timer.isRunning)
    XCTAssertFalse(timer.isPaused)
  }

  private func makeIsolatedDefaults() -> UserDefaults {
    let suiteName = "SnapzyTests.QuickAccess.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defaults.removePersistentDomain(forName: suiteName)
    return defaults
  }

  private func makeActionConfigurationStore(
    defaults: UserDefaults
  ) -> QuickAccessActionConfigurationStore {
    let store = QuickAccessActionConfigurationStore(defaults: defaults)
    Self.retainedActionStores.append(store)
    return store
  }

  private func makePinWindow() -> QuickAccessPinWindow {
    let image = NSImage(size: CGSize(width: 24, height: 16))
    let state = QuickAccessPinWindowState(
      id: UUID(),
      url: URL(fileURLWithPath: "/tmp/pinned.png"),
      image: image,
      thumbnail: image,
      baseSize: CGSize(width: 320, height: 220)
    )
    Self.retainedPinWindowStates.append(state)

    return QuickAccessPinWindow(
      contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
      state: state
    )
  }
}

private final class MockKeyDownEvent: NSEvent {
  private var _keyCode: UInt16 = 0
  private var _modifierFlags: NSEvent.ModifierFlags = []

  static func make(keyCode: UInt16, modifierFlags: NSEvent.ModifierFlags) -> MockKeyDownEvent {
    let event = MockKeyDownEvent()
    event._keyCode = keyCode
    event._modifierFlags = modifierFlags
    return event
  }

  override var type: NSEvent.EventType { .keyDown }
  override var keyCode: UInt16 { _keyCode }
  override var modifierFlags: NSEvent.ModifierFlags { _modifierFlags }
}

private final class MockMouseUpEvent: NSEvent {
  private var _clickCount = 1

  static func make(clickCount: Int) -> MockMouseUpEvent {
    let event = MockMouseUpEvent()
    event._clickCount = clickCount
    return event
  }

  override var type: NSEvent.EventType { .leftMouseUp }
  override var clickCount: Int { _clickCount }
}

@MainActor
private final class ManualQuickAccessCountdownTimerClock: QuickAccessCountdownTimerClock {
  private struct SleepRequest {
    let wakeTime: TimeInterval
    let continuation: CheckedContinuation<Void, Never>
  }

  private(set) var now: TimeInterval = 0
  private var sleepRequests: [SleepRequest] = []
  private var sleepCallCount = 0
  private var sleepCallWaiters: [(expectedCount: Int, continuation: CheckedContinuation<Void, Never>)] = []

  func sleep(for duration: TimeInterval) async {
    await withCheckedContinuation { continuation in
      sleepCallCount += 1
      resumeSatisfiedSleepCallWaiters()

      let wakeTime = now + max(0, duration)
      guard wakeTime > now else {
        continuation.resume()
        return
      }

      sleepRequests.append(SleepRequest(wakeTime: wakeTime, continuation: continuation))
    }
  }

  func advance(by duration: TimeInterval) {
    now += duration

    var readyContinuations: [CheckedContinuation<Void, Never>] = []
    sleepRequests.removeAll { request in
      guard request.wakeTime <= now else { return false }
      readyContinuations.append(request.continuation)
      return true
    }

    readyContinuations.forEach { $0.resume() }
  }

  func waitForSleepCallCount(_ expectedCount: Int) async {
    guard sleepCallCount < expectedCount else { return }

    await withCheckedContinuation { continuation in
      sleepCallWaiters.append((expectedCount, continuation))
    }
  }

  private func resumeSatisfiedSleepCallWaiters() {
    var readyContinuations: [CheckedContinuation<Void, Never>] = []
    sleepCallWaiters.removeAll { waiter in
      guard sleepCallCount >= waiter.expectedCount else { return false }
      readyContinuations.append(waiter.continuation)
      return true
    }

    readyContinuations.forEach { $0.resume() }
  }
}
