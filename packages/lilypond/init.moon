-- LilyPond package for SILE.
--
-- Integrates LilyPond music in a SILE document, in the spirit of lyluatex
-- for LuaLaTeX, but without any TeX dependency.
--
-- Main commands:
--   \lilypond[options]{code}
--   \begin[options]{lilypond} ... \end{lilypond}
--   \lilypondfile[options]{path.ly}
--   \musicfile[options]{path.abc|mei|musicxml|...}
--   \begin[type=music, format=abc|mei|musicxml|mscx|ly]{raw} ... \end{raw}
--   \abc{code}
--   \lilypondsetup[options]
--
-- Other music formats (ABC, MEI, MusicXML, MXL, MIDI, MuseScore) are first
-- converted to LilyPond by scoretk (or, optionally, by LilyPond's own
-- abc2ly/musicxml2ly/midi2ly), then handled like LilyPond code.
--
-- The LilyPond code is compiled to one PDF per system (or per page with
-- insert=fullpage), then each PDF is inserted as an image.

base = require "packages.base"
lfs = require "lfs"

package = pl.class(base)
package._name = "lilypond"

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

shellquote = (str) ->
  str = tostring(str)
  "'" .. str\gsub("'", "'\\''") .. "'"

fileExists = (path) ->
  lfs.attributes(path, "mode") == "file"

-- Current font size in points, whether it was set as a plain number or as a
-- measurement (e.g. by \font[size=12pt]{...}).
currentFontSize = ->
  SILE.types.measurement(SILE.settings\get("font.size"))\tonumber()

dirExists = (path) ->
  lfs.attributes(path, "mode") == "directory"

ensureDir = (path) ->
  if dirExists(path) then return
  parent = path\match("^(.*)/[^/]+$")
  if parent and parent ~= "" and parent ~= path
    ensureDir(parent)
  ok, err = lfs.mkdir(path)
  if not ok and not dirExists(path)
    SU.error("Could not create directory " .. path .. ": " .. tostring(err))
  return

-- Pure Lua 32-bit hashes (two of them, concatenated). Good enough for a
-- content-addressed cache key; no external dependency needed.
hashString = (str) ->
  h1, h2 = 5381, 0
  for i = 1, #str
    byte = str\byte(i)
    h1 = (h1 * 33 + byte) % 4294967296
    h2 = (byte + h2 * 65599) % 4294967296
  string.format("%08x%08x", h1, h2)

runCommand = (cmd) ->
  -- os.execute gives a reliable exit status (LuaJIT's io.popen:close always
  -- reports success), so capture the output through a temporary file.
  tmp = os.tmpname()
  status = os.execute(cmd .. " > " .. shellquote(tmp) .. " 2>&1")
  file = io.open(tmp, "r")
  output = file and file\read("*a") or ""
  if file then file\close()
  os.remove(tmp)
  success = nil
  if status == true
    success = true
  elseif type(status) == "number"
    code = status
    if code >= 256 then code = math.floor(code / 256)
    success = (code == 0)
  else
    success = false
  return success, output

-- Version of the LilyPond program, cached: the generated preamble depends on
-- it (fonts, for instance).
lilypondVersions = {}
lilypondVersion = (program) ->
  if lilypondVersions[program] ~= nil
    return lilypondVersions[program] or nil
  ok, output = runCommand(shellquote(program) .. " --version")
  version = nil
  if ok
    major, minor, patch = output\match("GNU LilyPond%s+(%d+)%.(%d+)%.?(%d*)")
    if major
      version = { tonumber(major), tonumber(minor), tonumber(patch) or 0 }
  lilypondVersions[program] = version or false
  return version

versionAtLeast = (version, major, minor, patch) ->
  if not version then return true -- assume a current LilyPond when unknown
  for i, expected in ipairs({ major, minor, patch or 0 })
    actual = version[i] or 0
    if actual ~= expected then return actual > expected
  return true

-- Zero-width box used as a horizontal kern: it takes up room in the line
-- but draws nothing.
pushKern = (width) ->
  SILE.typesetter\pushHbox {
    width: SILE.types.length(width)
    height: SILE.types.length(0)
    depth: SILE.types.length(0)
    outputYourself: (node, typesetter, _) ->
      typesetter.frame\advanceWritingDirection(node.width)
      return
  }
  return

expandHome = (path) ->
  if path\sub(1, 1) == "~"
    return (os.getenv("HOME") or "") .. path\sub(2)
  return path

-- Comma-separated list (SILE option values keep braces out of the game; use
-- quotes for values containing commas).
splitList = (value) ->
  list = {}
  for item in tostring(value)\gmatch("[^,]+")
    item = item\match("^%s*(.-)%s*$")
    if item ~= "" then list[#list + 1] = expandHome(item)
  return list

locateFile = (path, includepaths) ->
  if fileExists(path) then return path
  for _, dir in ipairs(includepaths or {})
    candidate = dir\gsub("/$", "") .. "/" .. path
    if fileExists(candidate) then return candidate
  return SILE.resolveFile(path)
