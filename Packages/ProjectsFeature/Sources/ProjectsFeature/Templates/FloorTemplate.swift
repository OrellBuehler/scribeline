import ScribelineCore

extension ProjectTemplate {
  static let floor = ProjectTemplate(
    kind: .floor,
    steps: [
      TemplateStep(
        "hazards",
        "Rule out asbestos",
        "Find out when the building was built and when the floor was last replaced. Do this before you lift, sand or drill anything.",
        warning: "In a building from before 1990, old vinyl, floor tiles, adhesive and filler can contain asbestos. In some countries it was used even later. You cannot see it. Stop, leave the floor as it is, and have a specialist take a sample first."
      ),
      TemplateStep(
        "measure",
        "Measure the room",
        "Measure each wall at floor level. Measure length and width on both sides, because rooms are rarely square. Note the space under every door.",
        measurements: ["Length, left side", "Length, right side", "Width, near end", "Width, far end", "Space under the door"]
      ),
      TemplateStep(
        "material",
        "Choose and buy the floor",
        "Add 5 to 10 % for cutting waste, more for angled rooms. Buy all packs from the same batch. Buy underlay, spacers, skirting and door bars at the same time. With underfloor heating, check that floor and underlay are approved for it.",
        requires: ["measure"]
      ),
      TemplateStep(
        "acclimatise",
        "Let the packs rest for 48 hours",
        "Lay the closed packs flat in the room where the floor goes. Keep the room at 15 to 30 °C and 40 to 70 % humidity, or at what the maker asks for.",
        requires: ["material"]
      ),
      TemplateStep(
        "strip",
        "Remove skirting and the old floor",
        "Pull off the skirting, take up the old covering and remove staples, nails and adhesive. Number the skirting on the back if you want to use it again.",
        requires: ["hazards"]
      ),
      TemplateStep(
        "subfloor",
        "Check that the subfloor is flat, dry and firm",
        "Lay a long straightedge on the floor in several directions. Most makers allow 2 to 3 mm per metre. Have the moisture of a new screed measured: with the CM method it must be below 2.0 % for cement screed and 0.5 % for calcium sulphate screed. With underfloor heating the limits are 1.8 % and 0.3 %.",
        warning: "Never drill or screw into a floor with underfloor heating or unknown pipes. If boards give way or beams are soft, have a carpenter look at the structure.",
        measurements: ["Largest dip under the straightedge"],
        requires: ["strip"]
      ),
      TemplateStep(
        "level",
        "Level and clean the subfloor",
        "Sand down high spots, fill low spots with levelling compound and let it dry as long as the bag says. Screw down creaking boards. Vacuum twice.",
        requires: ["subfloor"]
      ),
      TemplateStep(
        "doors",
        "Shorten door frames and doors",
        "Put a piece of floor on a piece of underlay against the frame and saw along the top. The floor slides under the frame with 2 to 3 mm of air. Check that the door still clears the new floor.",
        measurements: ["Floor plus underlay, thickness"],
        requires: ["material", "level"]
      ),
      TemplateStep(
        "underlay",
        "Lay the vapour barrier and underlay",
        "On screed or concrete, lay PE foil with the overlap the maker gives, tape it and turn it up at the walls. Leave the foil out on wooden subfloors. Lay the underlay edge to edge, never overlapping.",
        requires: ["level"]
      ),
      TemplateStep(
        "layout",
        "Plan the rows",
        "Lay the boards along the main light or along the longer wall. Work out how wide the last row will be. If it is under 5 cm, saw the first row narrower so that both are about the same. Mix boards from several packs.",
        measurements: ["Width of the last row"],
        requires: ["measure", "material"]
      ),
      TemplateStep(
        "first-row",
        "Lay the first row",
        "Set spacers for a gap of 12 to 15 mm to every wall, or what the maker asks for. The first row has to be dead straight, so check it with a string line.",
        measurements: ["Gap to the wall"],
        requires: ["acclimatise", "doors", "underlay", "layout"]
      ),
      TemplateStep(
        "rows",
        "Lay the remaining rows",
        "Start each row with an offcut of at least 30 cm and keep the end joints at least 30 cm apart. Close joints with a tapping block, never with the hammer directly. If the room is longer or wider than 8 m, check where the maker wants an expansion joint.",
        requires: ["first-row"]
      ),
      TemplateStep(
        "last-row",
        "Fit pipes and the last row",
        "Drill holes for heating pipes about 30 mm larger than the pipe and cover them with a rosette. Measure the last row at several points, saw it to width and pull it in with a pull bar.",
        requires: ["rows"]
      ),
      TemplateStep(
        "skirting",
        "Fit skirting and door bars",
        "Take out all spacers. Fix the skirting to the wall and never to the floor, so the floor can move. Fit the door bars.",
        requires: ["last-row"]
      ),
      TemplateStep(
        "finish",
        "Check and tidy up",
        "Walk the whole floor and listen for creaks. Check that the doors open freely. Keep a pack of boards and the label with the batch number for repairs.",
        requires: ["skirting"]
      ),
    ]
  )
}
