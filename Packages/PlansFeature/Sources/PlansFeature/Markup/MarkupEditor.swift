import PaperKit
import PencilKit
import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

struct MarkupEditor: UIViewControllerRepresentable {
  let page: PlanPage
  let preview: CGImage?
  let markup: PaperMarkup
  let camera: PlanCamera
  let onChange: (PaperMarkup) -> Void

  func makeUIViewController(context: Context) -> MarkupViewController {
    MarkupViewController(page: page, preview: preview, markup: markup, camera: camera, onChange: onChange)
  }

  func updateUIViewController(_ controller: MarkupViewController, context: Context) {
    controller.onChange = onChange
  }
}

extension FeatureSet {
  static let planMarkup = FeatureSet.version1
}

final class MarkupViewController: UIViewController, @MainActor PaperMarkupViewController.Delegate {
  var onChange: (PaperMarkup) -> Void
  private let paper: PaperMarkupViewController
  private let insertion = MarkupEditViewController(supportedFeatureSet: .planMarkup)
  private let toolPicker = PKToolPicker()
  private let camera: PlanCamera
  private var hasShownStartFrame = false

  init(
    page: PlanPage,
    preview: CGImage?,
    markup: PaperMarkup,
    camera: PlanCamera,
    onChange: @escaping (PaperMarkup) -> Void
  ) {
    self.camera = camera
    self.onChange = onChange
    paper = PaperMarkupViewController(markup: markup, supportedFeatureSet: .planMarkup)
    super.init(nibName: nil, bundle: nil)
    paper.contentView = PlanPageView(page: page, preview: preview)
    paper.zoomRange = 0.05...12
  }

  required init?(coder: NSCoder) {
    nil
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor(.canvas)
    paper.overrideUserInterfaceStyle = .light
    addChild(paper)
    paper.view.frame = view.bounds
    paper.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(paper.view)
    paper.didMove(toParent: self)
    paper.delegate = self
    insertion.delegate = paper
    toolPicker.colorUserInterfaceStyle = .light
    toolPicker.addObserver(paper)
    toolPicker.accessoryItem = UIBarButtonItem(
      title: String(localized: "Add shape or text", bundle: .module),
      image: UIImage(systemName: "plus"),
      primaryAction: UIAction { [weak self] action in self?.showInsertion(from: action.sender) }
    )
    paper.pencilKitResponderState.activeToolPicker = toolPicker
    paper.pencilKitResponderState.toolPickerVisibility = .visible
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    guard !hasShownStartFrame, view.bounds.width > 0 else { return }
    hasShownStartFrame = true
    paper.view.layoutIfNeeded()
    let zoom = camera.viewport.zoom
    let size = CGSize(width: view.bounds.width / zoom, height: view.bounds.height / zoom)
    paper.contentVisibleFrame = CGRect(
      x: camera.center.x - size.width / 2,
      y: camera.center.y - size.height / 2,
      width: size.width,
      height: size.height
    )
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    paper.becomeFirstResponder()
  }

  func paperMarkupViewControllerDidChangeMarkup(_ paperMarkupViewController: PaperMarkupViewController) {
    guard let markup = paperMarkupViewController.markup else { return }
    onChange(markup)
  }

  func paperMarkupViewControllerDidChangeContentVisibleFrame(_ paperMarkupViewController: PaperMarkupViewController) {
    let frame = paperMarkupViewController.contentVisibleFrame
    guard hasShownStartFrame, frame.width > 0 else { return }
    let zoom = view.bounds.width / frame.width
    camera.move(
      to: PagePoint(x: frame.midX, y: frame.midY),
      viewport: PlanViewport(origin: CGPoint(x: -frame.minX * zoom, y: -frame.minY * zoom), zoom: zoom)
    )
  }

  private func showInsertion(from sender: Any?) {
    insertion.modalPresentationStyle = .popover
    insertion.popoverPresentationController?.sourceItem =
      (sender as? any UIPopoverPresentationControllerSourceItem) ?? view
    present(insertion, animated: true)
  }
}
