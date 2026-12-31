import Foundation

extension String {
  var redacted: String {
    rules.reduce(self) { text, rule in
      rule.pattern.stringByReplacingMatches(
        in: text, range: NSRange(text.startIndex..., in: text), withTemplate: rule.replacement)
    }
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

private let rules = [
  Rule(#"(https?://)(?:[^/\s@]*@)?([^/\s?#"'<>\\]+)[^\s"'<>\\,)}]*"#, "$1$2/…"),
  Rule(#"(?:file://)?/(?:private|var|Users|Volumes|tmp|home)/[^"“”„«»<>\\\n,;{}()=]*?(\.\w{1,12})?(?=["“”„«»<>\\\n,;{}()=]|$|: |\. )"#, "<file>$1"),
  Rule(#"[“„][^“”\n]*[“”]"#, "“…”"),
  Rule(#"«[^«»\n]*»"#, "«…»"),
  Rule(#"‘[^‘’\n]*’"#, "‘…’"),
  Rule(#"[\w.+-]+@[\w-]+(?:\.[\w-]+)+"#, "<email>"),
  Rule(#"\b_[0-9a-f]{32}\b"#, "<user>"),
]
