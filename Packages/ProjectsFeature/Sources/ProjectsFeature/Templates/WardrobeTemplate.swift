import ScribelineCore

extension ProjectTemplate {
  static let wardrobe = ProjectTemplate(
    kind: .wardrobe,
    steps: [
      TemplateStep(
        "walls",
        "Check the walls",
        "Look for cables and pipes with a detector first. Then knock and drill a small test hole to find out if the walls are masonry or plasterboard. Note sockets and switches. Have the cause of any damp patch fixed before you build. On an outside wall, plan a few centimetres of air behind the cabinets, with openings at the bottom and top.",
        warning: "Use the detector before every hole. It can miss plastic water pipes. Moving a socket or switch is a job for an electrician, a gas pipe is one for a gas fitter, and a junction box must stay within reach. In a building built or renovated before 1994, plaster, filler and tile adhesive can contain asbestos: have a sample tested before you drill or sand."
      ),
      TemplateStep(
        "measure",
        "Measure the niche",
        "Measure from wall to wall, above the skirting: the width at the bottom, middle and top, the height and depth on both sides, and both diagonals. If the diagonals differ, the niche is out of square. The smallest width counts. Use a level to see how much higher the floor is at one end.",
        measurements: [
          "Width at the bottom", "Width in the middle", "Width at the top",
          "Height, left side", "Height, right side",
          "Depth, left side", "Depth, right side",
          "Diagonal, bottom left to top right", "Diagonal, bottom right to top left",
          "Height difference of the floor",
        ]
      ),
      TemplateStep(
        "plan",
        "Plan the inside",
        "Sort out what hangs and what lies. Hanging clothes need about 60 cm of inside depth. Keep shelves of 19 mm board under about 80 cm, less for books. Leave room at both sides and at the top for filler strips, and check that the doors can open.",
        requires: ["measure"]
      ),
      TemplateStep(
        "assembly-height",
        "Check that the cabinets can be stood up",
        "A cabinet that is put together lying down needs its diagonal as free height to stand up. Draw height and depth of the cabinet side on the floor and measure from corner to corner. If the ceiling is too low, make the plinth separately or put the cabinet together standing.",
        measurements: ["Ceiling height", "Diagonal of the cabinet side"],
        requires: ["plan"]
      ),
      TemplateStep(
        "cut-list",
        "Write the cut list and order",
        "List every part with length, width, thickness and edge banding. Use only measurements you took by tape or laser. All cabinets together should be 2 to 4 cm narrower than the smallest width, and filler strips wider than the gap they cover. Have the boards cut at the timber shop and order hinges, rails and fixings.",
        requires: ["assembly-height"]
      ),
      TemplateStep(
        "clear",
        "Clear the niche",
        "Take off the skirting inside the niche, patch holes and paint the walls now, while you can still reach them.",
        requires: ["walls"]
      ),
      TemplateStep(
        "plinth",
        "Build and level the plinth",
        "Set the plinth on the highest point of the floor and shim it until it is level in both directions. Everything above depends on it.",
        requires: ["cut-list", "clear"]
      ),
      TemplateStep(
        "drill",
        "Drill and edge the boards",
        "Check every board against the cut list and mark front and inside. Band the visible edges, then drill the rows for shelves and hinges with a jig. Always drill left and right sides as a pair.",
        requires: ["cut-list"]
      ),
      TemplateStep(
        "carcass",
        "Put the cabinets together",
        "Join sides, top and bottom, then measure both diagonals. When they are equal the cabinet is square. Fix the back panel now, because it keeps it that way.",
        measurements: ["Cabinet diagonal 1", "Cabinet diagonal 2"],
        requires: ["drill"]
      ),
      TemplateStep(
        "place",
        "Stand the cabinets in the niche",
        "Lift the cabinets onto the plinth with a second person. Line up the front edges, clamp the cabinets together and screw them to each other.",
        requires: ["plinth", "carcass"]
      ),
      TemplateStep(
        "secure",
        "Fix the cabinets to the wall",
        "Fix every cabinet near the top with fixings that suit the wall. Fill the space behind the bracket with a shim so that the cabinet does not bend.",
        warning: "An unfixed wardrobe can tip over and kill a child. Check for cables and pipes before you drill, and do not load the wardrobe before it is fixed.",
        requires: ["place"]
      ),
      TemplateStep(
        "scribe",
        "Scribe the filler strips",
        "Hold the strip plumb against the wall, set the compass to the widest gap and draw the shape of the wall onto the strip. Saw just outside the line, plane to fit and fix the strip.",
        measurements: ["Gap at the bottom", "Gap in the middle", "Gap at the top"],
        requires: ["secure"]
      ),
      TemplateStep(
        "inside",
        "Fit shelves, rails and drawers",
        "Fit the drawer runners before the shelves above them. Fix clothes rails to the sides or hang them from a fixed shelf.",
        requires: ["secure"]
      ),
      TemplateStep(
        "doors",
        "Hang and adjust the doors",
        "Hang the doors from one side to the other. Set the height first, then the side gap, then the depth, until the gaps are even.",
        measurements: ["Gap between the doors"],
        requires: ["scribe", "inside"]
      ),
      TemplateStep(
        "finish",
        "Check and finish",
        "Pull at the top of the cabinets to check that they hold. Cover the screw heads, seal the joint to the wall with acrylic and note the hinge type for later.",
        requires: ["doors"]
      ),
    ]
  )
}
