-- Petits utilitaires purs : hash, versions, listes, sélection, échappement.
T = pkg._internals

before_each ->
  reset!

describe "shellquote", ->
  it "entoure de quotes simples", ->
    assert.equal "'abc'", T.shellquote "abc"
    assert.equal "'a b'", T.shellquote "a b"
    assert.equal "''", T.shellquote ""

  it "convertit en chaîne", ->
    assert.equal "'42'", T.shellquote 42

  it "échappe les quotes simples", ->
    assert.equal [['a'\''b']], T.shellquote "a'b"
    assert.equal [[''\''']], T.shellquote "'"

  it "préserve les autres caractères", ->
    assert.equal [['a"b']], T.shellquote 'a"b'
    assert.equal [['a
b']], T.shellquote "a\nb"

describe "hashString", ->
  it "est déterministe", ->
    assert.equal T.hashString("abc"), T.hashString("abc")

  it "donne des valeurs connues", ->
    assert.equal "0000150500000000", T.hashString ""
    assert.equal "0b885c8b3025f862", T.hashString "abc"
    assert.equal "7c93ee0bd1ba203e", T.hashString "abc "

  it "distingue deux contenus différents", ->
    assert.is_not.equal T.hashString("abc"), T.hashString("abd")
    assert.is_not.equal T.hashString(""), T.hashString(" ")

  it "produit 16 chiffres hexadécimaux", ->
    for input in *{ "", "a", "\\version \"2.24.0\"", "é" }
      hash = T.hashString input
      assert.equal 16, #hash
      assert.is_truthy hash\match "^%x+$"

describe "versionAtLeast", ->
  it "suppose une version récente quand elle est inconnue", ->
    assert.is_true T.versionAtLeast nil, 2, 25, 6

  it "compare les composantes", ->
    assert.is_true T.versionAtLeast { 2, 25, 4 }, 2, 25, 4
    assert.is_false T.versionAtLeast { 2, 25, 4 }, 2, 25, 6
    assert.is_true T.versionAtLeast { 2, 25, 6 }, 2, 25, 4
    assert.is_true T.versionAtLeast { 2, 26, 0 }, 2, 25, 6
    assert.is_false T.versionAtLeast { 2, 24, 10 }, 2, 25, 4
    assert.is_true T.versionAtLeast { 3, 0, 0 }, 2, 99, 99
    assert.is_false T.versionAtLeast { 2, 24, 99 }, 3, 0, 0

  it "traite les composantes manquantes comme zéro", ->
    assert.is_true T.versionAtLeast { 2, 25 }, 2, 25, 0
    assert.is_false T.versionAtLeast { 2, 25 }, 2, 25, 1
    assert.is_true T.versionAtLeast { 2, 25, 5 }, 2, 25
    assert.is_false T.versionAtLeast { 2 }, 2, 0, 1
    assert.is_true T.versionAtLeast { 2, 24, 0 }, 2, 24
    assert.is_true T.versionAtLeast { 2, 24 }, 2, 24

describe "expandHome", ->
  it "développe le tilde initial", ->
    home = os.getenv("HOME") or ""
    assert.equal home .. "/x", T.expandHome "~/x"
    assert.equal home, T.expandHome "~"
    assert.equal home .. "user/x", T.expandHome "~user/x"

  it "laisse les autres chemins intacts", ->
    assert.equal "/abs/path", T.expandHome "/abs/path"
    assert.equal "a~/b", T.expandHome "a~/b"
    assert.equal "", T.expandHome ""

describe "splitList", ->
  it "découpe sur les virgules et nettoie les espaces", ->
    assert.same { "a", "b" }, T.splitList "a,b"
    assert.same { "a", "b" }, T.splitList " a , b "
    assert.same { "a b" }, T.splitList "a b"

  it "ignore les éléments vides", ->
    assert.same { "a", "b" }, T.splitList "a,,b,"
    assert.same {}, T.splitList ""
    assert.same {}, T.splitList ",,,"

  it "convertit en chaîne", ->
    assert.same { "12" }, T.splitList 12

  it "développe le tilde de chaque élément", ->
    home = os.getenv("HOME") or ""
    assert.same { home .. "/x", "/abs" }, T.splitList "~/x, /abs"

describe "parseSelection", ->
  it "lit les numéros simples", ->
    assert.same { 1, 3 }, T.parseSelection "1,3", 5
    assert.same { 0 }, T.parseSelection "0", 5
    assert.same { 1, 1 }, T.parseSelection "1,1", 5

  it "lit les plages croissantes et décroissantes", ->
    assert.same { 1, 2, 3 }, T.parseSelection "1-3", 5
    assert.same { 3, 2, 1 }, T.parseSelection "3-1", 5
    assert.same { 5, 4, 3, 2 }, T.parseSelection "5-2", 5
    assert.same { 1 }, T.parseSelection "1-1", 5

  it "une plage ouverte va jusqu'au nombre d'éléments", ->
    assert.same { 2, 3, 4, 5 }, T.parseSelection "2-", 5
    assert.same { 2, 3, 4 }, T.parseSelection "2-4", 2
    assert.same { 2 }, T.parseSelection "2-", 2

  it "ignore les espaces", ->
    assert.same { 1, 2, 3 }, T.parseSelection " 1 , 2-3 ", 5

  it "ignore les éléments vides", ->
    assert.same { 1, 2 }, T.parseSelection "1, ,2", 5
    assert.same {}, warnings

  it "accepte les doublons et l'ordre donné", ->
    assert.same { 3, 1, 2, 2 }, T.parseSelection "3, 1, 2, 2-2", 5

  it "renvoie une liste vide pour une sélection vide", ->
    assert.same {}, T.parseSelection "", 5
    assert.same {}, warnings

  it "avertit et ignore un élément invalide", ->
    assert.same {}, T.parseSelection "abc", 5
    assert.same { "Invalid system/page selection: abc" }, warnings
    reset!
    assert.same { 1 }, T.parseSelection "1,abc", 5
    assert.same { "Invalid system/page selection: abc" }, warnings

describe "package._internals", ->
  it "expose toutes les fonctions attendues", ->
    for name in *{
      "shellquote", "hashString", "versionAtLeast", "splitList", "expandHome"
      "astToSource", "parseSelection", "optionEnabled", "normalizeOption"
      "resolveOptions", "formatFromPath", "commentOutBlocks", "filterNameAssignment"
      "neutralizeConvertedCode", "sourcePrefix", "lilypondSource", "prepareCode"
      "layoutBlock", "fontsBlock"
    }
      assert.equal "function", type(T[name]), name
