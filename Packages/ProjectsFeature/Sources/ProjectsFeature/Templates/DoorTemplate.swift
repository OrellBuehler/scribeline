import ScribelineCore

extension ProjectTemplate {
  static let door = ProjectTemplate(
    kind: .door,
    steps: [
      TemplateStep(
        "opening",
        "Check the opening and the kind of door",
        "Confirm that the opening stays the size it is and that this is an ordinary door inside your home.",
        warning: "Stop if the opening has to become wider or higher, or if you want a new one. The wall may carry load, and a structural engineer has to decide. The entrance door of a flat and doors to a stairwell, cellar, garage or boiler room are often fire doors and must be replaced by a specialist."
      ),
      TemplateStep(
        "measure",
        "Measure the opening",
        "Measure the opening in the wall, not inside the old frame. Pry off the trim on one side to see the edge of the wall. Measure the width at the bottom, middle and top, and the height on both sides from the finished floor. The smallest value counts. Measure the wall thickness including plaster and tiles in several places, and use the largest value.",
        measurements: [
          "Width at the bottom", "Width in the middle", "Width at the top",
          "Height, left side", "Height, right side", "Wall thickness",
        ],
        requires: ["opening"]
      ),
      TemplateStep(
        "swing",
        "Decide which way the door opens",
        "Stand on the side the door opens towards. Hinges on the left make it a left-hand door, hinges on the right a right-hand door. Check that it does not hit furniture, a radiator or a light switch.",
        requires: ["opening"]
      ),
      TemplateStep(
        "order",
        "Order the door, frame and fittings",
        "Order by the maker's size table using your smallest width and height and your largest wall thickness. Order the handle set, frame foam, wedges and door spreaders as well.",
        requires: ["measure", "swing"]
      ),
      TemplateStep(
        "delivery",
        "Check the delivery",
        "Compare size, hinge side and finish with your order and look for damage. Do this before you take out the old door, because makers often refuse complaints about parts that are already fitted.",
        requires: ["order"]
      ),
      TemplateStep(
        "remove",
        "Remove the old door and frame",
        "Lift the door off its hinges with a second person. Pry off the trim, saw through the frame and take it out in pieces. Wear gloves and goggles.",
        warning: "Light switches usually sit right beside the door. Look for cables with a detector before you chisel, saw or drill, switch that circuit off, and leave any electrical work to an electrician. In a building built or renovated before 1994, filler and tile adhesive can contain asbestos: have a sample tested before you chisel or sand.",
        requires: ["delivery"]
      ),
      TemplateStep(
        "prepare",
        "Clean up the opening",
        "Knock off loose plaster, fill deep holes and vacuum the sides so that the foam sticks. Check that the new frame fits with 10 to 20 mm of space on each side, or what the maker asks for.",
        requires: ["remove"]
      ),
      TemplateStep(
        "assemble",
        "Assemble the frame",
        "Lay the three parts face down on a blanket. Glue the mitres, pull the corners together with the fittings supplied and check them with a square. Let the glue dry.",
        requires: ["delivery"]
      ),
      TemplateStep(
        "set",
        "Set and align the frame",
        "Stand the frame in the opening and wedge it at the top corners. Make both sides plumb in both directions and the top level. If the floor is still to be laid, put the frame on blocks as high as floor and underlay, plus 3 mm.",
        measurements: ["Height of the finished floor"],
        requires: ["prepare", "assemble"]
      ),
      TemplateStep(
        "brace",
        "Brace the frame and test the door",
        "Set door spreaders at the top, middle and bottom, level with the hinges and the strike plate. Protect the frame with pieces of card. Hang the door, check that the gap is even all round, then take it off again.",
        measurements: ["Clear width at the top", "Clear width in the middle", "Clear width at the bottom"],
        requires: ["set"]
      ),
      TemplateStep(
        "foam",
        "Foam the frame in",
        "Use foam made for door frames, wear gloves and goggles, and air the room. Fill the gap fully behind the hinges and the strike plate, and cover at least a third of each upright. Work in small amounts, because foam expands. A door over 40 kg also needs screws. Leave spreaders and wedges in until the foam has cured for as long as the can says.",
        requires: ["brace"]
      ),
      TemplateStep(
        "trim",
        "Cut the foam and fit the trim",
        "Take out spreaders and wedges, cut the foam flush and push the second half of the frame into its groove. It evens out small differences in wall thickness.",
        requires: ["foam"]
      ),
      TemplateStep(
        "hang",
        "Hang and adjust the door",
        "Hang the door with a second person. To adjust it, lift it off, screw the hinge pin in or out by one turn and hang it again, until the gap is even and the door stays where you leave it.",
        requires: ["trim"]
      ),
      TemplateStep(
        "handle",
        "Fit the handle and strike plate",
        "Fit the handle set and tighten it by hand. The latch has to click in without pushing or lifting the door.",
        requires: ["hang"]
      ),
      TemplateStep(
        "finish",
        "Seal the joints and check",
        "Seal the joint to the wall with acrylic, and the foot of the frame to a hard floor with silicone, so that water stays out. Open and close the door ten times and listen for rubbing.",
        requires: ["handle"]
      ),
    ]
  )
}
