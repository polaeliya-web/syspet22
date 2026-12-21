// =====================================================================
// THE CREATURE: everything that makes your pet YOURS lives here.
// Hanfy, a little pharaoh who rules the kingdom inside your computer.
// Every member draws at least one face; write who drew which in README.md.
// =====================================================================
const CREATURE = {
  name: "Hanfy",
  species: "Hanfy, a little pharaoh who rules the kingdom inside your computer",

  // the pharaoh drawn around the face: headdress (nemes) with the cobra
  // on the forehead, and the royal beard. {FACE} = the mood's face
  body: [
    "        _.-^-._        ",
    "      .'  /S\\  '.      ",
    "     /===========\\     ",
    "    /==|{FACE}|==\\    ",
    "   /===|       |===\\   ",
    "  /====\\_______/====\\  ",
    "         \\|||/         ",
    "          \\|/          ",
  ],

  // one ASCII face per mood (keep every face the same width: 7 chars)
  faces: {
    happy:    " ^ v ^ ",   // drawn by: ________
    tired:    " - _ - ",   // drawn by: ________
    hungry:   " o O o ",   // drawn by: ________
    feverish: " > ~ < ",   // drawn by: ________
    scared:   " O _ O ",   // drawn by: ________
    worried:  " . _ . ",   // drawn by: ________
    sleeping: " u _ u ",   // drawn by: ________
  },

  // the way he talks: like a proud king. {reason} = why
  sentences: {
    happy:    "By the Nile! My kingdom runs smoothly today.",
    tired:    "Building pyramids is exhausting work... ({reason})",
    hungry:   "Bring me bread and dates! My royal storehouse is almost full. ({reason})",
    feverish: "It is hotter than the desert sun in here! ({reason})",
    scared:   "Guards! Someone is sneaking into my tomb! ({reason})",
    worried:  "The stars warn me: trouble is coming to my kingdom. ({reason})",
    sleeping: "The pharaoh is resting in his chamber... ({reason})",
  },

  // decoration next to the face for some moods
  extras: { tired: "zZ", hungry: "~", feverish: "#", scared: "!!", worried: "?", sleeping: "z" },

  // his habit: return a short string or null. s = state.json
  habit(s) {
    if (s.rx_kbs + s.tx_kbs > 1024) return "*waves his golden staff* (the messengers are busy)";
    return null;
  },
};
