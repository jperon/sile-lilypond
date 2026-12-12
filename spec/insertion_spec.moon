-- Insertion des images : typesetter et outputter doublés, tout est enregistré.
T = pkg._internals

before_each ->
  reset!

names = (list) ->
  table.concat [entry.name for entry in *list], ","

typesetterNames = -> names typesetterCalls
callNames = -> names calls

describe "imageDimensions", ->
  it "renvoie les dimensions fournies par l'outputter", ->
    imageSize.width = 100
    imageSize.height = 50
    width, height = T.imageDimensions "a.pdf"
    assert.equal 100, width
    assert.equal 50, height

  it "renvoie nil sans dimension", ->
    assert.is_nil T.imageDimensions "a.pdf"

  it "renvoie nil si l'outputter échoue", ->
    SILE.outputter.getImageSize = -> error "pas d'image"
    assert.is_nil T.imageDimensions "a.pdf"

describe "fittedWidth", ->
  it "renvoie la largeur maximale sans dimension connue", ->
    assert.equal 400, T.fittedWidth "a.pdf", 400

  it "garde la largeur si elle tient", ->
    imageSize.width = 50
    imageSize.height = 10
    assert.equal 50, T.fittedWidth "a.pdf", 100
    assert.equal 50, T.fittedWidth "a.pdf", 100, 100

  it "réduit à la largeur maximale", ->
    imageSize.width = 100
    imageSize.height = 10
    assert.equal 50, T.fittedWidth "a.pdf", 50

  it "réduit à la hauteur maximale", ->
    imageSize.width = 100
    imageSize.height = 100
    assert.equal 50, T.fittedWidth "a.pdf", 400, 50
    assert.equal 50, T.fittedWidth "a.pdf", 50, 50

  it "applique le facteur le plus contraignant", ->
    imageSize.width = 100
    imageSize.height = 200
    assert.equal 25, T.fittedWidth "a.pdf", 400, 50

describe "insertImages : inline", ->
  opts =
    insert: "inline"
    linewidth: 400
    hpadding: 5
    valign: "center"
    voffset: 0

  it "insère la première image, centrée, avec padding", ->
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "a-1.pdf", "a-2.pdf" }, opts
    assert.same { "Score with more than one system included inline. This will probably cause bad output." }, warnings
    assert.equal "pushGlue,pushGlue", typesetterNames()
    assert.equal 5, typesetterCalls[1].value\tonumber()
    assert.equal "raise,img", callNames()
    assert.equal "-19.0000pt", calls[1].options.height
    assert.equal "a-1.pdf", calls[2].options.src
    assert.equal "100.0000pt", calls[2].options.width

  it "aligne en bas ou en haut", ->
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "a-1.pdf" }, { insert: "inline", linewidth: 400, hpadding: 0, valign: "bottom", voffset: 0 }
    assert.equal "img", callNames()
    reset!
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "a-1.pdf" }, { insert: "inline", linewidth: 400, hpadding: 0, valign: "top", voffset: 0 }
    assert.equal "raise,img", callNames()
    assert.equal "-38.0000pt", calls[1].options.height

  it "ajoute le voffset et traite bare-inline comme inline", ->
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "a-1.pdf" }, { insert: "bare-inline", linewidth: 400, hpadding: 0, valign: "center", voffset: 4 }
    assert.equal "raise,img", callNames()
    assert.equal "-15.0000pt", calls[1].options.height

  it "ne fait rien sans image", ->
    T.insertImages {}, opts
    assert.same {}, typesetterCalls
    assert.same {}, calls
    assert.same {}, warnings

  it "insère directement sans hauteur connue", ->
    imageSize.width = 100
    T.insertImages { "a-1.pdf" }, opts
    assert.equal "img", callNames()

describe "insertImages : fullpage", ->
  opts = { insert: "fullpage", linewidth: 400 }

  it "éjecte la page avant et après chaque image", ->
    imageSize.width = 100
    imageSize.height = 50
    SILE.Commands.eject = true
    T.insertImages { "p-1.pdf", "p-2.pdf" }, opts
    assert.equal "leaveHmode,leaveHmode,leaveHmode,leaveHmode", typesetterNames()
    assert.equal "eject,img,eject,eject,img,eject", callNames()

  it "pousse une pénalité sans commande eject", ->
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "p-1.pdf", "p-2.pdf" }, opts
    assert.equal "leaveHmode,leaveHmode,pushVpenalty,leaveHmode,leaveHmode,pushVpenalty", typesetterNames()
    assert.equal -10000, typesetterCalls[3].value
    assert.equal "img,img", callNames()

  it "tient compte de la hauteur disponible du cadre", ->
    imageSize.width = 100
    imageSize.height = 1000
    SILE.settings\set "document.baselineskip", { height: SILE.types.length(100) }
    T.insertImages { "p-1.pdf" }, opts
    assert.equal "50.0000pt", calls[1].options.width

describe "insertImages : systems", ->
  opts = { insert: "systems", linewidth: 400, indent: 0, leftoffset: 0, systemspacing: "12pt" }

  it "insère chaque système avec un espacement vertical", ->
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "s-1.pdf", "s-2.pdf" }, opts
    assert.equal "leaveHmode,leaveHmode,pushVglue,leaveHmode", typesetterNames()
    assert.equal "12pt", typesetterCalls[3].value
    assert.equal "img,img", callNames()
    assert.equal "s-1.pdf", calls[1].options.src
    assert.equal "s-2.pdf", calls[2].options.src

  it "décale à gauche par un kern quand leftoffset ne vaut pas 0", ->
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "s-1.pdf" }, { insert: "systems", linewidth: 400, indent: 0, leftoffset: 5, systemspacing: "12pt" }
    assert.equal "leaveHmode,pushHbox,leaveHmode", typesetterNames()
    assert.equal 5, typesetterCalls[2].value.width\tonumber()

  it "désactive l'indent d'un score mono-système", ->
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "s-1.pdf" }, { insert: "systems", linewidth: 400, indent: 10, leftoffset: 20, systemspacing: "12pt" }
    assert.same { "Deactivate indent for single-system score." }, warnings
    assert.equal 10, typesetterCalls[2].value.width\tonumber()

  it "le kern avance l'écriture sans rien dessiner", ->
    imageSize.width = 100
    imageSize.height = 50
    T.insertImages { "s-1.pdf" }, { insert: "systems", linewidth: 400, indent: 0, leftoffset: 5, systemspacing: "12pt" }
    box = typesetterCalls[2].value
    box.outputYourself box, SILE.typesetter, nil
    assert.equal 1, #advancedWidths
    assert.equal 5, advancedWidths[1]\tonumber()

describe "selectFiles", ->
  files = { "a", "b", "c", "d", "e" }
  empty = { printonly: "", donotprint: "" }

  it "garde tout par défaut", ->
    assert.same files, T.selectFiles files, empty

  it "garde print-only", ->
    assert.same { "a", "c" }, T.selectFiles files, { printonly: "1,3", donotprint: "" }

  it "retire do-not-print", ->
    assert.same { "a", "e" }, T.selectFiles files, { printonly: "", donotprint: "2-4" }

  it "applique print-only puis do-not-print", ->
    assert.same { "a", "c" }, T.selectFiles files, { printonly: "1-3", donotprint: "2" }
    assert.same {}, T.selectFiles files, { printonly: "2", donotprint: "2" }

  it "avertit pour un numéro hors du score", ->
    assert.same {}, T.selectFiles files, { printonly: "9", donotprint: "" }
    assert.same { "Requested system/page 9 but the score has 5." }, warnings
    reset!
    assert.same {}, T.selectFiles files, { printonly: "0", donotprint: "" }
    assert.same { "Requested system/page 0 but the score has 5." }, warnings
