import PlanData
import UIKit

final class PlanTiledLayer: CATiledLayer {
  var page: PlanPage?

  override class func fadeDuration() -> CFTimeInterval {
    0.1
  }

  override init() {
    super.init()
    tileSize = CGSize(width: 1024, height: 1024)
    levelsOfDetail = 8
    levelsOfDetailBias = 4
  }

  override init(layer: Any) {
    page = (layer as? PlanTiledLayer)?.page
    super.init(layer: layer)
  }

  required init?(coder: NSCoder) {
    nil
  }

  override func draw(in ctx: CGContext) {
    page?.draw(in: ctx)
  }
}

final class PlanPageView: UIView {
  private let page: PlanPage
  private let previewView = UIImageView()
  private let markupView = UIImageView()
  private let tiledLayer = PlanTiledLayer()
  private var markupFrame = CGRect.zero

  init(page: PlanPage, preview: CGImage?) {
    self.page = page
    super.init(frame: page.bounds)
    backgroundColor = .white
    isAccessibilityElement = false
    previewView.image = preview.map { UIImage(cgImage: $0) }
    addSubview(previewView)
    tiledLayer.page = page
    tiledLayer.bounds = page.bounds
    layer.addSublayer(tiledLayer)
    addSubview(markupView)
  }

  required init?(coder: NSCoder) {
    nil
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    guard let window else { return }
    tiledLayer.contentsScale = window.screen.scale
    tiledLayer.setNeedsDisplay()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    let scale = bounds.width / page.size.width
    previewView.frame = bounds
    markupView.frame = markupFrame.applying(CGAffineTransform(scaleX: scale, y: scale))
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    tiledLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
    tiledLayer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
    CATransaction.commit()
  }

  func show(_ markup: RenderedMarkup?) {
    markupView.image = markup.map { UIImage(cgImage: $0.image) }
    markupFrame = markup?.frame ?? .zero
    setNeedsLayout()
  }
}
