-- Commandes et compilation : os.execute est doublé, aucun LilyPond réel.
T = pkg._internals
lfs = require "lfs"

tmpDir = "tmp/tests-compile"

before_each ->
  reset!
  pkg\registerCommands()
  pkg\registerRawHandlers()
  lfs.mkdir "tmp"
  lfs.mkdir tmpDir

after_each ->
  if lfs.attributes(tmpDir, "mode") == "directory"
    for name in lfs.dir tmpDir
      unless name == "." or name == ".."
        os.remove tmpDir .. "/" .. name
    lfs.rmdir tmpDir
  lfs.rmdir "tmp"
  return

-- Fausse compilation : crée le PDF attendu par collectOutputs.
makePdf = (success = true) ->
  (cmd) ->
    prefix = cmd\match("%-o '([^']*)'")
    if success and prefix
      file = io.open(prefix .. "-1.pdf", "w")
      if file
        file\write "%PDF-1.4 faux"
        file\close()
    return success

writeFile = (path, content) ->
  file = io.open path, "w"
  file\write content
  file\close!

describe "commande \\lilypond", ->
  it "construit la commande LilyPond et met le résultat en cache", ->
    external.handler = makePdf!
    registeredCommands["lilypond"] { tmpdir: tmpDir }, { "c d" }
    assert.equal 1, #shellCommands
    opts = T.resolveOptions { tmpdir: tmpDir }, "command"
    source = T.lilypondSource T.prepareCode("c d", opts), opts
    prefix = tmpDir .. "/" .. T.hashString source
    expected = table.concat {
      "'lilypond'"
      "-dbackend=eps"
      "-dno-gs-load-fonts"
      "-dinclude-eps-fonts"
      "-dseparate-page-formats=pdf"
      "-I './'"
      "-o '#{prefix}'"
      "'#{prefix}.ly'"
    }, " "
    cmd = shellCommands[1]\gsub(" > '.*' 2>&1$", "")
    assert.equal expected, cmd
    file = io.open prefix .. ".ly", "r"
    written = file\read "*a"
    file\close!
    assert.equal source, written
    -- deuxième appel : le manifeste évite de relancer LilyPond
    registeredCommands["lilypond"] { tmpdir: tmpDir }, { "c d" }
    assert.equal 1, #shellCommands
    -- force-compilation relance
    registeredCommands["lilypond"] { tmpdir: tmpDir, nocache: true }, { "c d" }
    assert.equal 2, #shellCommands

  it "transmet les include paths", ->
    external.handler = makePdf!
    registeredCommands["lilypond"] { includepaths: "a,b", tmpdir: tmpDir }, { "c d" }
    assert.is_truthy shellCommands[1]\find("-I 'a' -I 'b'", 1, true)

  it "ajoute le répertoire du fichier aux include paths", ->
    external.handler = makePdf!
    lfs.mkdir "tmp"
    lfs.mkdir tmpDir
    writeFile tmpDir .. "/score.ly", "c d"
    registeredCommands["lilypondfile"] { tmpdir: tmpDir }, { tmpDir .. "/score.ly" }
    assert.is_truthy shellCommands[1]\find("-I '#{tmpDir}' -I './'", 1, true)

  it "signale l'échec de compilation avec la commande", ->
    external.handler = -> false
    ok, err = pcall -> registeredCommands["lilypond"] { tmpdir: tmpDir }, { "c d" }
    assert.is_false ok
    assert.is_truthy err\find("LilyPond compilation failed", 1, true)
    assert.is_truthy err\find("-dbackend=eps", 1, true)

  it "showfailed avertit et continue", ->
    external.handler = -> false
    registeredCommands["lilypond"] { tmpdir: tmpDir, showfailed: true }, { "c d" }
    assert.equal 1, #warnings
    assert.is_truthy warnings[1]\find("LilyPond failed to compile the score.", 1, true)

  it "refuse un code vide", ->
    external.handler = makePdf!
    ok, err = pcall -> registeredCommands["lilypond"] { tmpdir: tmpDir, fragment: "false" }, { "" }
    assert.is_false ok
    assert.is_truthy err\find("Empty LilyPond code.", 1, true)
    assert.equal 0, #shellCommands

describe "handlers raw", ->
  it "le handler raw lilypond compile le code littéral", ->
    external.handler = makePdf!
    rawHandlers["lilypond"] { tmpdir: tmpDir, fragment: "false" }, { "c d" }
    assert.equal 1, #shellCommands

  it "le handler raw music exige un format", ->
    ok, err = pcall -> rawHandlers["music"] {}, { "abc" }
    assert.is_false ok
    assert.is_truthy err\find("The raw music handler needs a format.", 1, true)

  it "le handler raw music refuse les formats binaires et inconnus", ->
    ok, err = pcall -> rawHandlers["music"] { format: "midi" }, { "" }
    assert.is_false ok
    assert.is_truthy err\find("cannot be used in a raw block", 1, true)
    ok, err = pcall -> rawHandlers["music"] { format: "zzz" }, { "" }
    assert.is_false ok
    assert.is_truthy err\find("Unknown music format for a raw block: zzz", 1, true)

describe "lilypondsetup et alias", ->
  it "règle les options globales", ->
    registeredCommands["lilypondsetup"] { insert: "systems", linewidth: "42pt" }, {}
    assert.equal "systems", SILE.settings\get "lilypond.insert"
    assert.equal "42pt", SILE.settings\get "lilypond.line-width"

  it "avertit sur un réglage inconnu", ->
    registeredCommands["lilypondsetup"] { foo: "bar" }, {}
    assert.same { "Unknown LilyPond setting: foo" }, warnings

  it "les alias délèguent aux commandes principales", ->
    registeredCommands["lily"] {}, { "x" }
    registeredCommands["includely"] {}, { "y" }
    registeredCommands["lysetup"] { insert: "systems" }, {}
    assert.same { "lilypond", "lilypondfile", "lilypondsetup" }, { calls[1].name, calls[2].name, calls[3].name }

describe "compilation : cache et journal", ->
  tmpNames = ->
    [name for name in lfs.dir tmpDir when name ~= "." and name ~= ".."]

  it "écrit le log LilyPond en mode debug", ->
    external.handler = (cmd) ->
      tmp = cmd\match "> '([^']*)' 2>&1$"
      if tmp
        file = io.open tmp, "w"
        file\write "log lilypond"
        file\close!
      prefix = cmd\match "%-o '([^']*)'"
      if prefix
        file = io.open prefix .. "-1.pdf", "w"
        file\write "%PDF"
        file\close!
      return true
    registeredCommands["lilypond"] { tmpdir: tmpDir, debug: true }, { "c d" }
    logs = [name for name in *tmpNames() when name\match "%.log$"]
    assert.equal 1, #logs
    file = io.open tmpDir .. "/" .. logs[1], "r"
    assert.equal "log lilypond", file\read "*a"
    file\close!

  it "recompile quand le manifeste est périmé ou vide", ->
    external.handler = makePdf!
    registeredCommands["lilypond"] { tmpdir: tmpDir }, { "c d" }
    assert.equal 1, #shellCommands
    for name in *tmpNames()
      os.remove tmpDir .. "/" .. name if name\match "%.pdf$"
    registeredCommands["lilypond"] { tmpdir: tmpDir }, { "c d" }
    assert.equal 2, #shellCommands
    for name in *tmpNames()
      if name\match "%.files$"
        file = io.open tmpDir .. "/" .. name, "w"
        file\close!
    registeredCommands["lilypond"] { tmpdir: tmpDir }, { "c d" }
    assert.equal 3, #shellCommands

  it "signale un répertoire de cache impossible à créer", ->
    lfs.mkdir "tmp"
    lfs.mkdir tmpDir
    writeFile tmpDir .. "/blocker", ""
    ok, err = pcall -> registeredCommands["lilypond"] { tmpdir: tmpDir .. "/blocker/sub" }, { "c d" }
    assert.is_false ok
    assert.is_truthy err\find("Could not create directory", 1, true)

  it "signale un fichier LilyPond impossible à écrire", ->
    external.handler = makePdf!
    ok, err = withFailedOpen "/%x+%.ly$", ->
      registeredCommands["lilypond"] { tmpdir: tmpDir }, { "c d" }
    assert.is_false ok
    assert.is_truthy err\find("Could not write LilyPond file", 1, true)

  it "ignore un manifeste impossible à écrire", ->
    external.handler = makePdf!
    ok = withFailedOpen "%.files$", ->
      registeredCommands["lilypond"] { tmpdir: tmpDir }, { "c d" }
    assert.is_true ok
    manifests = [name for name in *tmpNames() when name\match "%.files$"]
    assert.same {}, manifests

describe "fichiers musicaux et ABC", ->
  converterAndCompiler = ->
    external.handler = (cmd) ->
      if cmd\find "--from", 1, true
        raw = cmd\match "%-o '([^']*)'"
        file = io.open raw, "w"
        file\write "music"
        file\close!
        return true
      prefix = cmd\match "%-o '([^']*)'"
      if prefix
        file = io.open prefix .. "-1.pdf", "w"
        file\close!
        return true
      return false

  conversionCommands = ->
    [cmd for cmd in *shellCommands when cmd\find("--from", 1, true)]

  compileCommands = ->
    [cmd for cmd in *shellCommands when cmd\find("-dbackend=eps", 1, true)]

  it "compile un fichier musical en le convertissant", ->
    versionOutputs["scoretk-m"] = "scoretk 0.2.1\n"
    converterAndCompiler!
    writeFile tmpDir .. "/tune.abc", "X:1"
    registeredCommands["musicfile"] { tmpdir: tmpDir, converter: "scoretk-m" }, { tmpDir .. "/tune.abc" }
    conversions = conversionCommands()
    assert.equal 1, #conversions
    cmd = conversions[1]\gsub " > '.*' 2>&1$", ""
    src = cmd\match "'([^']*%.abc)'"
    raw = cmd\match "%-o '([^']*)'"
    assert.equal "'scoretk-m' '#{src}' --from abc --to ly -o '#{raw}'", cmd
    assert.equal 1, #compileCommands()
    assert.is_truthy compileCommands()[1]\find("-I '#{tmpDir}' -I './'", 1, true)

  it "compile un fragment ABC", ->
    versionOutputs["scoretk-c"] = "scoretk 0.2.1\n"
    converterAndCompiler!
    registeredCommands["abc"] { tmpdir: tmpDir, converter: "scoretk-c" }, { "X:1\nK:C\nC" }
    assert.equal 1, #conversionCommands()
    assert.equal 1, #compileCommands()

  it "compile un bloc raw music en format ly", ->
    external.handler = makePdf!
    rawHandlers["music"] { tmpdir: tmpDir, format: "ly" }, { "c d" }
    assert.equal 1, #shellCommands

describe "\\musicfile", ->
  it "signale un chemin manquant", ->
    ok, err = pcall -> registeredCommands["musicfile"] {}, { "" }
    assert.is_false ok
    assert.is_truthy err\find("\\musicfile requires a file path", 1, true)

  it "signale un format indéterminable", ->
    ok, err = pcall -> registeredCommands["musicfile"] {}, { "x.zzz" }
    assert.is_false ok
    assert.is_truthy err\find("Could not determine the music format of x.zzz", 1, true)

  it "signale un fichier introuvable", ->
    ok, err = pcall -> registeredCommands["musicfile"] {}, { "absent.abc" }
    assert.is_false ok
    assert.is_truthy err\find("Could not open music file: absent.abc", 1, true)

describe "\\lilypondfile", ->
  it "signale un chemin manquant", ->
    ok, err = pcall -> registeredCommands["lilypondfile"] {}, { "" }
    assert.is_false ok
    assert.is_truthy err\find("\\lilypondfile requires a file path", 1, true)

  it "signale un fichier introuvable", ->
    ok, err = pcall -> registeredCommands["lilypondfile"] {}, { "absent.ly" }
    assert.is_false ok
    assert.is_truthy err\find("Could not open LilyPond file: absent.ly", 1, true)

  it "cherche dans les include paths", ->
    lfs.mkdir "tmp"
    lfs.mkdir tmpDir
    lfs.mkdir tmpDir .. "/sub"
    writeFile tmpDir .. "/sub/score.ly", "c d"
    external.handler = makePdf!
    registeredCommands["lilypondfile"] { tmpdir: tmpDir, includepaths: tmpDir .. "/sub" }, { "score.ly" }
    assert.equal 1, #shellCommands

  it "signale un fichier LilyPond illisible", ->
    writeFile tmpDir .. "/score.ly", "c d"
    ok, err = withFailedOpen "score%.ly$", ->
      registeredCommands["lilypondfile"] { tmpdir: tmpDir }, { tmpDir .. "/score.ly" }
    assert.is_false ok
    assert.is_truthy err\find("Could not open LilyPond file", 1, true)
