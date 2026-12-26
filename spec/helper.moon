-- Doublures minimales de SILE pour tester packages/lilypond/init.lua hors de
-- SILE : aucun processus externe n'est lancé (os.execute est intercepté),
-- aucune police ni mise en page réelle n'est nécessaire.
--
-- Les types measurement/length/glue reproduisent les unités absolues de SILE
-- (1in = 72pt, etc.). `ex` est approximé à la moitié de `em` : les tests
-- n'assertent jamais de valeur qui en dépende.

Class = require "pl.class"
pl = { class: Class }
_G.pl = pl
lfs = require "lfs"

-- Types ---------------------------------------------------------------------

parseMeasurement = (value) ->
  if type(value) == "number"
    return value, "pt"
  amount, unit = tostring(value)\match("^%s*([%-%d%.]+)%s*([%a%%]*)%s*$")
  assert amount, "mesure illisible : #{value}"
  unit = "pt" if unit == ""
  return tonumber(amount), unit

fontSizeSetting = ->
  value = SILE.settings\get("font.size")
  return value if type(value) == "number"
  amount, unit = parseMeasurement(value)
  switch unit
    when "pt" then amount
    when "in" then amount * 72
    when "mm" then amount * 2.8346457
    when "cm" then amount * 28.346457
    else error "font.size doit être absolu dans la doublure (reçu #{value})"

unitValue = (unit) ->
  switch unit
    when "pt" then 1
    when "in" then 72
    when "mm" then 2.8346457
    when "cm" then 28.346457
    when "em" then fontSizeSetting()
    when "ex" then fontSizeSetting() / 2 -- approximation, jamais assertée
    else error "unité non gérée par la doublure : #{unit}"

Measure = {}
Measure.__index = Measure
Measure.tonumber = (self) -> self.amount * unitValue(self.unit)
Measure.__tostring = (self) -> "#{self.amount}#{self.unit}"

newMeasure = (kind, value) ->
  if type(value) == "table" and value.tonumber
    return setmetatable { type: kind, amount: value\tonumber(), unit: "pt" }, Measure
  amount, unit = parseMeasurement(value)
  setmetatable { type: kind, amount: amount, unit: unit }, Measure

-- Utilitaires SILE (SU) -----------------------------------------------------

warnings = {}

SU =
  type: (value) ->
    t = type(value)
    if t == "number"
      return math.floor(value) == value and "integer" or "number"
    if t == "table" and value.type
      return value.type
    return t
  boolean: (value, default) ->
    return false if value == false or value == "false" or value == "no"
    return true if value == true or value == "true" or value == "yes"
    return default == true if value == nil or value == ""
    error "Expecting a boolean value but got '#{value}'"
  cast: (wantedType, value) ->
    wanted = wantedType\lower()
    actual = SU.type(value)
    return value if actual and wanted\match(actual)
    if wanted\match("length")
      return newMeasure("length", value)
    if wanted\match("measurement")
      return newMeasure("measurement", value)
    if wanted\match("vglue")
      return newMeasure("glue", value)
    if wanted\match("integer") or wanted\match("number")
      number = type(value) == "table" and value\tonumber() or tonumber(value)
      error("Cannot cast '#{value}' to #{wantedType}") unless number
      return number
    error "Cannot cast to unrecognized type #{wantedType}"
  error: (message) -> error(message, 0)
  warn: (message) ->
    warnings[#warnings + 1] = message
    return

-- Réglages (SILE.settings) --------------------------------------------------

settingsValues = {}
settingsDeclarations = {}

settings =
  declarations: settingsDeclarations
  get: (self, name) ->
    value = settingsValues[name]
    return value if value ~= nil
    declaration = settingsDeclarations[name]
    return declaration.default if declaration
    return nil
  set: (self, name, value) ->
    declaration = settingsDeclarations[name]
    declaration.hook(value) if declaration and declaration.hook
    settingsValues[name] = value
    return
  declare: (self, spec) ->
    settingsDeclarations[spec.parameter] = spec
    settingsValues[spec.parameter] = spec.default if settingsValues[spec.parameter] == nil
    return

-- Typesetter ----------------------------------------------------------------

defaultFrame =
  getLineWidth: -> newMeasure("length", 400)
  getTargetLength: -> newMeasure("length", 600)
  advanceWritingDirection: (self, width) -> advancedWidths[#advancedWidths + 1] = width

types =
  measurement: (value) -> newMeasure("measurement", value)
  length: (value) -> newMeasure("length", value)
  node:
    vglue: (value) -> newMeasure("glue", value)
    penalty: (value) -> value

typesetterCalls = {}
advancedWidths = {}
recordTypesetter = (name, value) ->
  typesetterCalls[#typesetterCalls + 1] = { name: name, value: value }
  return

typesetter =
  frame: defaultFrame
  leaveHmode: (self) -> recordTypesetter "leaveHmode"
  pushGlue: (self, glue) -> recordTypesetter "pushGlue", glue
  pushVglue: (self, glue) -> recordTypesetter "pushVglue", glue
  pushHbox: (self, box) -> recordTypesetter "pushHbox", box
  pushVpenalty: (self, penalty) -> recordTypesetter "pushVpenalty", penalty
  typeset: (self, text) -> recordTypesetter "typeset", text

imageSize = { width: nil, height: nil }
defaultGetImageSize = (self, src, number) -> return imageSize.width, imageSize.height

calls = {}
resolvedFiles = {}

SILE =
  settings: settings
  types: types
  typesetter: typesetter
  outputter: { getImageSize: defaultGetImageSize }
  scratch: {}
  Commands: {}
  call: (name, options, content) ->
    calls[#calls + 1] = { name: name, options: options, content: content }
    -- Comme SILE, une commande exécute son contenu quand c'est une fonction
    -- (c'est ce que fait \raise avec l'image).
    content() if type(content) == "function"
    return
  resolveFile: (path) ->
    return resolvedFiles[path] if resolvedFiles[path]
    return path if lfs.attributes(path, "mode")
    return nil

-- Processus externes : os.execute est intercepté ----------------------------

shellCommands = {}
versionOutputs = {}
-- Sorties de cksum par programme ; à défaut, la commande échoue.
checksumOutputs = {}
-- Comportement des commandes non-version, réglé par les specs qui testent
-- compile (aucun processus n'est réellement lancé).
external = { handler: nil }

os.execute = (cmd) ->
  shellCommands[#shellCommands + 1] = cmd
  program = cmd\match("^'([^']+)' %-%-version")
  if program and versionOutputs[program] ~= nil
    tmp = cmd\match("> '([^']*)'")
    if tmp
      file = io.open(tmp, "w")
      if file
        file\write(versionOutputs[program])
        file\close()
    return true
  program = cmd\match("^cksum < \"%$%(command %-v '([^']+)'%)\"")
  if program
    if checksumOutputs[program] == nil
      return false
    tmp = cmd\match("> '([^']*)'")
    file = io.open(tmp, "w")
    file\write(checksumOutputs[program])
    file\close()
    return true
  if external.handler
    return external.handler(cmd)
  error("Commande externe inattendue dans un test unitaire : " .. cmd)

-- Paquet --------------------------------------------------------------------

registeredCommands = {}
rawHandlers = {}
loadedPackages = {}
initializedWith = {}

-- Classe (et non simple table) : pl.class(base) dans init.lua doit créer une
-- sous-classe, pas muter `base` (sinon package._init se réappellerait).
base = pl.class()
base._init = (self, options) ->
  initializedWith[#initializedWith + 1] = options
base.loadPackage = (self, name) ->
  loadedPackages[#loadedPackages + 1] = name
  return
base.registerCommand = (self, name, fn, description) ->
  registeredCommands[name] = fn
  return
base.registerRawHandler = (self, name, fn) ->
  rawHandlers[name] = fn
  return

package.loaded["packages.base"] = base

_G.SILE = SILE
_G.SU = SU

-- Charger explicitement l'artefact Lua (init.lua) : le loader MoonScript de
-- busted trouverait sinon init.moon avant le searcher Lua, et les tests ne
-- vérifieraient pas le fichier commité.
loadPackageLua = assert loadfile "packages/lilypond/init.lua"
pkg = loadPackageLua()
package.loaded["packages.lilypond.init"] = pkg
pkg\declareSettings()

-- Réinitialisation entre deux tests ------------------------------------------

clear = (list) ->
  for i = #list, 1, -1
    list[i] = nil
  return

-- Supprime récursivement un chemin (fichier ou répertoire).
removeTree = (path) ->
  mode = lfs.attributes path, "mode"
  if mode == "directory"
    for name in lfs.dir path
      unless name == "." or name == ".."
        removeTree path .. "/" .. name
    lfs.rmdir path
  elseif mode then
    os.remove path
  return

-- Exécute fn en faisant échouer io.open sur les chemins qui matchent pattern.
withFailedOpen = (pattern, fn) ->
  realOpen = io.open
  io.open = (path, mode) ->
    if tostring(path)\match pattern
      return nil, "échec injecté"
    return realOpen path, mode
  ok, err = pcall fn
  io.open = realOpen
  return ok, err

reset = ->
  clear warnings
  clear calls
  clear shellCommands
  clear typesetterCalls
  clear advancedWidths
  clear loadedPackages
  clear initializedWith
  for name in pairs resolvedFiles
    resolvedFiles[name] = nil
  for program in pairs versionOutputs
    versionOutputs[program] = nil
  for program in pairs checksumOutputs
    checksumOutputs[program] = nil
  for name in pairs settingsValues
    settingsValues[name] = nil
  settingsValues["font.size"] = 12
  settingsValues["font.family"] = "TestFont"
  settingsValues["document.baselineskip"] = { height: newMeasure("length", 12) }
  for name, declaration in pairs settingsDeclarations
    settingsValues[name] = declaration.default
  typesetter.frame = defaultFrame
  imageSize.width = nil
  imageSize.height = nil
  SILE.outputter.getImageSize = defaultGetImageSize
  SILE.scratch = {}
  SILE.Commands = {}
  external.handler = nil
  return

reset!

-- Globals pour les specs (busted isole chaque fichier).
_G.pl = pl
_G.SILE = SILE
_G.SU = SU
_G.pkg = pkg
_G.warnings = warnings
_G.reset = reset
_G.registeredCommands = registeredCommands
_G.rawHandlers = rawHandlers
_G.shellCommands = shellCommands
_G.versionOutputs = versionOutputs
_G.checksumOutputs = checksumOutputs
_G.external = external
_G.calls = calls
_G.typesetterCalls = typesetterCalls
_G.advancedWidths = advancedWidths
_G.imageSize = imageSize
_G.loadedPackages = loadedPackages
_G.initializedWith = initializedWith
_G.resolvedFiles = resolvedFiles
_G.removeTree = removeTree
_G.withFailedOpen = withFailedOpen
