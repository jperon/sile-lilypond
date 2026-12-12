-- Impression du code source et en-têtes : appels SILE enregistrés.
T = pkg._internals
lfs = require "lfs"

tmpDir = "tmp/tests-print"

before_each ->
  reset!
  lfs.mkdir "tmp"
  lfs.mkdir tmpDir

after_each ->
  removeTree tmpDir
  lfs.rmdir "tmp"
  return

typesetterNames = ->
  table.concat [entry.name for entry in *typesetterCalls], ","

callNames = ->
  table.concat [entry.name for entry in *calls], ","

readFile = (path) ->
  file = assert io.open path, "r"
  content = file\read "*a"
  file\close!
  content

describe "printBefore", ->
  it "ne fait rien par défaut", ->
    T.printBefore { printfilename: false, verbatim: false, intertext: "" }, "code"
    assert.same {}, typesetterCalls
    assert.same {}, calls

  it "affiche le nom de fichier", ->
    T.printBefore { printfilename: true, verbatim: false, intertext: "" }, "code", "score.ly"
    assert.equal "leaveHmode,leaveHmode,pushVglue", typesetterNames()
    assert.equal "code", callNames()
    assert.same { "score.ly" }, calls[1].content
    assert.equal 6, typesetterCalls[3].value\tonumber()

  it "ignore le nom de fichier absent", ->
    T.printBefore { printfilename: true, verbatim: false, intertext: "" }, "code"
    assert.same {}, typesetterCalls
    assert.same {}, calls

  it "imprime le code en verbatim", ->
    T.printBefore { verbatim: true, intertext: "" }, "c d"
    assert.equal "leaveHmode", typesetterNames()
    assert.equal "verbatim", callNames()
    assert.same { "c d" }, calls[1].content

  it "n'imprime que la partie entre les marqueurs verbatim", ->
    code = "caché % begin verbatim\nmontré\n% end verbatim caché"
    T.printBefore { verbatim: true, intertext: "" }, code
    assert.same { "\nmontré\n" }, calls[1].content

  it "ajoute la version de LilyPond", ->
    versionOutputs["lp-pb"] = "GNU LilyPond 2.25.6\n"
    T.printBefore { verbatim: true, addversion: true, intertext: "", program: "lp-pb" }, "c d"
    assert.equal "typeset,leaveHmode", typesetterNames()
    assert.equal "GNU LilyPond 2.25.6", typesetterCalls[1].value

  it "n'ajoute rien si la version est inconnue", ->
    versionOutputs["lp-pb-bad"] = "pas une version\n"
    T.printBefore { verbatim: true, addversion: true, intertext: "", program: "lp-pb-bad" }, "c d"
    assert.equal "leaveHmode", typesetterNames()

  it "ajoute l'intertexte après le verbatim", ->
    T.printBefore { verbatim: true, intertext: "note" }, "c d"
    assert.equal "leaveHmode,leaveHmode,typeset,leaveHmode", typesetterNames()
    assert.equal "note", typesetterCalls[3].value

  it "ignore l'intertexte sans verbatim", ->
    T.printBefore { verbatim: false, intertext: "note" }, "c d"
    assert.same {}, typesetterCalls
    assert.same {}, calls

describe "writeHeaders", ->
  it "ne fait rien sans write-headers", ->
    T.writeHeaders { writeheaders: "" }, "score.ly"
    assert.same {}, warnings
    assert.same {}, [name for name in lfs.dir tmpDir when name ~= "." and name ~= ".."]

  it "avertit sans fichier d'entrée", ->
    T.writeHeaders { writeheaders: "hdr" }, nil
    assert.same { "Ignoring 'write-headers' for non-file score." }, warnings

  it "écrit le préambule dans un fichier au nom donné", ->
    opts = T.resolveOptions { ["write-headers"]: tmpDir .. "/out.ily" }, "file"
    T.writeHeaders opts, "dir/score.ly"
    assert.equal T.sourcePrefix(opts, ""), readFile tmpDir .. "/out.ily"

  it "nomme le fichier d'après la partition dans un répertoire", ->
    opts = T.resolveOptions { ["write-headers"]: tmpDir .. "/" }, "file"
    T.writeHeaders opts, "dir/score.ly"
    assert.equal T.sourcePrefix(opts, ""), readFile tmpDir .. "/score-lyluatex-headers.ily"

  it "gère un nom d'entrée sans extension", ->
    opts = T.resolveOptions { ["write-headers"]: tmpDir }, "file"
    T.writeHeaders opts, "score"
    assert.equal T.sourcePrefix(opts, ""), readFile tmpDir .. "/score-lyluatex-headers.ily"

  it "avertit si le fichier ne peut pas être écrit", ->
    lfs.mkdir tmpDir .. "/x.ily"
    opts = T.resolveOptions { ["write-headers"]: tmpDir .. "/x.ily" }, "file"
    T.writeHeaders opts, "score.ly"
    assert.same { "Could not write headers to " .. tmpDir .. "/x.ily" }, warnings

describe "package._init", ->
  it "initialise le paquet et charge ses dépendances", ->
    pkg\_init { foo: "bar" }
    assert.same { { foo: "bar" } }, initializedWith
    assert.same { "image", "raiselower", "verbatim" }, loadedPackages
