import ScribelineCore

extension ProjectTemplate {
  static let floor = ProjectTemplate(
    kind: .floor,
    steps: [
      TemplateStep(
        "hazards",
        "Rule out asbestos",
        "Find out when the building was built and when the floor was last replaced. Do this before you lift, sand or drill anything.",
        warning: "In a building built or renovated before 1994, old vinyl, floor tiles, adhesive and filler can contain asbestos. In some countries it was used even later. You cannot see it. Stop, leave the floor as it is, and have a specialist take a sample first."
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
        "Add 5 to 10 percent for cutting waste, more for angled rooms. Buy all packs from the same batch. Buy underlay, spacers, skirting and door bars at the same time. With underfloor heating, check that floor and underlay are approved for it.",
        requires: ["measure"]
      ),
      TemplateStep(
        "acclimatise",
        "Let the packs rest for 48 hours",
        "Lay the closed packs flat in the room where the floor goes. Keep the room at 18 to 22 °C and 40 to 60 percent humidity, or at what the maker asks for. Do not open the packs yet.",
        requires: ["material"]
      ),
      TemplateStep(
        "strip",
        "Remove skirting and the old floor",
        "Pull off the skirting, take up the old covering and remove staples, nails and adhesive. Number the skirting on the back if you want to use it again. Cables can run behind it.",
        warning: "Black glue under old parquet, cork or tiles can contain tar or asbestos. Do not scrape, sand or heat it. Leave it alone and have it tested first.",
        requires: ["hazards"]
      ),
      TemplateStep(
        "subfloor",
        "Check that the subfloor is flat, dry and firm",
        "Lay a long straightedge on the floor in several directions. Most makers allow 2 to 3 mm per metre. Have the moisture of a new screed measured with the CM method. The limit is 2.0 percent for cement screed and 0.5 percent for calcium sulphate screed, or 1.8 and 0.3 percent with underfloor heating. For real wood on cement screed, stay 0.2 percent lower. A wooden subfloor may hold 10 percent at most. A new heated screed also needs its heat-up run first: ask the installer for the record.",
        warning: "Never drill, chisel or screw into a floor with underfloor heating or unknown pipes. Screed samples may only be taken at the marked points. If boards give way or beams are soft, have a carpenter look at the structure.",
        measurements: ["Largest dip under the straightedge"],
        requires: ["strip"]
      ),
      TemplateStep(
        "level",
        "Level and clean the subfloor",
        "Sand down high spots, fill low spots with levelling compound and let it dry as long as the bag says. Screw down creaking boards on a wooden floor. Vacuum twice.",
        warning: "Find the pipes and cables under the boards before you drive a screw, and never screw into a floor with underfloor heating. Sanding screed or filler makes harmful dust: wear an FFP3 mask and use a sander with extraction.",
        requires: ["subfloor"]
      ),
      TemplateStep(
        "doors",
        "Shorten door frames and doors",
        "Put a piece of floor on a piece of underlay against the frame and saw along the top. The floor slides under the frame with 2 to 3 mm of air. If the door no longer clears the new floor, lift it off, tape over the cut line and saw the bottom.",
        warning: "Never shorten a fire door or the entrance door of a flat. A hollow door has only a narrow solid edge at the bottom, so check how much the maker lets you take off. A steel frame stays as it is.",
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
        "Lay the boards along the main light or along the longer wall. Work out how wide the last row will be. If it is under 5 cm, saw the first row narrower so that both are about the same. Mix boards from several packs. Plan a gap for a door bar in every doorway, and leave the floor out under fitted kitchen units.",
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
        "Start each row with an offcut of at least 30 cm and keep the end joints at least 30 cm apart. Some wood floors need 50 cm. Close joints with a tapping block, never with the hammer directly. If the room is longer or wider than 8 m, check where the maker wants an expansion joint.",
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
        warning: "Cables and heating pipes often run low in the wall. Look for them with a detector before you nail or drill.",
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
