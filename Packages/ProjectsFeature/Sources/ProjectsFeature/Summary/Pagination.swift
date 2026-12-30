import Foundation

func paginate(heights: [CGFloat], pageHeight: CGFloat, spacing: CGFloat) -> [[Int]] {
  var pages: [[Int]] = []
  var used: CGFloat = 0
  for (index, height) in heights.enumerated() {
    if !pages.isEmpty, used + spacing + height <= pageHeight {
      pages[pages.count - 1].append(index)
      used += spacing + height
    } else {
      pages.append([index])
      used = height
    }
  }
  return pages
}
