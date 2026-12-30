import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PlanCanvas: UIViewRepresentable {
  let page: PlanPage
  let preview: CGImage?
  let markup: RenderedMarkup?
  let camera: PlanCamera
  let focus: PagePoint?

  func makeUIView(context: Context) -> PlanScrollView {
    PlanScrollView(page: page, preview: preview, camera: camera, focus: focus)
  }

  func updateUIView(_ view: PlanScrollView, context: Context) {
    view.markup = markup
  }
}

final class PlanScrollView: UIScrollView, UIScrollViewDelegate {
  private let page: PlanPage
  private let pageView: PlanPageView
  private let camera: PlanCamera
  private let focus: PagePoint?
  private var laidOutSize = CGSize.zero
  private var fitZoom = 1.0
  private var displayLink: CADisplayLink?
  private var animation: (start: CFTimeInterval, from: (PagePoint, Double), to: (PagePoint, Double))?

  var markup: RenderedMarkup? {
    didSet {
      if markup != oldValue { pageView.show(markup) }
    }
  }

  init(page: PlanPage, preview: CGImage?, camera: PlanCamera, focus: PagePoint?) {
    self.page = page
    self.camera = camera
    self.focus = focus
    pageView = PlanPageView(page: page, preview: preview)
    super.init(frame: .zero)
    delegate = self
    backgroundColor = UIColor(.canvas)
    contentInsetAdjustmentBehavior = .never
    showsVerticalScrollIndicator = false
    showsHorizontalScrollIndicator = false
    contentSize = page.bounds.size
    addSubview(pageView)
    let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
    doubleTap.numberOfTapsRequired = 2
    addGestureRecognizer(doubleTap)
  }

  required init?(coder: NSCoder) {
    nil
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard bounds.size != laidOutSize, bounds.width > 0, bounds.height > 0 else { return }
    let previousFit = laidOutSize == .zero ? nil : fitZoom
    let previous = camera.hasMoved ? (center: camera.center, zoom: camera.viewport.zoom) : nil
    laidOutSize = .zero
    fitZoom = min(bounds.width / page.size.width, bounds.height / page.size.height) * 0.94
    minimumZoomScale = fitZoom * 0.7
    maximumZoomScale = max(12, fitZoom * 8)
    contentInset = UIEdgeInsets(
      top: bounds.height / 2,
      left: bounds.width / 2,
      bottom: bounds.height / 2,
      right: bounds.width / 2
    )
    laidOutSize = bounds.size
    if let previous {
      let wasFitted = previousFit.map { previous.zoom <= $0 } ?? false
      show(previous.center, zoom: wasFitted ? fitZoom : previous.zoom)
    } else if let focus {
      show(focus, zoom: fitZoom * 3)
    } else {
      show(page.size.center, zoom: fitZoom)
    }
  }

  override func willMove(toWindow newWindow: UIWindow?) {
    super.willMove(toWindow: newWindow)
    if newWindow == nil { stopAnimation() }
  }

  func viewForZooming(in scrollView: UIScrollView) -> UIView? {
    pageView
  }

  func scrollViewDidScroll(_ scrollView: UIScrollView) {
    report()
  }

  func scrollViewDidZoom(_ scrollView: UIScrollView) {
    report()
  }

  func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
    stopAnimation()
  }

  func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
    stopAnimation()
  }

  private func report() {
    guard laidOutSize == bounds.size else { return }
    let viewport = PlanViewport(origin: CGPoint(x: -contentOffset.x, y: -contentOffset.y), zoom: zoomScale)
    let center = viewport.pagePoint(for: CGPoint(x: laidOutSize.width / 2, y: laidOutSize.height / 2))
    camera.move(to: page.size.clamp(center), viewport: viewport)
  }

  private func show(_ point: PagePoint, zoom: Double) {
    zoomScale = min(max(zoom, minimumZoomScale), maximumZoomScale)
    contentOffset = CGPoint(
      x: point.x * zoomScale - bounds.width / 2,
      y: point.y * zoomScale - bounds.height / 2
    )
    report()
  }

  @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
    let isZoomedIn = zoomScale > fitZoom * 1.5
    let location = gesture.location(in: pageView)
    let target = isZoomedIn ? page.size.center : page.size.clamp(PagePoint(x: location.x, y: location.y))
    animate(to: target, zoom: isZoomedIn ? fitZoom : fitZoom * 3)
  }

  private func animate(to point: PagePoint, zoom: Double) {
    stopAnimation()
    guard !UIAccessibility.isReduceMotionEnabled else {
      show(point, zoom: zoom)
      return
    }
    animation = (CACurrentMediaTime(), (camera.center, zoomScale), (point, zoom))
    let link = CADisplayLink(target: self, selector: #selector(advanceAnimation))
    link.add(to: .main, forMode: .common)
    displayLink = link
  }

  @objc private func advanceAnimation(_ link: CADisplayLink) {
    guard let animation else { return }
    let time = min((CACurrentMediaTime() - animation.start) / 0.3, 1)
    let eased = 1 - pow(1 - time, 3)
    let (fromPoint, fromZoom) = animation.from
    let (toPoint, toZoom) = animation.to
    show(
      PagePoint(
        x: fromPoint.x + (toPoint.x - fromPoint.x) * eased,
        y: fromPoint.y + (toPoint.y - fromPoint.y) * eased
      ),
      zoom: fromZoom * pow(toZoom / fromZoom, eased)
    )
    if time == 1 { stopAnimation() }
  }

  private func stopAnimation() {
    displayLink?.invalidate()
    displayLink = nil
    animation = nil
  }
}
