import Foundation

extension String {
  var redacted: String {
    let text = rules.reduce(String(prefix(8000))) { text, rule in
      rule.pattern.stringByReplacingMatches(
        in: text, range: NSRange(text.startIndex..., in: text), withTemplate: rule.replacement)
    }
    return String(text.prefix(4000))
  }
}

private struct Rule: Sendable {
  let pattern: NSRegularExpression
  let replacement: String

  init(_ pattern: String, _ replacement: String) {
    self.pattern = try! NSRegularExpression(pattern: pattern)
    self.replacement = replacement
  }
}

private let fileTypes = "(?i:pdf|jpe?g|png|heic|tiff?|usdz|usda|usdc|reality|obj|mtl|stl|zip|db|sqlite|json|txt)"

private let rules = [
  Rule(#"(https?://)(?:[^/\s@"“”]*@)?([^/\s?#"'“”<>\\]+)[^\s"“”<>]*"#, "$1$2/…"),
  Rule(#"\b(www\.[^/\s"'“”<>]+)/[^\s"“”<>]*"#, "$1/…"),
  Rule(#"(?:file://)?/(?:private|var|Users|Volumes|tmp|home)/[^"“”„«»<>\\\n{}]*?\.(\#(fileTypes))\b"#, "<file>.$1"),
  Rule(#"(?:file://)?/(?:private|var|Users|Volumes|tmp|home)/[^"“”„«»<>\\\n{}]*?(\.\w{1,12})?(?=["“”„«»<>\\\n{}]|$|: |[,.;]? \w+=)"#, "<file>$1"),
  Rule(#"“[^“”\n]*”|„[^“”\n]*[“”]"#, "“…”"),
  Rule(#"«[^«»\n]*»"#, "«…»"),
  Rule(#"‘[^‘’\n]*’|‚[^‚‘’\n]*[‘’]"#, "‘…’"),
  Rule(#""[^"\n]*\.(\#(fileTypes))""#, "\"<file>.$1\""),
  Rule(#"'[^'\n]*\.(\#(fileTypes))'"#, "'<file>.$1'"),
  Rule(#"(?<![^\s"'(=])(?:[^\s"'<>/]+/[^"'<>\n:]*?|[^\s"'<>/]+)\.(\#(fileTypes))\b"#, "<file>.$1"),
  Rule(#"(?<![\w.+-])[\w.+-]{1,64}+@[\w-]{1,63}(?:\.[\w-]{1,63})+"#, "<email>"),
  Rule(#"\b_[0-9a-f]{32}\b"#, "<user>"),
]
