-- Fichiers, versions d'outils et conversion des formats musicaux.
T = pkg._internals
lfs = require "lfs"

tmpDir = "tmp/tests-io"

before_each ->
  reset!
  lfs.mkdir "tmp"
  lfs.mkdir tmpDir

after_each ->
  removeTree tmpDir
  lfs.rmdir "tmp"
  return

writeFile = (path, content) ->
  file = assert io.open path, "w"
  file\write content
  file\close!

readFile = (path) ->
  file = assert io.open path, "r"
  content = file\read "*a"
  file\close!
  content

stripRedirect = (cmd) ->
  cmd\gsub " > '.*' 2>&1$", ""

conversionCommands = ->
  [cmd for cmd in *shellCommands when not (cmd\match("%-%-version") or cmd\match("^cksum "))]

converted = { success: true, code: "" }

installConverter = ->
  external.handler = (cmd) ->
    raw = cmd\match "%-o '([^']*)'"
    if raw and converted.success
      file = io.open raw, "w"
      if file
        file\write converted.code
        file\close!
    return converted.success

describe "runCommand", ->
  it "capture la sortie et le statut vrai", ->
    external.handler = (cmd) ->
      tmp = cmd\match "> '([^']*)' 2>&1$"
      file = io.open tmp, "w"
      file\write "sortie"
      file\close!
      return true
    ok, output = T.runCommand "faux"
    assert.is_true ok
    assert.equal "sortie", output

  it "interprète les statuts numériques", ->
    for status, expected in pairs { [0]: true, [1]: false, [256]: false, [512]: false }
      external.handler = -> status
      ok = T.runCommand "faux"
      assert.equal expected, ok, "statut #{status}"
    external.handler = -> false
    assert.is_false T.runCommand "faux"

describe "readFile", ->
  it "lit un fichier et renvoie son chemin résolu", ->
    path = tmpDir .. "/a.ly"
    writeFile path, "hello"
    content, resolved = T.readFile path
    assert.equal "hello", content
    assert.equal path, resolved

  it "passe par SILE.resolveFile", ->
    path = tmpDir .. "/real.ly"
    writeFile path, "hello"
    resolvedFiles["alias.ly"] = path
    content, resolved = T.readFile "alias.ly"
    assert.equal "hello", content
    assert.equal path, resolved

  it "échoue sur un fichier absent", ->
    ok, err = pcall -> T.readFile "missing.ly"
    assert.is_false ok
    assert.is_truthy err\find("Could not open music file: missing.ly", 1, true)

describe "converterVersion", ->
  it "lit la version du convertisseur et la cache", ->
    versionOutputs["tool-v"] = "outil 1.2.3\n"
    assert.equal "1.2.3", T.converterVersion "tool-v"
    assert.equal "1.2.3", T.converterVersion "tool-v"
    assert.equal 1, #shellCommands
    versionOutputs["tool-nov"] = "aucune version\n"
    assert.equal "unknown", T.converterVersion "tool-nov"

describe "converterChecksum", ->
  it "lit la somme de contrôle de l'exécutable et la garde", ->
    checksumOutputs["tool-c"] = "123456 789\n"
    assert.equal "123456 789", T.converterChecksum "tool-c"
    assert.equal "123456 789", T.converterChecksum "tool-c"
    assert.equal 1, #shellCommands

  it "renvoie unknown quand l'exécutable est illisible", ->
    assert.equal "unknown", T.converterChecksum "tool-noc"

describe "lilypondVersion", ->
  it "lit la version de LilyPond et la cache", ->
    versionOutputs["lp-v"] = "GNU LilyPond 2.25.6\n"
    assert.same { 2, 25, 6 }, T.lilypondVersion "lp-v"
    assert.same { 2, 25, 6 }, T.lilypondVersion "lp-v"
    assert.equal 1, #shellCommands
    versionOutputs["lp-nopatch"] = "GNU LilyPond 2.24\n"
    assert.same { 2, 24, 0 }, T.lilypondVersion "lp-nopatch"
    versionOutputs["lp-bad"] = "pas une version\n"
    assert.is_nil T.lilypondVersion "lp-bad"
    assert.is_nil T.lilypondVersion "lp-bad"
    assert.equal 3, #shellCommands

describe "convertToLilypond", ->
  it "renvoie le code tel quel en format ly", ->
    assert.equal "c d", T.convertToLilypond "c d", "ly", { tmpdir: tmpDir, converter: "x", insert: "systems" }
    assert.equal 0, #shellCommands

  it "refuse un format inconnu", ->
    ok, err = pcall -> T.convertToLilypond "x", "zzz", { tmpdir: tmpDir, converter: "x", insert: "systems" }
    assert.is_false ok
    assert.is_truthy err\find("Unknown music format: zzz", 1, true)

  it "refuse un format sans convertisseur LilyPond", ->
    ok, err = pcall -> T.convertToLilypond "x", "mei", { tmpdir: tmpDir, converter: "lilypond", insert: "systems" }
    assert.is_false ok
    assert.is_truthy err\find("LilyPond has no converter for format mei", 1, true)

  it "convertit via scoretk, neutralise et met en cache", ->
    versionOutputs["scoretk-a"] = "scoretk 0.2.1\n"
    converted.success = true
    converted.code = '\\paper { x }\n#(set-global-staff-size 20)\ninstrumentName = "Voix 1"\nmusic'
    installConverter!
    opts = { tmpdir: tmpDir, converter: "scoretk-a", insert: "systems", nocache: false }
    code = T.convertToLilypond "X:1\nabc", "abc", opts
    assert.equal "% \\paper { x }\n\n\nmusic", code
    assert.equal 1, #conversionCommands()
    cmd = stripRedirect conversionCommands()[1]
    src = cmd\match "'([^']*%.abc)'"
    raw = cmd\match "%-o '([^']*)'"
    assert.equal "'scoretk-a' '#{src}' --from abc --to ly -o '#{raw}'", cmd
    digest = src\match "conv%-(%x+)%.abc"
    assert.equal 16, #digest
    assert.equal digest, raw\match "conv%-(%x+)%.raw%.ly"
    assert.equal code, readFile tmpDir .. "/conv-" .. digest .. ".ly"
    -- deuxième appel : cache
    assert.equal code, T.convertToLilypond "X:1\nabc", "abc", opts
    assert.equal 1, #conversionCommands()
    -- sans cache : reconvertit
    T.convertToLilypond "X:1\nabc", "abc", { tmpdir: tmpDir, converter: "scoretk-a", insert: "systems", nocache: true }
    assert.equal 2, #conversionCommands()

  it "ne réutilise pas le cache d'un autre exécutable de même version", ->
    converted.success = true
    converted.code = "music"
    installConverter!
    -- Le nom du convertisseur est dans la clé : on compare donc deux
    -- chargements du paquet, avec le même nom et des sommes différentes.
    convertWith = (checksum) ->
      versionOutputs["scoretk-k"] = "scoretk 0.1.0\n"
      checksumOutputs["scoretk-k"] = checksum
      fresh = dofile("packages/lilypond/init.lua")._internals
      fresh.convertToLilypond "abc", "abc", { tmpdir: tmpDir, converter: "scoretk-k", insert: "systems" }
    convertWith "1 10\n"
    convertWith "1 10\n"
    assert.equal 1, #conversionCommands()
    convertWith "2 10\n"
    assert.equal 2, #conversionCommands()

  it "utilise abc2ly avec converter=lilypond", ->
    versionOutputs["abc2ly-b"] = "abc2ly 2.24.1\n"
    converted.success = true
    converted.code = "music"
    installConverter!
    code = T.convertToLilypond "abc", "abc", { tmpdir: tmpDir, converter: "lilypond", insert: "inline", nocache: false }
    assert.equal "music", code
    cmd = stripRedirect conversionCommands()[1]
    src = cmd\match "'([^']*%.abc)'$"
    raw = cmd\match "%-o '([^']*)'"
    assert.equal "'abc2ly' -o '#{raw}' '#{src}'", cmd

  it "signale l'échec de conversion et nettoie les fichiers", ->
    versionOutputs["scoretk-f"] = "scoretk 1.0.0\n"
    converted.success = false
    installConverter!
    ok, err = pcall -> T.convertToLilypond "abc", "abc", { tmpdir: tmpDir, converter: "scoretk-f", insert: "systems" }
    assert.is_false ok
    assert.is_truthy err\find("Music conversion failed", 1, true)
    assert.is_truthy err\find("  format:  abc", 1, true)
    leftovers = [name for name in lfs.dir tmpDir when name ~= "." and name ~= ".."]
    assert.same {}, leftovers

  it "signale un fichier source impossible à écrire", ->
    versionOutputs["scoretk-w"] = "scoretk 1.0.0\n"
    converted.success = true
    converted.code = "music"
    installConverter!
    ok, err = withFailedOpen "%.abc$", ->
      T.convertToLilypond "abc", "abc", { tmpdir: tmpDir, converter: "scoretk-w", insert: "systems" }
    assert.is_false ok
    assert.is_truthy err\find("Could not write music file", 1, true)

  it "signale un fichier converti impossible à écrire", ->
    versionOutputs["scoretk-x"] = "scoretk 1.0.0\n"
    converted.success = true
    converted.code = "music"
    installConverter!
    ok, err = withFailedOpen "conv%-%x+%.ly$", ->
      T.convertToLilypond "abc", "abc", { tmpdir: tmpDir, converter: "scoretk-x", insert: "systems" }
    assert.is_false ok
    assert.is_truthy err\find("Could not write converted music", 1, true)
