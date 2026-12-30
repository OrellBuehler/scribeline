import Foundation
import Testing
@testable import ProjectsFeature

@Test(arguments: ProjectTemplate.all)
func everyRequirementComesEarlier(template: ProjectTemplate) {
  var seen: Set<String> = []
  for step in template.steps {
    #expect(!seen.contains(step.id))
    #expect(seen.isSuperset(of: step.requires), "\(step.id)")
    seen.insert(step.id)
  }
}

@Test(arguments: ProjectTemplate.all)
func lastStepNeedsEveryOther(template: ProjectTemplate) throws {
  let steps = Dictionary(uniqueKeysWithValues: template.steps.map { ($0.id, $0) })
  var reached: Set<String> = []
  var open = [try #require(template.steps.last).id]
  while let id = open.popLast() {
    if reached.insert(id).inserted {
      open += try #require(steps[id]).requires
    }
  }
  #expect(reached == Set(steps.keys))
}

@Test(arguments: ProjectTemplate.all)
func measurementLabelsAreUniquePerStep(template: ProjectTemplate) {
  for step in template.steps {
    #expect(Set(step.measurements).count == step.measurements.count, "\(step.id)")
  }
}

@Test func dangerousStepsCarryAWarning() {
  func warned(_ template: ProjectTemplate) -> Set<String> {
    Set(template.steps.filter { $0.warning != nil }.map(\.id))
  }
  #expect(warned(.floor) == ["hazards", "strip", "subfloor", "level", "doors", "skirting"])
  #expect(warned(.door) == ["opening", "remove"])
  #expect(warned(.wardrobe) == ["walls", "secure"])
}

@Test(arguments: ProjectTemplate.all)
func everyTextIsInGerman(template: ProjectTemplate) throws {
  let path = try #require(Bundle.module.path(forResource: "de", ofType: "lproj"))
  let german = try #require(Bundle(path: path))
  for step in template.steps {
    for text in [step.title, step.instructions] + step.measurements + [step.warning].compactMap(\.self) {
      #expect(german.localizedString(forKey: text, value: "missing", table: nil) != "missing", "\(text)")
    }
  }
}
