-- Options : alias lyluatex, normalisation et valeurs résolues.
T = pkg._internals

before_each ->
  reset!

describe "optionEnabled", ->
  it "traite les booléens et nil", ->
    assert.is_true T.optionEnabled(true)
    assert.is_false T.optionEnabled(false)
    assert.is_false T.optionEnabled(nil)

  it "traite les mesures : zéro est faux, le reste est vrai", ->
    assert.is_false T.optionEnabled(SILE.types.measurement("0pt"))
    assert.is_true T.optionEnabled(SILE.types.measurement("12pt"))
    assert.is_false T.optionEnabled(SILE.types.length("0pt"))
    assert.is_true T.optionEnabled(SILE.types.length("3pt"))
    assert.is_false T.optionEnabled(SILE.types.node.vglue("0pt"))
    assert.is_true T.optionEnabled(SILE.types.node.vglue("5pt"))

  it "traite les chaînes comme lyluatex", ->
    for value in *{ "true", "yes", "1", "" }
      assert.is_true T.optionEnabled(value), "attendu vrai : '#{value}'"
    for value in *{ "false", "no", "0", "default", "autre" }
      assert.is_false T.optionEnabled(value), "attendu faux : '#{value}'"

describe "normalizeOption", ->
  it "laisse passer un nom canonique", ->
    name, value = T.normalizeOption("insert", "systems")
    assert.equal "insert", name
    assert.equal "systems", value

  it "résout les alias silencieux de lyluatex", ->
    name, value = T.normalizeOption("linewidth", "42pt")
    assert.equal "line-width", name
    assert.equal "42pt", value
    name, value = T.normalizeOption("inlinestaffsize", "10pt")
    assert.equal "inline-staffsize", name
    assert.equal "10pt", value
    name, value = T.normalizeOption("exampleindent", "1in")
    assert.equal "gutter", name
    assert.equal "1in", value
    name, value = T.normalizeOption("nocache", true)
    assert.equal "force-compilation", name
    assert.is_true value

  it "noindent vaut indent=0 quand il est activé", ->
    name, value = T.normalizeOption("noindent", true)
    assert.equal "indent", name
    assert.equal 0, value
    name, value = T.normalizeOption("noindent", "true")
    assert.equal "indent", name
    assert.equal 0, value
    name, value = T.normalizeOption("noindent", SILE.types.measurement("2pt"))
    assert.equal "indent", name
    assert.equal 0, value

  it "noindent désactivé ne fait rien", ->
    assert.is_nil T.normalizeOption("noindent", false)
    assert.is_nil T.normalizeOption("noindent", SILE.types.measurement("0pt"))

  it "les négations mettent l'option positive à false", ->
    for alias in *{ "nofragment", "norelative", "noragged-right", "nofix_badly_cropped_staffgroup_brackets" }
      name, value = T.normalizeOption(alias, true)
      assert.equal alias\sub(3), name, "alias #{alias}"
      assert.is_false value, "alias #{alias}"
      assert.is_nil T.normalizeOption(alias, false), "alias #{alias} désactivé"

describe "resolveOptions : valeurs par défaut", ->
  it "déclare les défauts des réglages du paquet", ->
    declarations = SILE.settings.declarations
    expected =
      insert: "systems"
      staffsize: 0
      "inline-staffsize": 0
      "line-width": 0
      indent: 0
      autoindent: true
      fullpagealign: "crop"
      "ragged-right": "default"
      "system-count": 0
      quote: false
      gutter: "0.4in"
      leftgutter: 0
      rightgutter: 0
      hpadding: "0.75ex"
      valign: "center"
      voffset: 0
      fragment: ""
      relative: ""
      noclef: false
      notimesig: false
      nostaffsymbol: false
      notiming: false
      notime: false
      nostaff: false
      "pass-fonts": false
      "current-font": ""
      "current-font-as-main": false
      rmfamily: ""
      sffamily: ""
      ttfamily: ""
      verbatim: false
      addversion: false
      intertext: ""
      printfilename: false
      "print-only": ""
      "do-not-print": ""
      language: ""
      "ly-version": ""
      includepaths: "./"
      "write-headers": ""
      debug: false
      showfailed: false
      papersize: ""
      paperwidth: 0
      paperheight: 0
      "extra-top-margin": 0
      "extra-bottom-margin": 0
      "print-page-number": false
      "first-page-number": ""
      "print-first-page-number": true
      fix_badly_cropped_staffgroup_brackets: false
      include_before_body: ""
      include_after_body: ""
      include_header: ""
      include_footer: ""
      tmpdir: "tmp-ly"
      program: "lilypond"
      converter: "scoretk"
      systemspacing: "12pt"
      inline: false
      fullpage: false
      "force-compilation": false
    for name, default in pairs expected
      declaration = declarations["lilypond." .. name]
      assert.is_not_nil declaration, "réglage lilypond.#{name}"
      assert.same default, declaration.default, "défaut de lilypond.#{name}"

  it "déclare les alias avec leur défaut", ->
    declarations = SILE.settings.declarations
    assert.equal 0, declarations["lilypond.linewidth"].default
    assert.equal 0, declarations["lilypond.inlinestaffsize"].default
    assert.equal 0, declarations["lilypond.noindent"].default
    assert.is_false declarations["lilypond.nofragment"].default
    assert.is_false declarations["lilypond.norelative"].default
    assert.is_false declarations["lilypond.noragged-right"].default
    assert.equal "0.4in", declarations["lilypond.exampleindent"].default
    assert.is_false declarations["lilypond.nocache"].default
    assert.is_false declarations["lilypond.nofix_badly_cropped_staffgroup_brackets"].default

  it "les hooks d'alias reportent la valeur sur l'option canonique", ->
    SILE.settings\set("lilypond.linewidth", "42pt")
    assert.equal "42pt", SILE.settings\get("lilypond.line-width")
    SILE.settings\set("lilypond.nocache", true)
    assert.is_true SILE.settings\get("lilypond.force-compilation")
    SILE.settings\set("lilypond.noindent", true)
    assert.equal 0, SILE.settings\get("lilypond.indent")
    SILE.settings\set("lilypond.nofragment", true)
    assert.is_false SILE.settings\get("lilypond.fragment")

  it "résout les défauts d'une commande", ->
    opts = T.resolveOptions {}, "command"
    assert.equal "inline", opts.insert
    assert.is_false opts.fullpage
    assert.near 13.3333, opts.staffsize, 1e-4
    assert.equal 400, opts.linewidth
    assert.equal 0, opts.indent
    assert.is_nil opts.raggedright
    assert.equal 0, opts.systemcount
    assert.is_false opts.quote
    assert.equal 0, opts.leftoffset
    assert.equal "center", opts.valign
    assert.is_true opts.autoindent
    assert.equal "crop", opts.fullpagealign
    assert.is_nil opts.fragment
    assert.is_false opts.relative
    assert.is_false opts.passfonts
    assert.equal "", opts.fontrm
    assert.equal "", opts.fontsf
    assert.equal "", opts.fonttt
    assert.equal "", opts.language
    assert.equal "", opts.lyversion
    assert.same { "./" }, opts.includepaths
    assert.equal "tmp-ly", opts.tmpdir
    assert.equal "lilypond", opts.program
    assert.equal "scoretk", opts.converter
    assert.equal "glue", opts.systemspacing.type
    assert.equal 12, opts.systemspacing\tonumber()
    assert.is_false opts.nocache
    assert.is_false opts.printpagenumber
    assert.is_true opts.printfirstpagenumber
    assert.is_nil opts.includeHeader
    assert.is_nil opts.includeFooter
    assert.is_nil opts.includeBefore
    assert.is_nil opts.includeAfter

  it "garde insert=systems pour un fichier", ->
    opts = T.resolveOptions {}, "file"
    assert.equal "systems", opts.insert
    assert.is_false opts.fullpage
    assert.near 20, opts.staffsize, 1e-6

describe "resolveOptions : insertion", ->
  it "accepte les insertions explicites", ->
    assert.equal "systems", T.resolveOptions({ insert: "systems" }, "command").insert
    opts = T.resolveOptions { insert: "fullpage" }, "command"
    assert.equal "fullpage", opts.insert
    assert.is_true opts.fullpage
    assert.equal "inline", T.resolveOptions({ insert: "inline" }, "file").insert

  it "inline et fullpage sont des raccourcis, fullpage gagne", ->
    assert.equal "inline", T.resolveOptions({ inline: true }, "command").insert
    assert.equal "inline", T.resolveOptions({ insert: "systems", inline: true }, "command").insert
    assert.equal "fullpage", T.resolveOptions({ inline: true, fullpage: true }, "command").insert

  it "bare-inline implique nostaff", ->
    opts = T.resolveOptions { insert: "bare-inline" }, "file"
    assert.equal "bare-inline", opts.insert
    assert.is_true opts.nostaff
    assert.is_true opts.nostaffsymbol
    assert.is_true opts.notimesig
    assert.is_true opts.noclef

describe "resolveOptions : affichage de la portée", ->
  it "notime active notimesig et notiming", ->
    opts = T.resolveOptions { notime: true }, "file"
    assert.is_true opts.notimesig
    assert.is_true opts.notiming

  it "nostaff active nostaffsymbol, notimesig et noclef sans notiming", ->
    opts = T.resolveOptions { nostaff: true }, "file"
    assert.is_true opts.nostaffsymbol
    assert.is_true opts.notimesig
    assert.is_true opts.noclef
    assert.is_false opts.notiming

describe "resolveOptions : dimensions", ->
  it "staffsize explicite, et division par 1,5 en ligne", ->
    assert.equal 10, T.resolveOptions({ staffsize: "10pt" }, "file").staffsize
    assert.near 6.6667, T.resolveOptions({ staffsize: "10pt", inline: true }, "file").staffsize, 1e-3
    assert.equal 30, T.resolveOptions({ staffsize: "10pt", inline: true, ["inline-staffsize"]: "30pt" }, "file").staffsize
    assert.equal 24, T.resolveOptions({ inlinestaffsize: "24pt", inline: true }, "file").staffsize

  it "staffsize 0 suit la taille de police courante", ->
    SILE.settings\set("font.size", 9)
    opts = T.resolveOptions {}, "file"
    assert.near 15, opts.staffsize, 1e-6

  it "line-width explicite ou alias, sinon largeur du cadre", ->
    assert.equal 200, T.resolveOptions({ ["line-width"]: "200pt" }, "file").linewidth
    assert.equal 123, T.resolveOptions({ linewidth: "123pt" }, "file").linewidth
    SILE.typesetter.frame = nil
    assert.equal 400, T.resolveOptions({}, "file").linewidth

  it "ragged-right : default et vide ne produisent rien", ->
    assert.is_nil T.resolveOptions({}, "file").raggedright
    assert.is_nil T.resolveOptions({ ["ragged-right"]: "default" }, "file").raggedright
    assert.is_nil T.resolveOptions({ ["ragged-right"]: "" }, "file").raggedright
    assert.is_true T.resolveOptions({ ["ragged-right"]: "true" }, "file").raggedright
    assert.is_false T.resolveOptions({ ["ragged-right"]: "false" }, "file").raggedright
    assert.is_false T.resolveOptions({ ["noragged-right"]: true }, "file").raggedright
    assert.is_nil T.resolveOptions({ ["noragged-right"]: false }, "file").raggedright

  it "system-count est un entier", ->
    assert.equal 0, T.resolveOptions({}, "file").systemcount
    assert.equal 3, T.resolveOptions({ ["system-count"]: "3" }, "file").systemcount
    ok = pcall -> T.resolveOptions { ["system-count"]: "trois" }, "file"
    assert.is_false ok

  it "quote retire les gutters de la largeur et décale à gauche", ->
    opts = T.resolveOptions { quote: true, gutter: "10pt" }, "file"
    assert.is_true opts.quote
    assert.equal 10, opts.leftoffset
    assert.equal 380, opts.linewidth
    opts = T.resolveOptions { quote: true, gutter: "10pt", leftgutter: "5pt", rightgutter: "7pt" }, "file"
    assert.equal 5, opts.leftoffset
    assert.equal 388, opts.linewidth
    opts = T.resolveOptions { quote: true }, "file"
    assert.equal 28.8, opts.leftoffset
    assert.near 342.4, opts.linewidth, 1e-9
    opts = T.resolveOptions { quote: false, gutter: "10pt" }, "file"
    assert.is_false opts.quote
    assert.equal 0, opts.leftoffset
    assert.equal 400, opts.linewidth

  it "hpadding et voffset sont des mesures", ->
    opts = T.resolveOptions { hpadding: "3pt", voffset: "2pt" }, "file"
    assert.equal 3, opts.hpadding
    assert.equal 2, opts.voffset

  it "valign et autoindent", ->
    assert.equal "top", T.resolveOptions({ valign: "top" }, "file").valign
    assert.is_false T.resolveOptions({ autoindent: false }, "file").autoindent

  it "fullpagealign n'accepte que crop", ->
    assert.equal "crop", T.resolveOptions({}, "file").fullpagealign
    opts = T.resolveOptions { fullpagealign: "staffline" }, "file"
    assert.equal "crop", opts.fullpagealign
    assert.same { "fullpagealign=staffline is not implemented under SILE; using crop." }, warnings

describe "resolveOptions : fragment et relative", ->
  it "fragment suit le type de commande", ->
    assert.is_nil T.resolveOptions({}, "command").fragment
    assert.is_nil T.resolveOptions({}, "file").fragment
    assert.is_true T.resolveOptions({ fragment: "true" }, "file").fragment
    assert.is_false T.resolveOptions({ fragment: "false" }, "file").fragment
    assert.is_false T.resolveOptions({ nofragment: true }, "file").fragment
    assert.is_nil T.resolveOptions({ fragment: "default" }, "file").fragment

  it "relative normalise les nombres et les booléens", ->
    assert.is_false T.resolveOptions({}, "file").relative
    assert.equal 1, T.resolveOptions({ relative: true }, "file").relative
    assert.equal 1, T.resolveOptions({ relative: "true" }, "file").relative
    assert.equal 2, T.resolveOptions({ relative: "2" }, "file").relative
    assert.equal -1, T.resolveOptions({ relative: "-1" }, "file").relative
    assert.equal 1, T.resolveOptions({ relative: "x" }, "file").relative
    assert.is_false T.resolveOptions({ relative: "false" }, "file").relative
    assert.is_false T.resolveOptions({ norelative: true }, "file").relative

describe "resolveOptions : polices", ->
  it "par défaut, aucune police n'est transmise", ->
    opts = T.resolveOptions {}, "file"
    assert.is_false opts.passfonts
    assert.equal "", opts.fontrm
    assert.equal "", opts.fontsf
    assert.equal "", opts.fonttt

  it "current-font-as-main utilise la police courante", ->
    opts = T.resolveOptions { ["current-font"]: "Mine", ["current-font-as-main"]: true }, "file"
    assert.is_true opts.passfonts
    assert.equal "Mine", opts.fontrm
    assert.equal "Mine", opts.fontsf
    assert.equal "Mine", opts.fonttt

  it "pass-fonts transmet la police du document", ->
    opts = T.resolveOptions { ["pass-fonts"]: true }, "file"
    assert.is_true opts.passfonts
    assert.equal "TestFont", opts.fontrm
    assert.equal "TestFont", opts.fontsf
    assert.equal "TestFont", opts.fonttt

  it "rmfamily, sffamily et ttfamily se complètent", ->
    opts = T.resolveOptions { rmfamily: "RM" }, "file"
    assert.equal "RM", opts.fontrm
    assert.equal "RM", opts.fontsf
    assert.equal "RM", opts.fonttt
    opts = T.resolveOptions { sffamily: "SF" }, "file"
    assert.equal "TestFont", opts.fontrm
    assert.equal "SF", opts.fontsf
    assert.equal "TestFont", opts.fonttt
    opts = T.resolveOptions { ttfamily: "TT" }, "file"
    assert.equal "TestFont", opts.fontrm
    assert.equal "TestFont", opts.fontsf
    assert.equal "TT", opts.fonttt

  it "une famille explicite n'est pas écrasée par current-font-as-main", ->
    opts = T.resolveOptions { ["current-font"]: "Mine", ["current-font-as-main"]: true, rmfamily: "RM" }, "file"
    assert.equal "RM", opts.fontrm

describe "resolveOptions : chemins et inclusions", ->
  it "includepaths est une liste séparée par des virgules", ->
    assert.same { "./" }, T.resolveOptions({}, "file").includepaths
    assert.same { "a", "b" }, T.resolveOptions({ includepaths: "a,b" }, "file").includepaths
    assert.same { "a", "b" }, T.resolveOptions({ includepaths: " a , , b " }, "file").includepaths
    home = os.getenv("HOME") or ""
    assert.same { "a", home .. "/x" }, T.resolveOptions({ includepaths: "a, ~/x" }, "file").includepaths

  it "les fichiers include sont optionnels, 'false' aussi", ->
    opts = T.resolveOptions {
      include_header: "h.ily"
      include_footer: "f.ily"
      include_before_body: "b.ily"
      include_after_body: "a.ily"
    }, "file"
    assert.equal "h.ily", opts.includeHeader
    assert.equal "f.ily", opts.includeFooter
    assert.equal "b.ily", opts.includeBefore
    assert.equal "a.ily", opts.includeAfter
    opts = T.resolveOptions { include_header: "false", include_footer: "" }, "file"
    assert.is_nil opts.includeHeader
    assert.is_nil opts.includeFooter

  it "langue et version LilyPond", ->
    opts = T.resolveOptions { language: "english", ["ly-version"]: "2.24.0" }, "file"
    assert.equal "english", opts.language
    assert.equal "2.24.0", opts.lyversion

describe "resolveOptions : divers", ->
  it "transmet les options de fichier et de page", ->
    opts = T.resolveOptions {
      ["write-headers"]: "hdr"
      debug: true
      showfailed: true
      ["print-only"]: "1,2"
      ["do-not-print"]: "2"
      papersize: "a5"
      paperwidth: "100pt"
      paperheight: "200pt"
      ["extra-top-margin"]: "3pt"
      ["extra-bottom-margin"]: "4pt"
      ["print-page-number"]: true
      ["first-page-number"]: "5"
      ["print-first-page-number"]: false
      fix_badly_cropped_staffgroup_brackets: true
      tmpdir: "cache"
      program: "lp"
      converter: "abc2ly"
    }, "file"
    assert.equal "hdr", opts.writeheaders
    assert.is_true opts.debug
    assert.is_true opts.showfailed
    assert.equal "1,2", opts.printonly
    assert.equal "2", opts.donotprint
    assert.equal "a5", opts.papersize
    assert.equal 100, opts.paperwidth
    assert.equal 200, opts.paperheight
    assert.equal 3, opts.extratop
    assert.equal 4, opts.extrabottom
    assert.is_true opts.printpagenumber
    assert.equal "5", opts.firstpagenumber
    assert.is_false opts.printfirstpagenumber
    assert.is_true opts.fixbrackets
    assert.equal "cache", opts.tmpdir
    assert.equal "lp", opts.program
    assert.equal "abc2ly", opts.converter

  it "force-compilation et son alias nocache", ->
    assert.is_true T.resolveOptions({ ["force-compilation"]: true }, "file").nocache
    assert.is_true T.resolveOptions({ nocache: true }, "file").nocache
    assert.is_false T.resolveOptions({}, "file").nocache

  it "format et type ne sont pas des options du paquet", ->
    T.resolveOptions { format: "abc", type: "music" }, "file"
    assert.same {}, warnings

  it "une option inconnue avertit et est ignorée", ->
    opts = T.resolveOptions { foo: "bar" }, "file"
    assert.same { "Unknown LilyPond option: foo" }, warnings
    assert.is_nil opts.foo
