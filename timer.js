// Study Timer logic: phases, the Pokemon rotation and sets, focused-time counting, the day history, the scenery and the study log.
const q = new URLSearchParams(location.search);
const TEST = q.has("speed");                          // test mode (the app passes speed whenever STUDY_TIMER_SPEED is set)
const SPEED = Number(q.get("speed")) || 1;            // speed=60 makes a minute last a second
const KEY = TEST ? "studytimer-test" : "studytimer";  // test runs never touch the real saved state
const DAY_START_HOUR = 4;                              // a study day runs 4am to 4am, so late nights count for the day they started

// Every Pokemon: its sprite (a Pokemon Showdown ani-shiny name; setup.sh downloads sprites/<src>.gif), a theme in its shiny
// colors, and the lines under the timer ("Name: line" must fit the label; the self-test checks). Focus themes: accent (ring,
// play button), accent2 (label), bg1/bg2 (card), sw1/sw2 (swirls), ink (play icon). Break Pokemon need accent, accent2, ink, lines.
const MON = {
  // start of a focus session: fire starters and fire types
  Magmortar:  { src: "magmortar", accent: "#ff6fcf", accent2: "#ffd6f2", bg1: "#d2508f", bg2: "#4a1450", sw1: "rgba(150,70,255,.65)", sw2: "rgba(255,150,225,.5)", ink: "#2a0628", lines: ["heating up", "cannons warm"] },
  Infernape:  { src: "infernape", accent: "#ffb347", accent2: "#fff0cf", bg1: "#c9742e", bg2: "#3d1a0c", sw1: "rgba(255,190,90,.55)", sw2: "rgba(120,190,255,.4)", ink: "#2a1405", lines: ["light the fire", "warm-up rounds"] },
  Blaziken:   { src: "blaziken", accent: "#ffd34d", accent2: "#fff5c7", bg1: "#b9822a", bg2: "#2e2010", sw1: "rgba(255,220,90,.5)", sw2: "rgba(255,140,80,.4)", ink: "#2a2005", lines: ["blaze kick start", "legs fresh, go"] },
  Arcanine:   { src: "arcanine", accent: "#ffcf73", accent2: "#fff4dc", bg1: "#c08a3e", bg2: "#3a2210", sw1: "rgba(255,215,140,.5)", sw2: "rgba(255,160,90,.4)", ink: "#2a1a05", lines: ["full sprint start", "fetch the first one"] },
  Typhlosion: { src: "typhlosion", accent: "#ff7a6b", accent2: "#ffe0d6", bg1: "#b44a4a", bg2: "#3a1216", sw1: "rgba(255,120,90,.55)", sw2: "rgba(255,210,150,.4)", ink: "#2a0808", lines: ["back flames on", "first rep"] },
  Cinderace:  { src: "cinderace", accent: "#ff8f4d", accent2: "#ffe6d4", bg1: "#a8502c", bg2: "#2b1410", sw1: "rgba(255,150,80,.55)", sw2: "rgba(255,255,255,.3)", ink: "#2a1005", lines: ["kick it off", "first touch"] },
  Charizard:  { src: "charizard", accent: "#ff8a2b", accent2: "#ffe9cf", bg1: "#6b5e5e", bg2: "#1c1416", sw1: "rgba(247,128,17,.5)", sw2: "rgba(255,90,70,.35)", ink: "#2a1205", lines: ["black flame start", "wings out, go"] },
  Delphox:    { src: "delphox", accent: "#ff6f6a", accent2: "#ffe1df", bg1: "#7a5c84", bg2: "#24182b", sw1: "rgba(235,96,90,.5)", sw2: "rgba(200,170,230,.4)", ink: "#2a0807", lines: ["wand lit", "read the flames"] },
  Incineroar: { src: "incineroar", accent: "#ffa94d", accent2: "#fff0d9", bg1: "#8a4a44", bg2: "#221a1a", sw1: "rgba(224,79,70,.5)", sw2: "rgba(250,163,55,.4)", ink: "#2a1505", lines: ["ring entrance", "belt on, start"] },
  Emboar:     { src: "emboar", accent: "#9fd0ff", accent2: "#e6f3ff", bg1: "#5c5550", bg2: "#1a1716", sw1: "rgba(172,204,241,.5)", sw2: "rgba(255,170,120,.3)", ink: "#071a33", lines: ["blue beard blaze", "charge in"] },
  Skeledirge: { src: "skeledirge", accent: "#ff5cc0", accent2: "#ffe0f3", bg1: "#8a3a6e", bg2: "#24131d", sw1: "rgba(212,37,151,.5)", sw2: "rgba(221,183,50,.4)", ink: "#2a0620", lines: ["sing it awake", "warm-up aria"] },
  Ninetales:  { src: "ninetales", accent: "#c9d4ff", accent2: "#f0f3ff", bg1: "#5f6488", bg2: "#1a1c30", sw1: "rgba(200,210,255,.45)", sw2: "rgba(255,200,150,.3)", ink: "#141a3a", lines: ["nine tails lit", "calm fire start"] },
  Houndoom:   { src: "houndoom", accent: "#8fa8ff", accent2: "#e5ebff", bg1: "#44507a", bg2: "#121523", sw1: "rgba(91,110,167,.55)", sw2: "rgba(255,140,90,.35)", ink: "#0a1235", lines: ["on the hunt", "track it down"] },
  Volcarona:  { src: "volcarona", accent: "#ffd24a", accent2: "#fff4cc", bg1: "#6e6a8c", bg2: "#1c1a2c", sw1: "rgba(187,151,39,.5)", sw2: "rgba(220,221,239,.35)", ink: "#2a2005", lines: ["sun dance start", "wings up"] },
  Ceruledge:  { src: "ceruledge", accent: "#a9a2ff", accent2: "#ecebff", bg1: "#3e3680", bg2: "#0f0d24", sw1: "rgba(152,146,241,.5)", sw2: "rgba(120,60,200,.4)", ink: "#120c3a", lines: ["blades drawn", "first cut"] },
  Chandelure: { src: "chandelure", accent: "#ffa552", accent2: "#fff0dc", bg1: "#4a4f46", bg2: "#141611", sw1: "rgba(253,158,68,.5)", sw2: "rgba(211,208,176,.3)", ink: "#2a1505", lines: ["lights on", "candles lit"] },
  Rapidash:   { src: "rapidash", accent: "#e8dca8", accent2: "#f7f3e0", bg1: "#6c6a8c", bg2: "#1b1a28", sw1: "rgba(123,121,156,.55)", sw2: "rgba(223,215,175,.35)", ink: "#2a2510", lines: ["full gallop", "hoof it"] },
  Talonflame: { src: "talonflame", accent: "#ff7a5c", accent2: "#ffe3da", bg1: "#8e4038", bg2: "#231310", sw1: "rgba(184,70,61,.5)", sw2: "rgba(211,171,128,.4)", ink: "#2a0b05", lines: ["dive in fast", "flame charge"] },
  // middle of the session: the fun mix
  Goodra:     { src: "goodra", accent: "#ffd66b", accent2: "#fff2c4", bg1: "#8064be", bg2: "#241a4d", sw1: "rgba(255,228,150,.45)", sw2: "rgba(255,165,205,.4)", ink: "#2a1e05", lines: ["steady and smooth", "one problem at a time"] },
  Ambipom:    { src: "ambipom", accent: "#ff7ad1", accent2: "#ffe1c9", bg1: "#a8357f", bg2: "#38103f", sw1: "rgba(255,185,140,.5)", sw2: "rgba(205,95,255,.5)", ink: "#2a0628", lines: ["swinging through", "no phone, hands busy"] },
  Sylveon:    { src: "sylveon", accent: "#7fe0e0", accent2: "#e2fbfb", bg1: "#4c8fb0", bg2: "#18304a", sw1: "rgba(150,240,240,.45)", sw2: "rgba(255,190,230,.4)", ink: "#06282a", lines: ["calm and tidy", "ribbons tied, keep going"] },
  Togekiss:   { src: "togekiss", accent: "#8fc8ff", accent2: "#eaf5ff", bg1: "#5f86c2", bg2: "#1c2a4c", sw1: "rgba(255,255,255,.3)", sw2: "rgba(255,150,150,.35)", ink: "#071d3a", lines: ["easy glide", "cruising altitude"] },
  Dedenne:    { src: "dedenne", accent: "#ffb04f", accent2: "#fff0d8", bg1: "#c07a3a", bg2: "#2a2238", sw1: "rgba(255,200,110,.5)", sw2: "rgba(120,220,220,.4)", ink: "#2a1605", lines: ["little sparks", "charge the next one"] },
  Pikachu:    { src: "pikachu", accent: "#ffc22e", accent2: "#fff3cc", bg1: "#a8781c", bg2: "#2e2210", sw1: "rgba(255,194,46,.45)", sw2: "rgba(255,120,120,.3)", ink: "#2a1f02", lines: ["quick spark", "keep it zippy"] },
  Eevee:      { src: "eevee", accent: "#bfe3f0", accent2: "#eef8fb", bg1: "#6c7a80", bg2: "#1c2226", sw1: "rgba(232,232,220,.4)", sw2: "rgba(150,200,230,.35)", ink: "#0d2129", lines: ["little steps", "could be anything"] },
  Mimikyu:    { src: "mimikyu", accent: "#d9cfc4", accent2: "#f6f1ec", bg1: "#4c5a5a", bg2: "#141a1a", sw1: "rgba(204,194,186,.4)", sw2: "rgba(150,110,170,.35)", ink: "#1f1a14", lines: ["just a disguise", "peek, then work"] },
  Altaria:    { src: "altaria", accent: "#f6df82", accent2: "#fff8dc", bg1: "#6e86a8", bg2: "#1c2840", sw1: "rgba(241,223,144,.45)", sw2: "rgba(255,255,255,.35)", ink: "#2a2205", lines: ["humming along", "cloud cover on"] },
  Azumarill:  { src: "azumarill", accent: "#ffe14a", accent2: "#fff8cf", bg1: "#3f7fa0", bg2: "#10263a", sw1: "rgba(239,213,52,.45)", sw2: "rgba(120,200,255,.35)", ink: "#2a2402", lines: ["bubble focus", "float through it"] },
  Clefable:   { src: "clefable", accent: "#ffc4d0", accent2: "#fff0f3", bg1: "#6d6496", bg2: "#1c1834", sw1: "rgba(255,196,208,.4)", sw2: "rgba(94,174,117,.35)", ink: "#3a0c18", lines: ["moonlight study", "tiny steps"] },
  Mew:        { src: "mew", accent: "#9fe4f2", accent2: "#e6fafd", bg1: "#4b7f96", bg2: "#13283a", sw1: "rgba(178,233,244,.45)", sw2: "rgba(255,190,230,.35)", ink: "#052a33", lines: ["curious mode", "float a bit"] },
  Pachirisu:  { src: "pachirisu", accent: "#ff9fbf", accent2: "#ffe6ef", bg1: "#7a5f8a", bg2: "#211a2c", sw1: "rgba(213,175,203,.45)", sw2: "rgba(130,200,255,.35)", ink: "#3a0a1c", lines: ["tiny sparks", "nibble at it"] },
  Lapras:     { src: "lapras", accent: "#c4a6ff", accent2: "#f1eaff", bg1: "#5e5294", bg2: "#191530", sw1: "rgba(180,143,246,.5)", sw2: "rgba(245,224,210,.35)", ink: "#1d0c40", lines: ["smooth sailing", "steady crossing"] },
  Psyduck:    { src: "psyduck", accent: "#9eeaea", accent2: "#e6fbfb", bg1: "#3e7c86", bg2: "#10282c", sw1: "rgba(160,235,236,.45)", sw2: "rgba(255,220,120,.3)", ink: "#052a2a", lines: ["headache? push on", "think it through"] },
  Alcremie:   { src: "alcremie", accent: "#ffb3bd", accent2: "#fff0f2", bg1: "#8a6a7a", bg2: "#261c22", sw1: "rgba(190,112,119,.45)", sw2: "rgba(234,236,233,.35)", ink: "#3a0a12", lines: ["sweet and steady", "whip it up"] },
  // end of the session: Megas and Gigantamax forms
  "Mega Dragonite":   { src: "dragonite-mega", accent: "#9fdcff", accent2: "#e6f6ff", bg1: "#3b82c6", bg2: "#13264b", sw1: "rgba(255,255,255,.35)", sw2: "rgba(150,215,255,.45)", ink: "#06203a", lines: ["final stretch", "fly it home"] },
  "Mega Charizard X": { src: "charizard-megax", accent: "#ff5f7a", accent2: "#ffd9e0", bg1: "#6a6f86", bg2: "#1b1c26", sw1: "rgba(255,90,120,.5)", sw2: "rgba(170,130,255,.4)", ink: "#2a0610", lines: ["finish hot", "blue blaze finish"] },
  "Mega Rayquaza":    { src: "rayquaza-mega", accent: "#ffd84a", accent2: "#fff6c8", bg1: "#3a3a46", bg2: "#0e0e14", sw1: "rgba(255,215,70,.5)", sw2: "rgba(255,120,80,.35)", ink: "#2a2205", lines: ["sky high finish", "last orbit"] },
  "Mega Lucario":     { src: "lucario-mega", accent: "#ffcf3f", accent2: "#fff3c2", bg1: "#8a6a26", bg2: "#1e1a10", sw1: "rgba(255,210,70,.5)", sw2: "rgba(255,255,255,.3)", ink: "#2a1f05", lines: ["aura focus", "read the last one"] },
  "Mega Gengar":      { src: "gengar-mega", accent: "#c7b8ff", accent2: "#f0ebff", bg1: "#5a5a78", bg2: "#17162a", sw1: "rgba(200,185,255,.45)", sw2: "rgba(255,120,200,.35)", ink: "#160a33", lines: ["last laugh", "haunt the last one"] },
  "G-Max Charizard":   { src: "charizard-gmax", accent: "#ffbf2e", accent2: "#fff1cc", bg1: "#6e3a5a", bg2: "#1a0f1c", sw1: "rgba(250,186,36,.45)", sw2: "rgba(182,75,109,.45)", ink: "#2a1f02", lines: ["max finish", "wings of fire"] },
  "G-Max Gengar":      { src: "gengar-gmax", accent: "#ff7ad8", accent2: "#ffe5f6", bg1: "#5c2d55", bg2: "#12081a", sw1: "rgba(162,65,135,.55)", sw2: "rgba(189,138,160,.35)", ink: "#2a0624", lines: ["big grin finish", "swallow it whole"] },
  "G-Max Snorlax":     { src: "snorlax-gmax", accent: "#ff8a96", accent2: "#ffe3e6", bg1: "#5a3f5a", bg2: "#151017", sw1: "rgba(164,67,76,.5)", sw2: "rgba(152,81,141,.4)", ink: "#2a0710", lines: ["giant last push", "wake up, finish"] },
  "G-Max Pikachu":     { src: "pikachu-gmax", accent: "#ffa04a", accent2: "#fff0dc", bg1: "#8a4a20", bg2: "#22140a", sw1: "rgba(255,160,74,.5)", sw2: "rgba(243,204,214,.35)", ink: "#2a1302", lines: ["thunder finish", "max volt"] },
  "G-Max Lapras":      { src: "lapras-gmax", accent: "#e08fd0", accent2: "#fbe7f7", bg1: "#5a4a7a", bg2: "#161226", sw1: "rgba(182,89,151,.45)", sw2: "rgba(202,170,184,.35)", ink: "#2a0a26", lines: ["sail it home", "last wave"] },
  "G-Max Eevee":       { src: "eevee-gmax", accent: "#f2a9bc", accent2: "#fff0f4", bg1: "#74585e", bg2: "#1f1619", sw1: "rgba(227,157,175,.45)", sw2: "rgba(148,115,147,.4)", ink: "#3a0c18", lines: ["fluffy finish", "big cuddle end"] },
  "G-Max Centiskorch": { src: "centiskorch-gmax", accent: "#ffc23a", accent2: "#fff2d1", bg1: "#8a2034", bg2: "#22080d", sw1: "rgba(221,17,51,.5)", sw2: "rgba(243,180,21,.4)", ink: "#2a1d02", lines: ["burn through", "hot finish"] },
  "G-Max Duraludon":   { src: "duraludon-gmax", accent: "#e89aa8", accent2: "#fde9ed", bg1: "#5e4654", bg2: "#171116", sw1: "rgba(168,118,139,.45)", sw2: "rgba(175,71,77,.4)", ink: "#2a0a12", lines: ["tower finish", "build it up"] },
  "G-Max Alcremie":    { src: "alcremie-gmax", accent: "#f0a0dd", accent2: "#fde8f7", bg1: "#6e3e58", bg2: "#1c0f17", sw1: "rgba(175,105,161,.45)", sw2: "rgba(255,220,200,.3)", ink: "#2a0624", lines: ["sweet finish", "icing on top"] },
  "G-Max Corviknight": { src: "corviknight-gmax", accent: "#ffbd5c", accent2: "#fff1d6", bg1: "#6a3e40", bg2: "#1a0e10", sw1: "rgba(174,85,96,.45)", sw2: "rgba(242,179,87,.4)", ink: "#2a1a02", lines: ["final flight", "taxi home"] },
  "G-Max Machamp":     { src: "machamp-gmax", accent: "#ffa25c", accent2: "#ffeedd", bg1: "#5c4a2c", bg2: "#15110a", sw1: "rgba(207,93,55,.45)", sw2: "rgba(193,139,81,.4)", ink: "#2a1302", lines: ["four arm finish", "last reps"] },
  // breaks: sleepy, chill ones
  Rampardos:  { src: "rampardos", accent: "#ff8f7a", accent2: "#ffe0d4", ink: "#3a0e08", lines: ["rest that skull", "stand up, drink water", "eyes off the screen", "slow breath, stretch"] },
  Snorlax:    { src: "snorlax", accent: "#8fd18a", accent2: "#e4f7e1", ink: "#0c2a0a", lines: ["big lazy stretch", "snack and water"] },
  Komala:     { src: "komala", accent: "#ff9fb8", accent2: "#ffe4ec", ink: "#3a0a18", lines: ["log nap mode", "eyes closed, breathe"] },
  Slowpoke:   { src: "slowpoke", accent: "#e3a6ff", accent2: "#f6e6ff", ink: "#2a0a3a", lines: ["slow it down", "zone out a bit"] },
  Munchlax:   { src: "munchlax", accent: "#7fb2ff", accent2: "#e2edff", ink: "#081c3a", lines: ["grab a snack", "drink some water"] },
  Jigglypuff: { src: "jigglypuff", accent: "#ffa3d9", accent2: "#ffe6f5", ink: "#3a0a28", lines: ["sing it out", "walk around a bit"] },
  Musharna:   { src: "musharna", accent: "#b59cff", accent2: "#efe8ff", ink: "#1c0c40", lines: ["dream a little", "drift off a sec"] },
  Wooper:     { src: "wooper", accent: "#ffb8cc", accent2: "#ffeef3", ink: "#3a0a18", lines: ["blank stare break", "splash some water"] },
  Quagsire:   { src: "quagsire", accent: "#f0a8ee", accent2: "#fde9fc", ink: "#330a32", lines: ["no thoughts, nap", "slow float"] },
  Slowbro:    { src: "slowbro", accent: "#c9bbff", accent2: "#f2eeff", ink: "#1d0f40", lines: ["tail in the water", "zero rush"] },
  Spheal:     { src: "spheal", accent: "#ffd1e0", accent2: "#fff2f6", ink: "#3a0f1d", lines: ["roll around", "clap and stretch"] },
  Drifloon:   { src: "drifloon", accent: "#f5e870", accent2: "#fffbd6", ink: "#2a2602", lines: ["float away", "big breath in"] },
  Teddiursa:  { src: "teddiursa", accent: "#a8f08f", accent2: "#ecffe4", ink: "#0c2a05", lines: ["honey break", "stretch those paws"] },
  Chansey:    { src: "chansey", accent: "#d4e8b0", accent2: "#f5fbe9", ink: "#1d2a0a", lines: ["egg break", "drink some water"] },
  Swablu:     { src: "swablu", accent: "#f0e08e", accent2: "#fffadf", ink: "#2a2405", lines: ["cloud nap", "fluff and rest"] },
  Wobbuffet:  { src: "wobbuffet", accent: "#ff9fe3", accent2: "#ffeaf8", ink: "#3a0a30", lines: ["just wait", "shoulders down"] },
  Pyukumuku:  { src: "pyukumuku", accent: "#f2c75a", accent2: "#fff5d6", ink: "#2a2002", lines: ["beach chill", "toss it later"] },
  Bidoof:     { src: "bidoof", accent: "#e8bd5c", accent2: "#fff4d9", ink: "#2a1d02", lines: ["simple break", "chew on nothing"] },
};
// Who can appear in each part. A favourite shows up FAV_CHANCE of the time; the others take turns (see pick).
const POOLS = {
  start: { fav: "Magmortar", others: ["Infernape", "Blaziken", "Arcanine", "Typhlosion", "Cinderace", "Charizard", "Delphox", "Incineroar", "Emboar", "Skeledirge", "Ninetales", "Houndoom", "Volcarona", "Ceruledge", "Chandelure", "Rapidash", "Talonflame"] },
  mid:   { others: ["Goodra", "Ambipom", "Sylveon", "Togekiss", "Dedenne", "Pikachu", "Eevee", "Mimikyu", "Altaria", "Azumarill", "Clefable", "Mew", "Pachirisu", "Lapras", "Psyduck", "Alcremie"] },
  end:   { others: ["Mega Dragonite", "Mega Charizard X", "Mega Rayquaza", "Mega Lucario", "Mega Gengar", "G-Max Charizard", "G-Max Gengar", "G-Max Snorlax", "G-Max Pikachu", "G-Max Lapras", "G-Max Eevee", "G-Max Centiskorch", "G-Max Duraludon", "G-Max Alcremie", "G-Max Corviknight", "G-Max Machamp"] },
  rest:  { fav: "Rampardos", others: ["Snorlax", "Komala", "Slowpoke", "Munchlax", "Jigglypuff", "Musharna", "Wooper", "Quagsire", "Slowbro", "Spheal", "Drifloon", "Teddiursa", "Chansey", "Swablu", "Wobbuffet", "Pyukumuku", "Bidoof"] },
};
const FAV_CHANCE = 0.1;

// Sets: who shows up right now (menu bar > Pokemon). Favourites are always in. "weekly" walks through every pool in a
// shuffled order, WEEKLY_SIZE at a time, so each week brings a new cast and everyone comes back every few weeks.
// "all" is everyone; a list names who is in. Add your own sets in custom.js so pulling updates never conflicts.
const SETS = {
  "Weekly Mix": "weekly",
  "Everyone": "all",
  "Classic": ["Magmortar", "Infernape", "Blaziken", "Arcanine", "Typhlosion", "Cinderace", "Goodra", "Ambipom", "Sylveon", "Togekiss", "Dedenne", "Mega Dragonite", "Mega Charizard X", "Mega Rayquaza", "Mega Lucario", "Mega Gengar", "Rampardos", "Snorlax", "Komala", "Slowpoke", "Munchlax", "Jigglypuff"],
  "New Arrivals": ["Charizard", "Delphox", "Incineroar", "Emboar", "Skeledirge", "Ninetales", "Houndoom", "Volcarona", "Ceruledge", "Chandelure", "Rapidash", "Talonflame", "Pikachu", "Eevee", "Mimikyu", "Altaria", "Azumarill", "Clefable", "Mew", "Pachirisu", "Lapras", "Psyduck", "Alcremie", "G-Max Charizard", "G-Max Gengar", "G-Max Snorlax", "G-Max Pikachu", "G-Max Lapras", "G-Max Eevee", "G-Max Centiskorch", "G-Max Duraludon", "G-Max Alcremie", "G-Max Corviknight", "G-Max Machamp", "Musharna", "Wooper", "Quagsire", "Slowbro", "Spheal", "Drifloon", "Teddiursa", "Chansey", "Swablu", "Wobbuffet", "Pyukumuku", "Bidoof"],
};
const DEFAULT_SET = "Weekly Mix", WEEKLY_SIZE = 5;
const MATCH_CHANCE = 0.35;   // if Charizard, Pikachu, Eevee, Lapras or Alcremie showed up, the finale is its G-Max form this often

// Optional private additions in custom.js (never committed): window.CUSTOM = { mon: {...}, pools: { end: [...] }, sets: {...} }.
// A custom Pokemon can use file: "sprites-custom/name.png" instead of src.
(function merge(c) {
  if (!c) return;
  try {   // a mistake in custom.js is reported (test runs print it) but never stops the timer
    Object.assign(MON, c.mon || {});
    for (const [p, names] of Object.entries(c.pools || {})) if (POOLS[p]) for (const n of names) if (!POOLS[p].others.includes(n)) POOLS[p].others.push(n);
    Object.assign(SETS, c.sets || {});
  } catch (e) { try { webkit.messageHandlers.app.postMessage("error:custom.js: " + e.message); } catch (x) {} }
})(window.CUSTOM);

// ---------- state ----------
const saved = JSON.parse(localStorage.getItem(KEY) || "null");
const S = Object.assign({ phase: "focus", focusMin: 60, breakMin: 10, endAt: null, left: null, running: true, done: 0, days: {}, overMs: 0,
  set: DEFAULT_SET, calm: false, awayMin: 15 }, saved || {});
if (!S.days) S.days = {};
if (!SETS[S.set]) S.set = DEFAULT_SET;
if (!S.seed) S.seed = Math.random().toString(36).slice(2, 10);   // this install's own shuffle order for Weekly Mix
const $ = id => document.getElementById(id);
function native(msg) { try { webkit.messageHandlers.app.postMessage(msg); } catch (e) {} }   // no app around (a plain browser): skip
function pad(n) { return String(n).padStart(2, "0"); }
function dayKey(t) { const d = new Date(t - DAY_START_HOUR * 3600e3); return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()); }
function today() { const k = dayKey(Date.now()); S.days[k] = S.days[k] || { ms: 0, done: 0 }; return S.days[k]; }
function lenMs() { return (S.phase === "break" ? S.breakMin : S.focusMin) * 60000 / SPEED; }
function save() { localStorage.setItem(KEY, JSON.stringify(S)); }
function spriteURL(t) { return t.file || "sprites/" + t.src + ".gif"; }

// ---------- who shows up ----------
function weekIndex(t) {   // counts study weeks (Monday 4am to Monday 4am)
  const d = new Date(t - DAY_START_HOUR * 3600e3); d.setHours(12, 0, 0, 0); d.setDate(d.getDate() - (d.getDay() + 6) % 7);
  return Math.round(d.getTime() / (7 * 86400e3));
}
function rng(seed) {
  let h = 2166136261; for (const ch of String(seed)) h = Math.imul(h ^ ch.charCodeAt(0), 16777619);
  return () => { h = (h + 0x6D2B79F5) | 0; let t = Math.imul(h ^ (h >>> 15), 1 | h); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}
function shuffled(list, seed) { const r = rng(seed), a = list.slice(); for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; }
function active(p, setName = S.set) {   // a pool as the chosen set sees it; a set that leaves fewer than 3 falls back to the whole pool
  const pool = POOLS[p], all = pool.others.filter(n => MON[n]), set = SETS[setName] || SETS[DEFAULT_SET];
  let others = all;
  if (set === "weekly" && all.length > WEEKLY_SIZE) {
    const order = shuffled(all, S.seed + ":" + p), w = weekIndex(Date.now());
    others = []; for (let i = 0; i < WEEKLY_SIZE; i++) others.push(order[(w * WEEKLY_SIZE + i) % order.length]);
  } else if (Array.isArray(set)) { const f = all.filter(n => set.includes(n)); if (f.length >= 3) others = f; }
  return { fav: pool.fav && MON[pool.fav] ? pool.fav : null, others };
}
// Each part keeps a bag of who hasn't come up yet (saved, so it lasts across restarts and days): picks are random from
// the bag, so everyone comes up once before anyone comes up twice. S.last holds the previous session's picks, which
// never come up again right away, the favourite included.
function pick(p, avoid = []) {
  const pool = active(p), last = (S.last || {})[p] || [], bags = S.bags = S.bags || {};
  if (pool.fav && !avoid.includes(pool.fav) && !last.includes(pool.fav) && Math.random() < FAV_CHANCE) return pool.fav;
  let c = (bags[p] || []).filter(n => pool.others.includes(n) && !avoid.includes(n));
  if (!c.length) {   // a new round: everyone, minus who was just on screen
    bags[p] = pool.others.filter(n => !last.includes(n) && !avoid.includes(n));
    c = bags[p].slice();
    if (!c.length) c = pool.others.filter(n => !avoid.includes(n));
    if (!c.length) c = pool.others.length ? pool.others : [pool.fav || "Magmortar"];
  }
  const n = c[Math.floor(Math.random() * c.length)];
  bags[p] = (bags[p] || []).filter(x => x !== n);
  return n;
}
function putBack(p, n) { const b = (S.bags || {})[p]; if (b && n && !b.includes(n)) b.push(n); }   // picked but never shown
function finale(before) {   // the end slice, sometimes the G-Max form of someone who showed up earlier in the session
  const last = (S.last || {}).end || [], match = before.map(n => "G-Max " + n).filter(n => MON[n] && !last.includes(n));
  if (match.length && Math.random() < MATCH_CHANCE) {
    const m = match[Math.floor(Math.random() * match.length)];
    if (S.bags && S.bags.end) S.bags.end = S.bags.end.filter(x => x !== m);
    return m;
  }
  return pick("end");
}
// A focus session has five equal slices: start, three middle, end (the finale).
function newLineup() {
  const old = S.lineup || [];
  S.last = Object.assign(S.last || {}, { start: old.slice(0, 1), mid: old.slice(1, 4), end: old.slice(4, 5) });
  const start = pick("start"), mid = []; for (let i = 0; i < 3; i++) mid.push(pick("mid", mid));
  return [start, ...mid, finale([start, ...mid])];
}
let setsMemo = { key: "", list: [] };
function setsInfo() {   // [name, how many Pokemon] for the menu
  const key = S.seed + ":" + weekIndex(Date.now()) + ":" + Object.keys(SETS).join("|");
  if (setsMemo.key !== key) setsMemo = { key, list: Object.keys(SETS).map(s => {
    const n = new Set(); for (const p in POOLS) { const a = active(p, s); if (a.fav) n.add(a.fav); a.others.forEach(x => n.add(x)); } return [s, n.size]; }) };
  return setsMemo.list;
}
if (!S.lineup || S.lineup.length !== 5 || !S.lineup.every(n => MON[n])) S.lineup = newLineup();
if (!S.restMon || !MON[S.restMon]) S.restMon = pick("rest");

// ---------- focused time and the study log ----------
const counting = () => S.running && (S.phase === "focus" || S.phase === "over");
let lastTick = Date.now();
function credit(ms) {
  today().ms += ms;
  if (S.phase === "over") S.overMs += ms;
  if (!S.seg) S.seg = { start: Date.now() - ms / SPEED, ms: 0, kind: S.phase === "over" ? "overtime" : "focus", mon: S.lineup[0] };
  S.seg.ms += ms;
  if (S.seg.ms >= 15 * 60000) flushSeg();   // long stretches are logged in 15-minute pieces, so a crash loses at most 15 min of the log
}
function flushSeg(end = Date.now()) {
  const g = S.seg; S.seg = null;
  if (!g || g.ms < 1000) return;
  native("log:" + JSON.stringify({ day: dayKey(g.start), start: new Date(g.start).toISOString(), end: new Date(end).toISOString(), kind: g.kind, min: Math.round(g.ms / 600) / 100, session_length: S.focusMin }));
  save();   // right away, so a crash can't bring back a stretch that is already in the log
}
// A stretch left open by a crash or a force quit is logged as it was, ending where its counting stopped. A damaged one is
// dropped, so it can't stop the page from loading.
if (S.seg) {
  try { if (Number.isFinite(S.seg.start) && Number.isFinite(S.seg.ms)) flushSeg(S.seg.start + S.seg.ms / SPEED); }
  catch (e) { native("error:leftover stretch: " + e.message); }
  S.seg = null; save();
}

// ---------- phases ----------
let sparkleSoon = false, popFlame = false;
function startPhase(phase) {
  release(); S.away = null; S.ask = null;
  flushSeg();
  S.phase = phase; S.running = true; S.left = null; S.lineSeed = Math.floor(Math.random() * 1000);
  if (phase === "focus") S.lineup = newLineup();
  if (phase === "break") { S.last = Object.assign(S.last || {}, { rest: [S.restMon] }); S.restMon = pick("rest"); sparkleSoon = true; }
  if (phase === "over") { S.overMs = 0; S.endAt = null; } else S.endAt = Date.now() + lenMs();
  save(); paint(true);
}
function remaining() { return S.running ? Math.max(0, S.endAt - Date.now()) : S.left; }
function frac() { return S.phase === "over" ? 1 : Math.min(1, Math.max(0, 1 - remaining() / lenMs())); }
function slice() { return S.phase === "break" ? -1 : S.phase === "over" ? 4 : Math.min(4, Math.floor(frac() * 5)); }
let pinned = null;   // test only: mon=NAME shows that Pokemon
function who() { if (pinned) return pinned; return S.phase === "break" ? S.restMon : S.lineup[slice()]; }
function repickUnseen() {   // after a set change: the slices still to come follow the new set right away
  if (S.phase === "focus") {
    const now = slice();
    for (let i = Math.max(1, now + 1); i < 4; i++) { putBack("mid", S.lineup[i]); S.lineup[i] = pick("mid", S.lineup.slice(1, 4).filter((n, j) => j + 1 !== i)); }
    if (now < 4) { putBack("end", S.lineup[4]); S.lineup[4] = finale(S.lineup.slice(0, 4)); }
  }
  save();
}
let flash = null;   // a short message in the label, e.g. after picking a set
function chooseSet(name) {
  if (!SETS[name]) return;
  S.set = name; repickUnseen();
  const n = (setsInfo().find(x => x[0] === name) || [0, 0])[1];
  flash = { text: name + ": " + n + " Pokemon", until: Date.now() + 4000 }; paint();
}
function reshuffle() { S.seed = Math.random().toString(36).slice(2, 10); repickUnseen(); flash = { text: "New mix for this week", until: Date.now() + 4000 }; paint(); }

// ---------- scenery ----------
// Break skies by time of day: gradient stops at 0, 45, 72, 86 and 100%, hills far to near, sun or moon. The band where the
// label sits (around 70%) stays dark so light text reads on every sky.
const SCENES = {
  morning: { sky: ["#2a2f5c", "#48467a", "#6e4f74", "#c98a8a", "#eeb08e"], hills: ["#5e4a6a", "#3e3252", "#2a2240"], sun: "#ffb36b", cloud: "#f6c3b5" },
  day:     { sky: ["#1f3f70", "#2c5590", "#3a6298", "#7fa8d0", "#a9c9e6"], hills: ["#3c6e58", "#2b5444", "#1d3c31"], sun: "#ffe9a8", cloud: "#eef6ff" },
  evening: { sky: ["#232a45", "#3e3a5c", "#6e4c68", "#e08a76", "#f2b48c"], hills: ["#5a4560", "#3a2f45", "#26203a"], sun: "#ff6b5a", cloud: "#f6c3b5" },
  night:   { sky: ["#0b1030", "#141a40", "#1d2350", "#2a2e5e", "#3a3a6a"], hills: ["#2a2a4a", "#1c1c36", "#121226"], sun: "#f4f0d8", cloud: "#8a8fb8" },
};
const SKY_STOPS = [0, 45, 72, 86, 100];
const forced = { tod: null, season: null };   // test only: scene=, season=
function tod() { if (forced.tod) return forced.tod; const h = new Date().getHours(); return h < 5 || h >= 21 ? "night" : h < 11 ? "morning" : h < 17 ? "day" : "evening"; }
function season() { if (forced.season) return forced.season; const m = new Date().getMonth(); return m === 11 || m < 2 ? "winter" : m < 5 ? "spring" : m < 8 ? "summer" : "fall"; }
let sceneShown = "";
function scenery() {
  const t = tod(), se = season(), h = new Date().getHours(), B = document.body.classList;
  if (sceneShown !== t + se) {
    for (const k of Object.keys(SCENES)) B.toggle("tod-" + k, k === t);
    for (const k of ["winter", "spring", "summer", "fall"]) B.toggle("season-" + k, k === se);
    const sc = SCENES[t], r = document.documentElement.style;
    sc.sky.forEach((c, i) => r.setProperty("--s" + i, c)); sc.hills.forEach((c, i) => r.setProperty("--h" + i, c));
    r.setProperty("--sun", sc.sun); r.setProperty("--cloud", sc.cloud);
    sceneShown = t + se;
  }
  B.toggle("late", !forced.tod && (h >= 22 || h < 5));   // a gentle dim late at night
}
function sparkle() {
  if (S.calm) return;
  const sp = $("spark"); sp.className = Math.random() < 1 / 8 ? "shiny" : ""; void sp.offsetWidth; sp.classList.add("go");
}
const vis = { hidden: false, asleep: false };   // hidden widget or sleeping displays: stop drawing, keep counting
function still() { document.body.classList.toggle("still", vis.hidden || vis.asleep); }

// ---------- drawing ----------
const C = 2 * Math.PI * 56; $("arc").style.strokeDasharray = C;
const PAUSE = '<path d="M3 2h3.5v12H3zM9.5 2H13v12H9.5z"/>', PLAY = '<path d="M4 2l10 6-10 6z"/>';
function fmt(ms) { const s = Math.ceil(ms * SPEED / 1000), m = Math.floor(s / 60); return pad(m) + ":" + pad(s % 60); }
function fmtUp(ms) { const s = Math.floor(ms / 1000), m = Math.floor(s / 60); return "+" + pad(m) + ":" + pad(s % 60); }
function short(ms) { const m = Math.floor(ms / 60000); return m < 60 ? m + "m" : Math.floor(m / 60) + "h" + pad(m % 60); }
function dur(ms) { const m = Math.floor(ms / 60000); return m < 60 ? m + "m" : Math.floor(m / 60) + "h " + pad(m % 60) + "m"; }
let shown = null;
function theme(t) { const r = document.documentElement.style; for (const k of ["accent", "accent2", "bg1", "bg2", "sw1", "sw2", "ink"]) if (t[k]) r.setProperty("--" + k, t[k]); }
function fitSprite() {   // small sprites get scaled up (up to 1.6x), big ones down, so every Pokemon reads at the same size
  const img = $("mon"), w = img.naturalWidth, h = img.naturalHeight; if (!w || !h) return;
  const k = Math.min(112 / w, 98 / h, 1.6); img.style.width = Math.round(w * k) + "px"; img.style.height = Math.round(h * k) + "px";
}
$("mon").onload = fitSprite;
$("mon").onerror = () => { const img = $("mon"); if (img.dataset.fell) return; img.dataset.fell = "1"; img.src = "sprites/magmortar.gif"; };   // one fallback, never a loop
function lineFor(name, t) {   // one line per slice
  const L = t.lines && t.lines.length ? t.lines : ["let's go"];
  let h = S.lineSeed || 0; for (const ch of name) h += ch.charCodeAt(0); return L[h % L.length];
}
const FL = '<svg viewBox="0 0 10 13"><path d="M5 0 C9 4 10 8 8 11 C7 12.5 3 12.5 2 11 C0 8 2 6 3 3 C4 6 5 6 5 0Z" fill="currentColor"/></svg>';
function paint(pop) {
  const ph = S.phase, name = who(), t = MON[name] || MON.Magmortar, B = document.body.classList;
  B.toggle("break", ph === "break"); B.toggle("paused", !S.running); B.toggle("calm", !!S.calm);
  B.toggle("ask", askOpen()); if (askOpen()) { $("ask").textContent = "still studying? count " + short(S.ask.wall * SPEED); $("ask").title = "You were away " + dur(S.ask.wall * SPEED) + ". Click to count it as focus."; }
  scenery();
  if (shown !== name) {
    theme(t); const img = $("mon"); delete img.dataset.fell; img.src = spriteURL(t);
    img.classList.remove("swap"); void img.offsetWidth; img.classList.add("swap");
    if (shown !== null && (sparkleSoon || (ph === "focus" && slice() === 4 && !pinned))) sparkle();   // the finale arrives, or a break starts
    sparkleSoon = false; shown = name;
  }
  $("phaseName").textContent = S.away ? "AWAY" : ph === "break" ? "BREAK" : ph === "over" ? "EXTRA" : "FOCUS";
  $("playIcon").innerHTML = S.running ? PAUSE : PLAY;
  $("fmins").textContent = S.focusMin + "m";
  $("b5").classList.toggle("on", S.breakMin === 5); $("b10").classList.toggle("on", S.breakMin === 10);
  $("label").textContent = flash && Date.now() < flash.until ? flash.text : !S.running ? (S.away ? "Paused while you were away" : "Paused") : ph === "over" ? name + ": extra focus" : name + ": " + lineFor(name, t);
  $("keep").title = "Keep going: extra focus counts like focus";
  const d = today().done;
  $("flames").innerHTML = d <= 5 ? FL.repeat(d) : FL + "<b>" + d + "</b>";   // up to 5 flames, then one flame and the count
  if (popFlame && d > 0) { const f = $("flames").querySelectorAll("svg"); f[d <= 5 ? f.length - 1 : 0].classList.add("new"); }
  popFlame = false;
  document.documentElement.style.setProperty("--bp", ph === "break" ? frac().toFixed(3) : "0");   // the sun or moon sinks over the break
  if (pop) { $("card").classList.remove("pop"); void $("card").offsetWidth; $("card").classList.add("pop"); }
}
function drawHist() {
  const keys = []; for (let i = 0; i < 7; i++) keys.push(dayKey(Date.now() - i * 86400e3));
  const max = Math.max(3600e3, ...keys.map(k => (S.days[k] || {}).ms || 0));
  let week = 0, html = "<h4>LAST 7 DAYS</h4>";
  for (const k of keys) {
    const v = S.days[k] || { ms: 0, done: 0 }; week += v.ms;
    const [y, m, dd] = k.split("-").map(Number), dt = new Date(y, m - 1, dd);
    const lab = k === keys[0] ? "Today" : dt.toLocaleDateString("en-US", { weekday: "short" }) + " " + dt.getDate();
    html += '<div class="d"><span>' + lab + '</span><div class="bar"><i style="width:' + Math.round(100 * v.ms / max) + '%"></i></div><span>' + (v.ms ? short(v.ms) : "-") + (v.estimate ? "*" : "") + "</span></div>";
  }
  html += '<div class="tot"><span>7 days</span><span>' + short(week) + "</span></div>";
  html += '<div class="hint">' + (keys.some(k => (S.days[k] || {}).estimate) ? "* estimate. " : "") + "Click anywhere to close</div>";
  $("hist").innerHTML = html;
}
// ---------- away detection ----------
// With it on (S.awayMin > 0), focus time stops counting once the Mac has had no keyboard, mouse or trackpad input for
// S.awayMin minutes (the app reports the idle time every 5 s; a video keeping the display awake counts as being there).
// After AWAY_GRACE seconds without input, time is held back: it counts if you're back before S.awayMin. Past it, the
// timer pauses where you left. Touching the Mac resumes it, and the time away can still be counted with one click,
// (say you were reading on paper): the offer floats on the widget for ASK_FOR and stays in the menu until the phase ends.
const AWAY_GRACE = 60, ASK_FOR = 10 * 60000, ASK_MAX = 2 * 3600e3;
let idleSec = null, held = 0, heldWall = 0;
function release() { if (held) credit(held); held = heldWall = 0; }
function goAway() {
  const wall = heldWall; held = heldWall = 0;
  flushSeg(Date.now() - wall);   // the stretch ended when you left
  if (S.phase !== "over") S.left = Math.min(lenMs(), remaining() + wall);   // the countdown goes back to that moment
  S.running = false; S.away = { since: Date.now() - wall, kind: S.phase === "over" ? "overtime" : "focus" };
  save(); paint();
}
function comeBack() {
  const a = S.away; S.away = null; if (!a) return;
  if (S.phase !== "over") { S.endAt = Date.now() + (S.left == null ? lenMs() : S.left); S.left = null; }
  S.running = true;
  const wall = Date.now() - a.since;
  S.ask = wall >= 60000 && wall <= ASK_MAX ? { since: a.since, wall, kind: a.kind, until: Date.now() + ASK_FOR } : null;
  save(); paint();
}
const askOpen = () => !!S.ask && Date.now() < S.ask.until;
function countAway() {   // logged as its own stretch, like any other focus
  const a = S.ask; S.ask = null; if (!a) return;
  const ms = a.wall * SPEED, k = dayKey(a.since);
  S.days[k] = S.days[k] || { ms: 0, done: 0 }; S.days[k].ms += ms;
  native("log:" + JSON.stringify({ day: k, start: new Date(a.since).toISOString(), end: new Date(a.since + a.wall).toISOString(), kind: a.kind, min: Math.round(ms / 600) / 100, session_length: S.focusMin }));
  // it was focus, so the session moves on by that much (ending now at the latest, with the usual chime)
  if (S.phase === "over") S.overMs += ms;
  else if (S.phase === "focus") { if (S.running) S.endAt = Math.max(Date.now(), S.endAt - a.wall); else S.left = Math.max(1000, S.left - a.wall); }
  flash = { text: "Counted " + short(ms) + " as focus", until: Date.now() + 3000 };
  save(); paint();
}
function setAway(min) { S.awayMin = Math.max(0, Math.min(120, Math.round(min))); if (!S.awayMin) { release(); if (S.away) comeBack(); } save(); paint(); }

let lastStatus = "", wasFlash = false, askShown = false;
function tick() {
  const now = Date.now(), dt = now - lastTick, before = lastTick; lastTick = now;
  if (counting() && dt > 0 && dt < 5 * 60000) {   // a gap over 5 min means the Mac was asleep: not counted (waking also resets the clock)
    if (S.awayMin > 0 && idleSec !== null && idleSec >= AWAY_GRACE) { held += dt * SPEED; heldWall += dt; if (idleSec >= S.awayMin * 60) goAway(); }
    else { release(); credit(dt * SPEED); }
  }
  else if (dt >= 5 * 60000) flushSeg(before);   // and the open stretch ended when counting stopped, so the log never spans the sleep
  if (S.phase === "over") { $("time").textContent = fmtUp(S.overMs); $("arc").style.strokeDashoffset = 0; }
  else {
    const left = remaining();
    $("time").textContent = fmt(left);
    $("arc").style.strokeDashoffset = C * (1 - frac());
    if (S.running && left <= 0) {
      // it ended while the Mac slept or the app was closed: nobody saw it, so start a fresh focus (no session counted, no chime)
      if (now - S.endAt > 5 * 60000) startPhase("focus");
      else if (S.phase === "focus") { today().done += 1; popFlame = true; native("chime-focus-done"); startPhase("break"); }
      else { native("chime-break-done"); startPhase("focus"); }
    } else if (who() !== shown) paint();
  }
  if (askOpen() !== askShown) { askShown = askOpen(); paint(); }   // the offer leaves the widget (the menu keeps it)
  document.body.classList.toggle("lastmin", S.phase === "focus" && S.running && remaining() * SPEED < 60000);   // the ring brightens a step
  const flashing = !!flash && now < flash.until; if (wasFlash && !flashing) paint(); wasFlash = flashing;
  $("today").textContent = short(today().ms);
  const st = JSON.stringify({ phase: S.phase, running: S.running, time: $("time").textContent, today: dur(today().ms), done: today().done,
    set: S.set, weekly: SETS[S.set] === "weekly", calm: !!S.calm, sets: setsInfo(), focusMin: S.focusMin, breakMin: S.breakMin,
    awayMin: S.awayMin, awaySince: S.away ? S.away.since : 0, askMin: S.ask ? Math.max(1, Math.floor(S.ask.wall * SPEED / 60000)) : 0 });
  if (st !== lastStatus) { lastStatus = st; native("status:" + st); }
}

// ---------- self-test (test mode: STUDY_TIMER_TEST_CMDS="2:check") ----------
function rgbOf(c) {
  const m = c.match(/^#([0-9a-f]{6})$/i); if (m) return [0, 2, 4].map(i => parseInt(m[1].slice(i, i + 2), 16) / 255).concat(1);
  const r = c.match(/rgba?\(([^)]+)\)/); if (r) { const v = r[1].split(",").map(Number); return [v[0] / 255, v[1] / 255, v[2] / 255, v[3] == null ? 1 : v[3]]; }
  return [0, 0, 0, 1];
}
const mixC = (a, b, t) => [0, 1, 2].map(i => a[i] * (1 - t) + b[i] * t);
const screenC = (b, s, a) => [0, 1, 2].map(i => b[i] + a * s[i] * (1 - b[i]));
function lum(c) { return c.slice(0, 3).map(v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)).reduce((s, v, i) => s + v * [0.2126, 0.7152, 0.0722][i], 0); }
function ratio(a, b) { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); }
function skyAt(stops, f) { const p = f * 100; for (let i = 1; i < SKY_STOPS.length; i++) if (p <= SKY_STOPS[i]) return mixC(rgbOf(stops[i - 1]), rgbOf(stops[i]), (p - SKY_STOPS[i - 1]) / (SKY_STOPS[i] - SKY_STOPS[i - 1])); return rgbOf(stops[stops.length - 1]); }
async function selfTest() {
  let n = 0; const bad = m => { n++; native("check:" + m); };
  try { await document.fonts.ready; } catch (e) {}
  await Promise.all(Object.entries(MON).map(([name, t]) => new Promise(done => {
    const im = new Image(); im.onload = done; im.onerror = () => { bad("missing sprite for " + name + ": " + spriteURL(t) + " (run ./setup.sh)"); done(); }; im.src = spriteURL(t); })));
  const pooled = new Set();
  for (const [p, pool] of Object.entries(POOLS)) for (const x of [pool.fav, ...pool.others].filter(Boolean)) { pooled.add(x); if (!MON[x]) bad("POOLS." + p + " names an unknown Pokemon: " + x); }
  for (const name of Object.keys(MON)) if (!pooled.has(name)) bad(name + " is in MON but in no pool");
  for (const [s, v] of Object.entries(SETS)) if (Array.isArray(v)) for (const x of v) if (!MON[x]) bad('set "' + s + '" names an unknown Pokemon: ' + x);
  for (const s of Object.keys(SETS)) for (const p of Object.keys(POOLS)) { const a = active(p, s); if (a.others.length < (p === "mid" ? 3 : 1)) bad('set "' + s + '" leaves ' + p + " with " + a.others.length); }
  // a list set that names fewer than 3 in a part uses everyone there (by design): say so, it is not a problem
  for (const [s, v] of Object.entries(SETS)) if (Array.isArray(v)) for (const [p, pool] of Object.entries(POOLS)) {
    const named = pool.others.filter(n => MON[n] && v.includes(n)).length;
    if (named < 3) native("check:note: set \"" + s + "\" names " + named + " in " + p + ", so that part uses everyone");
  }
  for (const [name, t] of Object.entries(MON)) if (!Array.isArray(t.lines) || !t.lines.length) bad(name + " has no lines");
  // readability, measured where the text sits: the label and the top row over the card gradient (plus a swirl passing behind),
  // break labels over every sky. All text here is under 14px, so 4.5:1 on the gradient; at a swirl's brightest moment at least
  // 2.5:1 (the text carries a tight dark outline for those moments).
  const card = $("card").getBoundingClientRect(), lab = $("label").getBoundingClientRect(), top = document.querySelector(".top").getBoundingClientRect();
  const gradAt = (t, y) => { const cy = card.height * 0.25, d = Math.min(1, Math.abs(y - card.top - cy) / (card.height * 0.9)); return mixC(rgbOf(t.bg1), rgbOf(t.bg2), d); };
  const labelY = lab.top + lab.height / 2, topY = top.top + top.height / 2, white = [1, 1, 1];
  for (const [name, t] of Object.entries(MON)) {
    if (!t.accent || !t.accent2 || !t.ink) { bad(name + " is missing accent, accent2 or ink"); continue; }
    if (ratio(rgbOf(t.ink), rgbOf(t.accent)) < 4.5) bad(name + ": play icon (ink on accent) " + ratio(rgbOf(t.ink), rgbOf(t.accent)).toFixed(1) + ":1, needs 4.5");
    if (t.bg1 && t.bg2) {
      const sws = [t.sw1, t.sw2].filter(Boolean).map(rgbOf);
      for (const [what, y, color, shade] of [["label", labelY, rgbOf(t.accent2), 0], ["top row", topY, mixC(white, rgbOf(t.accent2), 0.75), 0.3]]) {
        const under = c => mixC(c, rgbOf(t.bg2), shade);   // the top row has a faint shade of bg2 behind it
        const bg = gradAt(t, y), flat = ratio(color, under(bg));
        const swirl = Math.min(...sws.map(s => ratio(color, under(screenC(bg, s, s[3] * 0.85)))), flat);
        if (flat < 4.5) bad(name + ": " + what + " " + flat.toFixed(1) + ":1 on its background, needs 4.5");
        else if (swirl < 2.5) bad(name + ": " + what + " drops to " + swirl.toFixed(1) + ":1 when a swirl passes, needs 2.5");
      }
    }
  }
  const lf = (labelY - card.top) / card.height;
  for (const name of [POOLS.rest.fav, ...POOLS.rest.others].filter(x => MON[x])) for (const [sc, v] of Object.entries(SCENES)) {
    const r = ratio(rgbOf(MON[name].accent2), skyAt(v.sky, lf)); if (r < 4.5) bad(name + ": break label on the " + sc + " sky " + r.toFixed(1) + ":1, needs 4.5");
  }
  const el = $("label"), keep = el.textContent, fits = s => { el.textContent = s; return el.scrollWidth <= el.clientWidth; };
  for (const [name, t] of Object.entries(MON)) for (const line of t.lines || []) if (!fits(name + ": " + line)) bad('label cut off: "' + name + ": " + line + '"');
  for (const name of POOLS.end.others) if (MON[name] && !fits(name + ": extra focus")) bad('label cut off: "' + name + ': extra focus"');
  for (const [s, c] of setsInfo()) if (!fits(s + ": " + c + " Pokemon")) bad('label cut off: "' + s + ": " + c + ' Pokemon"');
  el.textContent = keep;
  native("check:" + Object.keys(MON).length + " Pokemon, " + Object.keys(SETS).length + " sets, " + n + " problems");
  native("check-done:" + n);
}

// ---------- controls ----------
function togglePlay() {
  if (S.away) { comeBack(); return; }
  if (S.running) { release(); if (S.phase !== "over") S.left = remaining(); S.running = false; flushSeg(); }
  else { if (S.phase !== "over") { S.endAt = Date.now() + S.left; S.left = null; } S.running = true; }
  save(); paint();
}
function skip() { startPhase(S.phase === "focus" ? "break" : S.phase === "over" ? "break" : "focus"); }
function setFocus(m) {
  m = Math.max(15, Math.min(120, m)); const d = (m - S.focusMin) * 60000 / SPEED; S.focusMin = m;
  if (S.phase === "focus") { if (S.running) S.endAt = Math.max(Date.now() + 1000, S.endAt + d); else S.left = Math.max(1000, S.left + d); }
  save(); paint(); tick();
}
$("play").onclick = togglePlay;
$("skip").onclick = skip;
$("reset").onclick = () => startPhase(S.phase === "over" ? "break" : S.phase);
$("keep").onclick = () => startPhase("over");
$("ask").onclick = countAway;
$("fminus").onclick = () => setFocus(S.focusMin - 5);
$("fplus").onclick = () => setFocus(S.focusMin + 5);
$("b5").onclick = () => { S.breakMin = 5; save(); paint(); };
$("b10").onclick = () => { S.breakMin = 10; save(); paint(); };
$("quit").onclick = () => { save(); native("hide"); };
$("today").onclick = e => { e.stopPropagation(); drawHist(); document.body.classList.add("showhist"); };
$("hist").onclick = () => document.body.classList.remove("showhist");
// Called from the app (menu bar, window events) and from test runs. "name=value" commands carry a value.
window.cmd = c => {
  const i = c.indexOf("="), k = i < 0 ? c : c.slice(0, i), v = i < 0 ? "" : c.slice(i + 1);
  switch (k) {
    case "play": togglePlay(); break;
    case "skip": skip(); break;
    case "keep": startPhase("over"); break;
    case "flush": release(); flushSeg(); save(); break;
    case "newfocus": startPhase("focus"); break;
    case "break": startPhase("break"); break;
    case "idle": idleSec = Number(v); if (S.away && idleSec < AWAY_GRACE) comeBack(); break;
    case "away": setAway(Number(v)); break;
    case "countaway": countAway(); break;
    case "wake": flushSeg(lastTick); lastTick = Date.now(); break;   // the stretch ended when the Mac went to sleep
    case "hist": $("today").click(); break;
    case "done": today().done += 1; popFlame = true; paint(); break;
    case "set": chooseSet(v); break;
    case "shuffle": reshuffle(); break;
    case "calm": S.calm = !S.calm; save(); paint(); break;
    case "hidden": vis.hidden = v === "1"; still(); break;
    case "asleep": vis.asleep = v === "1"; still(); break;
    case "tips": document.body.classList.toggle("tips", v === "1"); break;
    case "focus": if (Number(v) > 0) setFocus(Number(v)); break;
    case "breakmin": if (v === "5" || v === "10") { S.breakMin = Number(v); save(); paint(); } break;
    case "mon": pinned = MON[v] ? v : null; paint(true); break;            // test helpers from here down
    case "scene": forced.tod = SCENES[v] ? v : null; sceneShown = ""; paint(); break;
    case "season": forced.season = v || null; sceneShown = ""; paint(); break;
    case "check": selfTest().catch(e => { native("check:the self-test crashed: " + e.message); native("check-done:1"); }); break;
    case "reset": if (TEST) { localStorage.removeItem(KEY); location.reload(); } break;
  }
};
for (let i = 0; i < 16; i++) { const st = document.createElement("i"); st.style.left = (Math.random() * 100) + "%"; st.style.top = (Math.random() * 45) + "%";
  st.style.animationDuration = (5 + Math.random() * 4) + "s"; st.style.animationDelay = (Math.random() * 6) + "s"; $("stars").appendChild(st); }
for (let i = 0; i < 8; i++) { const p = document.createElement("i"); p.style.left = (4 + Math.random() * 92) + "%";
  p.style.animationDuration = (12 + Math.random() * 6) + "s"; p.style.animationDelay = (-Math.random() * 18) + "s"; $("season").appendChild(p); }
for (let i = 0; i < 6; i++) { const s = document.createElement("i"), a = i / 6 * 2 * Math.PI + 0.4, r = 26 + (i % 2) * 12;
  s.style.setProperty("--x", Math.round(Math.cos(a) * r) + "px"); s.style.setProperty("--y", Math.round(Math.sin(a) * r * 0.8) + "px"); s.style.animationDelay = (i * 40) + "ms"; $("spark").appendChild(s); }
if (!S.endAt && S.left == null && S.phase !== "over") startPhase("focus");   // first launch: start a session (last, once everything above exists)
save(); paint(); tick(); setInterval(tick, 250); setInterval(() => paint(), 15000); setInterval(save, 5000);
