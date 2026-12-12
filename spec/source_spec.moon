-- Source LilyPond générée : préambule, papier, layout, polices et code.
T = pkg._internals

before_each ->
  reset!

prefixFor = (options, code = "") ->
  T.sourcePrefix T.resolveOptions(options, "file"), code

has = (haystack, needle) ->
  assert.is_truthy haystack\find(needle, 1, true), "motif absent :\n#{needle}\ndans :\n#{haystack}"

describe "layoutBlock", ->
  it "ne produit rien sans option", ->
    assert.is_nil T.layoutBlock {}
    assert.is_nil T.layoutBlock { noclef: false, notiming: "false", notimesig: "" }

  it "retire la clef", ->
    expected = [[
\layout {
  \context { \Staff \remove "Clef_engraver" }
}]]
    assert.equal expected, T.layoutBlock { noclef: true }

  it "coupe le timing", ->
    expected = [[
\layout {
  \context { \Score timing = ##f }
}]]
    assert.equal expected, T.layoutBlock { notiming: "true" }

  it "retire l'indicateur de mesure", ->
    expected = [[
\layout {
  \context { \Staff \remove "Time_signature_engraver" }
}]]
    assert.equal expected, T.layoutBlock { notimesig: true }

  it "retire le symbole de portée", ->
    expected = [[
\layout {
  \context { \Staff \remove "Staff_symbol_engraver" }
}]]
    assert.equal expected, T.layoutBlock { nostaffsymbol: true }

  it "conserve l'ordre des lignes", ->
    expected = [[
\layout {
  \context { \Staff \remove "Clef_engraver" }
  \context { \Score timing = ##f }
  \context { \Staff \remove "Time_signature_engraver" }
  \context { \Staff \remove "Staff_symbol_engraver" }
}]]
    assert.equal expected, T.layoutBlock { noclef: true, notiming: true, notimesig: true, nostaffsymbol: true }

  it "corrige les crochets mal découpés", ->
    expected = table.concat {
      "\\layout {"
      "  \\context {"
      "    \\Score"
      "    \\override SystemStartBracket.after-line-breaking ="
      "    #(lambda (grob)"
      "      (let ((Y-off (ly:grob-property grob 'Y-extent)))"
      "        (ly:grob-set-property! grob 'Y-extent"
      "          (cons (- (car Y-off) 1.7) (+ (cdr Y-off) 1.7)))))"
      "  }"
      "}"
    }, "\n"
    assert.equal expected, T.layoutBlock { fixbrackets: true }

describe "fontsBlock", ->
  opts = (program) ->
    { passfonts: true, fontrm: "R", fontsf: "S", fonttt: "T", program: program }

  it "ne produit rien sans pass-fonts", ->
    assert.is_nil T.fontsBlock { passfonts: false, program: "lp-none" }
    assert.same {}, shellCommands

  it "LilyPond 2.24 utilise make-pango-font-tree", ->
    versionOutputs["lp-224"] = "GNU LilyPond 2.24.10\n"
    expected = '#(define fonts (make-pango-font-tree "R" "S" "T" (/ staff-height pt 20)))'
    assert.equal expected, T.fontsBlock opts("lp-224")

  it "LilyPond 2.25.4 utilise fonts.roman", ->
    versionOutputs["lp-2254"] = "GNU LilyPond 2.25.4\n"
    assert.equal 'fonts.roman = "R"\nfonts.sans = "S"\nfonts.typewriter = "T"', T.fontsBlock opts("lp-2254")

  it "LilyPond 2.25.5 utilise fonts.serif", ->
    versionOutputs["lp-2255"] = "GNU LilyPond 2.25.5\n"
    assert.equal 'fonts.serif = "R"\nfonts.sans = "S"\nfonts.typewriter = "T"', T.fontsBlock opts("lp-2255")

  it "LilyPond 2.25.6 utilise property-defaults", ->
    versionOutputs["lp-2256"] = "GNU LilyPond 2.25.6\n"
    expected = 'property-defaults.fonts.serif = "R"\nproperty-defaults.fonts.sans = "S"\nproperty-defaults.fonts.typewriter = "T"'
    assert.equal expected, T.fontsBlock opts("lp-2256")

  it "une version illisible est traitée comme récente", ->
    versionOutputs["lp-unknown"] = "pas une version\n"
    expected = 'property-defaults.fonts.serif = "R"\nproperty-defaults.fonts.sans = "S"\nproperty-defaults.fonts.typewriter = "T"'
    assert.equal expected, T.fontsBlock opts("lp-unknown")

describe "sourcePrefix", ->
  it "écrit le préambule par systèmes et un papier minimal", ->
    out = prefixFor {}
    has out, "#(define default-toplevel-book-handler print-book-with-defaults-as-systems)"
    has out, "#(ly:set-option 'no-point-and-click)"
    has out, "#(define inside-lilypond-book #t)"
    has out, "#(ly:set-option 'use-paper-size-for-page #f)"
    has out, "#(set-global-staff-size 20)\n#(define default-toplevel-book-handler"
    has out, [[\paper {
  line-width = 400.0000\pt
  indent = 0.0000\pt
}
\header { tagline = ##f }]]
    assert.equal "\n", out\sub(-1)

  it "écrit version, langue et include d'en-tête", ->
    out = prefixFor { ["ly-version"]: "2.24.0", language: "english", include_header: "hdr.ily" }
    has out, '\\version "2.24.0"\n\\language "english"\n\\include "hdr.ily"\n#(set-global-staff-size 20)'

  it "transmet ragged-right et system-count au papier", ->
    out = prefixFor { ["ragged-right"]: "true", ["system-count"]: "2" }
    has out, [[  ragged-right = ##t
  system-count = 2
}]]
    out = prefixFor { ["ragged-right"]: "false" }
    has out, "ragged-right = ##f"

  it "omet l'en-tête quand le code contient un \\book", ->
    out = prefixFor {}, "\\book { \\score { } }"
    assert.is_nil out\find("\\header { tagline", 1, true)
    has (prefixFor {}), "\\header { tagline = ##f }"

  it "ajoute le bloc de layout demandé", ->
    out = prefixFor { noclef: true }
    has out, [[\layout {
  \context { \Staff \remove "Clef_engraver" }
}]]

  it "en fullpage, utilise set-paper-size et la page courante", ->
    out = prefixFor { fullpage: true, papersize: "a4" }
    has out, [[\paper {
  #(set-paper-size "a4")
  top-margin = 0.0000\pt
  bottom-margin = 0.0000\pt
  print-page-number = ##f
  print-first-page-number = ##t
  first-page-number = 1
}]]
    assert.is_nil out\find("default-toplevel-book-handler", 1, true)
    assert.is_nil out\find("\\header { tagline", 1, true)

  it "en fullpage sans papersize, prend la géométrie du cadre", ->
    SILE.typesetter.frame =
      getLineWidth: -> SILE.types.length(250)
      getTargetLength: -> SILE.types.length(350)
    out = prefixFor { fullpage: true }
    has out, "paper-width = 250.0000\\pt\n  paper-height = 350.0000\\pt"

  it "en fullpage, transmet marges, numéros de page et system-count", ->
    out = prefixFor {
      fullpage: true
      paperwidth: "300pt"
      paperheight: "500pt"
      ["extra-top-margin"]: "10pt"
      ["extra-bottom-margin"]: "20pt"
      ["print-page-number"]: true
      ["print-first-page-number"]: false
      ["first-page-number"]: "7"
      ["system-count"]: "3"
    }
    has out, [[\paper {
  paper-width = 300.0000\pt
  paper-height = 500.0000\pt
  top-margin = 10.0000\pt
  bottom-margin = 20.0000\pt
  print-page-number = ##t
  print-first-page-number = ##f
  first-page-number = 7
  system-count = 3
}]]

  it "lit le folio courant pour first-page-number", ->
    SILE.scratch = { counters: { folio: { value: 5 } } }
    has prefixFor({ fullpage: true }), "first-page-number = 5\n"

  it "place les polices du document dans le papier", ->
    versionOutputs["lp-src"] = "GNU LilyPond 2.24.0\n"
    out = prefixFor { ["pass-fonts"]: true, program: "lp-src" }
    has out, '  #(define fonts (make-pango-font-tree "TestFont" "TestFont" "TestFont" (/ staff-height pt 20)))'

  it "place aussi les polices dans le papier en fullpage", ->
    versionOutputs["lp-src-fp"] = "GNU LilyPond 2.25.6\n"
    out = prefixFor { fullpage: true, ["pass-fonts"]: true, program: "lp-src-fp" }
    has out, '  property-defaults.fonts.serif = "TestFont"'

describe "lilypondSource", ->
  it "colle le préfixe et le code", ->
    opts = T.resolveOptions {}, "file"
    assert.equal T.sourcePrefix(opts, "c d") .. "\nc d\n", T.lilypondSource("c d", opts)

  it "insère les includes autour du code, dans l'ordre", ->
    opts = T.resolveOptions {
      include_before_body: "before.ily"
      include_after_body: "after.ily"
      include_footer: "footer.ily"
    }, "file"
    expected = T.sourcePrefix(opts, "c d") .. "\n" .. table.concat({
      '\\include "before.ily"'
      "c d"
      '\\include "after.ily"'
      '\\include "footer.ily"'
    }, "\n") .. "\n"
    assert.equal expected, T.lilypondSource("c d", opts)

describe "prepareCode", ->
  it "entoure le code d'un fragment par défaut", ->
    assert.equal "{c d}", T.prepareCode "c d", { fragment: nil, fragmentDefault: true }
    assert.equal "{c d}", T.prepareCode "c d", { fragment: true, fragmentDefault: false }
    assert.equal "c d", T.prepareCode "c d", { fragment: nil, fragmentDefault: false }
    assert.equal "c d", T.prepareCode "c d", { fragment: false, fragmentDefault: true }

  it "ajoute \\relative avec les octaves demandées", ->
    assert.equal "\\relative c' {c d}", T.prepareCode "c d", { fragmentDefault: true, relative: 1 }
    assert.equal "\\relative c'' {c d}", T.prepareCode "c d", { fragmentDefault: true, relative: 2 }
    assert.equal "\\relative c, {c d}", T.prepareCode "c d", { fragmentDefault: true, relative: -1 }
    assert.equal "\\relative c,, {c d}", T.prepareCode "c d", { fragmentDefault: true, relative: -2 }

  it "relative implique le fragment", ->
    assert.equal "\\relative c' {c d}", T.prepareCode "c d", { fragment: false, fragmentDefault: false, relative: 1 }

  it "désactive fragment et relative devant un document complet", ->
    for marker in *{ "\\book", "\\header", "\\layout", "\\paper", "\\score" }
      reset!
      code = "x #{marker} y"
      assert.equal code, T.prepareCode(code, { fragment: true, fragmentDefault: true, relative: 1 }), marker
      assert.same { "Found something incompatible with fragment (or relative). Setting them to false." }, warnings, marker

  it "n'avertit pas quand le fragment est déjà désactivé", ->
    assert.equal "\\book { }", T.prepareCode "\\book { }", { fragment: false, fragmentDefault: false, relative: false }
    assert.same {}, warnings

describe "astToSource", ->
  it "recopie les chaînes", ->
    assert.equal "ab", T.astToSource { "a", "b" }

  it "reconstitue une commande et ses enfants", ->
    node = { command: "c" }
    node[1] = "d"
    assert.equal "\\cd", T.astToSource { node }

  it "trie les options et distingue les drapeaux", ->
    node = { command: "c", options: { b: 2, a: true } }
    node[1] = "x"
    assert.equal "\\c[a,b=2]x", T.astToSource { node }

  it "recopie tel quel un bloc raw", ->
    node = { command: "raw" }
    node[1] = "\\literal { }"
    assert.equal "\\literal { }", T.astToSource { node }

  it "préserve un groupe explicite", ->
    assert.equal "{xy}", T.astToSource { { "x", "y" } }

  it "imbrique commandes et groupes", ->
    group = { "a", { command: "b", "c" } }
    assert.equal "{a\\bc}", T.astToSource { group }
