-- Conversion des formats musicaux : détection et neutralisation du code.
T = pkg._internals

before_each ->
  reset!

describe "formatFromPath", ->
  it "reconnaît chaque extension", ->
    expected =
      ["a.abc"]: "abc"
      ["a.mei"]: "mei"
      ["a.mid"]: "midi"
      ["a.midi"]: "midi"
      ["a.mscx"]: "mscx"
      ["a.mscz"]: "mscz"
      ["a.musicxml"]: "musicxml"
      ["a.xml"]: "musicxml"
      ["a.mxl"]: "mxl"
      ["a.ly"]: "ly"
    for path, format in pairs expected
      assert.equal format, T.formatFromPath(path), path

  it "ignore la casse de l'extension", ->
    assert.equal "abc", T.formatFromPath "a.ABC"
    assert.equal "musicxml", T.formatFromPath "a.MusicXML"

  it "accepte un chemin avec répertoires", ->
    assert.equal "abc", T.formatFromPath "dir/sub/file.abc"

  it "renvoie nil pour une extension inconnue ou absente", ->
    assert.is_nil T.formatFromPath "noext"
    assert.is_nil T.formatFromPath "a.tar.gz"
    assert.is_nil T.formatFromPath "a."

describe "commentOutBlocks", ->
  it "commente un bloc équilibré en gardant les lignes", ->
    code = "\\paper {\n  width = 1\n}\nafter"
    assert.equal "% \\paper {\n%   width = 1\n% }\nafter", T.commentOutBlocks code, "\\paper%s*{"

  it "commente un bloc imbriqué", ->
    assert.equal "% a {b {c} d} e", T.commentOutBlocks "a {b {c} d} e", "a%s*{"

  it "commente plusieurs blocs", ->
    code = "\\paper {a} mid \\paper {b} end"
    assert.equal "% \\paper {a} mid % \\paper {b} end", T.commentOutBlocks code, "\\paper%s*{"

  it "laisse le code intact sans correspondance", ->
    assert.equal "rien", T.commentOutBlocks "rien", "\\paper%s*{"

  it "laisse un bloc non fermé intact", ->
    assert.equal "\\paper {", T.commentOutBlocks "\\paper {", "\\paper%s*{"

describe "filterNameAssignment", ->
  keepAll = -> true
  keepNone = -> false

  it "garde l'affectation quand keep est vrai", ->
    assert.equal 'instrumentName = "Violon"', T.filterNameAssignment 'instrumentName = "Violon"', "instrumentName", keepAll

  it "supprime l'affectation quand keep est faux", ->
    assert.equal "", T.filterNameAssignment 'instrumentName = "Violon"', "instrumentName", keepNone

  it "accepte des espaces autour du =", ->
    assert.equal "", T.filterNameAssignment 'instrumentName   =  "Violon"', "instrumentName", keepNone
    assert.equal 'instrumentName   =  "Violon"', T.filterNameAssignment 'instrumentName   =  "Violon"', "instrumentName", keepAll

  it "ne touche pas les autres clés", ->
    code = 'instrumentName = "A" shortInstrumentName = "B"'
    assert.equal ' shortInstrumentName = "B"', T.filterNameAssignment code, "instrumentName", keepNone

  it "passe chaque nom à keep", ->
    seen = {}
    keep = (name) ->
      seen[#seen + 1] = name
      name == "B"
    code = 'instrumentName = "A" instrumentName = "B"'
    assert.equal ' instrumentName = "B"', T.filterNameAssignment code, "instrumentName", keep
    assert.same { "A", "B" }, seen

describe "neutralizeConvertedCode", ->
  code = table.concat {
    "\\paper {"
    "  indent = 0"
    "}"
    "#(set-global-staff-size 18.5)"
    '\\header { title = "T" }'
    "\\time 4/4"
    'instrumentName = "Violon"'
    'shortInstrumentName = "Vln"'
  }, "\n"

  it "commente le papier, retire la taille de portée et filtre les noms", ->
    out = T.neutralizeConvertedCode code, { insert: "systems" }, "source avec Violon"
    assert.equal "% \\paper {\n%   indent = 0\n% }", out\match("^[^\n]*\n[^\n]*\n[^\n]*")
    assert.is_nil out\find("#(set-global-staff-size", 1, true)
    assert.is_truthy out\find('\\header { title = "T" }', 1, true)
    assert.is_truthy out\find("\\time 4/4", 1, true)
    assert.is_truthy out\find('instrumentName = "Violon"', 1, true)
    assert.is_nil out\find("shortInstrumentName", 1, true)

  it "en inline, retire en-tête, mesure et noms d'instruments", ->
    out = T.neutralizeConvertedCode code, { insert: "inline" }, "source avec Violon et Vln"
    assert.is_truthy out\find("% \\header { title = \"T\" }", 1, true)
    assert.is_nil out\find("\\time", 1, true)
    assert.is_nil out\find("instrumentName", 1, true)
    assert.is_nil out\find("shortInstrumentName", 1, true)

  it "en inline, commente aussi le papier", ->
    out = T.neutralizeConvertedCode "\\paper { x }", { insert: "inline" }, ""
    assert.equal "% \\paper { x }", out

  it "garde un nom d'instrument seulement s'il apparaît dans la source", ->
    out = T.neutralizeConvertedCode 'instrumentName = "Voix 1"', { insert: "systems" }, "autre chose"
    assert.is_nil out\find("instrumentName", 1, true)
    out = T.neutralizeConvertedCode 'instrumentName = "Voix 1"', { insert: "systems" }, "Voix 1"
    assert.is_truthy out\find('instrumentName = "Voix 1"', 1, true)

  it "supprime un nom vide même présent dans la source", ->
    out = T.neutralizeConvertedCode 'instrumentName = ""', { insert: "systems" }, 'instrumentName = ""'
    assert.is_nil out\find("instrumentName", 1, true)

  it "retire toutes les tailles de portée, entières ou décimales", ->
    out = T.neutralizeConvertedCode "#(set-global-staff-size 20) #(set-global-staff-size 16.5)", { insert: "systems" }, ""
    assert.equal " ", out
