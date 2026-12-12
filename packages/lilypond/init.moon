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

-- Serialize a SILE content AST back to something that looks like the
-- original LilyPond source. SILE parses the content of \lilypond{...} and
-- \begin{lilypond} as SIL, so commands, braced groups and text have to be
-- put back together. For fully literal code, use \lilypondfile or
-- \begin[type=lilypond]{raw}.
astToSource = (content) ->
  out = {}
  walk = nil
  walkChildren = (node) ->
    for i = 1, #node
      walk(node[i])
  walk = (node) ->
    if type(node) == "string"
      out[#out + 1] = node
    elseif type(node) == "table"
      if node.command
        if node.command == "raw"
          -- Raw passthrough block: its content is already literal.
          out[#out + 1] = node[1] or ""
        else
          out[#out + 1] = "\\" .. node.command
          if node.options
            keys = {}
            for k in pairs(node.options)
              keys[#keys + 1] = k
            table.sort(keys)
            opts = {}
            for _, k in ipairs(keys)
              v = node.options[k]
              if v == true
                opts[#opts + 1] = k
              else
                opts[#opts + 1] = k .. "=" .. tostring(v)
            if #opts > 0
              out[#out + 1] = "[" .. table.concat(opts, ",") .. "]"
          walkChildren(node)
      else
        -- A braced group. SILE usually flattens these, but another
        -- inputter may hand us an explicit group: preserve it.
        out[#out + 1] = "{"
        walkChildren(node)
        out[#out + 1] = "}"
    return
  -- The top-level content table carries the command name as metadata;
  -- only walk its children.
  walkChildren(content)
  return table.concat(out)

-- ---------------------------------------------------------------------------
-- LilyPond source preparation
-- ---------------------------------------------------------------------------

-- This reproduces what lilypond-book does: each system is written to its
-- own output file, so that SILE can flow them independently.
systemsPreamble = ->
  table.concat({
    "#(define default-toplevel-book-handler print-book-with-defaults-as-systems)",
    "#(define toplevel-book-handler",
    "  (lambda ( . rest)",
    "    (set! output-empty-score-list #f)",
    "    (apply print-book-with-defaults rest)))",
    "#(define toplevel-music-handler (lambda ( . rest) (apply collect-music-for-book rest)))",
    "#(define toplevel-score-handler (lambda ( . rest) (apply collect-scores-for-book rest)))",
    "#(define toplevel-text-handler (lambda ( . rest) (apply collect-scores-for-book rest)))",
    "#(set! output-empty-score-list #t)",
    "#(ly:set-option 'no-point-and-click)",
    "#(define inside-lilypond-book #t)",
    "#(define version-seen #t)",
    "#(ly:set-option 'use-paper-size-for-page #f)",
  }, "\n")

-- Staff display options: remove engravers or timing from the score.
layoutBlock = (opts) ->
  lines = {}
  if SU.boolean(opts.noclef)
    lines[#lines + 1] = '\\context { \\Staff \\remove "Clef_engraver" }'
  if SU.boolean(opts.notiming)
    lines[#lines + 1] = "\\context { \\Score timing = ##f }"
  if SU.boolean(opts.notimesig)
    lines[#lines + 1] = '\\context { \\Staff \\remove "Time_signature_engraver" }'
  if SU.boolean(opts.nostaffsymbol)
    lines[#lines + 1] = '\\context { \\Staff \\remove "Staff_symbol_engraver" }'
  if opts.fixbrackets
    lines[#lines + 1] = table.concat({
      "\\context {",
      "  \\Score",
      "  \\override SystemStartBracket.after-line-breaking =",
      "  #(lambda (grob)",
      "    (let ((Y-off (ly:grob-property grob 'Y-extent)))",
      "      (ly:grob-set-property! grob 'Y-extent",
      "        (cons (- (car Y-off) 1.7) (+ (cdr Y-off) 1.7)))))",
      "}",
    }, "\n  ")
  if #lines == 0 then return nil
  return "\\layout {\n  " .. table.concat(lines, "\n  ") .. "\n}"

-- Fonts of the document passed to LilyPond (text, lyrics, titles...).
fontsBlock = (opts) ->
  if not opts.passfonts then return nil
  rm, sf, tt = opts.fontrm, opts.fontsf, opts.fonttt
  version = lilypondVersion(opts.program)
  if versionAtLeast(version, 2, 25, 6)
    return table.concat({
      ('property-defaults.fonts.serif = "%s"')\format(rm),
      ('property-defaults.fonts.sans = "%s"')\format(sf),
      ('property-defaults.fonts.typewriter = "%s"')\format(tt),
    }, "\n")
  elseif versionAtLeast(version, 2, 25, 5)
    return table.concat({
      ('fonts.serif = "%s"')\format(rm),
      ('fonts.sans = "%s"')\format(sf),
      ('fonts.typewriter = "%s"')\format(tt),
    }, "\n")
  elseif versionAtLeast(version, 2, 25, 4)
    return table.concat({
      ('fonts.roman = "%s"')\format(rm),
      ('fonts.sans = "%s"')\format(sf),
      ('fonts.typewriter = "%s"')\format(tt),
    }, "\n")
  return ('#(define fonts (make-pango-font-tree "%s" "%s" "%s" (/ staff-height pt 20)))')\format(rm, sf, tt)

-- Current page number for LilyPond's first-page-number, when SILE has a
-- folio counter.
currentPageNumber = ->
  counters = SILE.scratch and SILE.scratch.counters
  folio = counters and counters.folio
  folio and folio.value or 1

-- Everything written before the user's code (preamble, paper, layout).
sourcePrefix = (opts, code) ->
  pieces = {}
  if opts.lyversion ~= ""
    pieces[#pieces + 1] = ('\\version "%s"')\format(opts.lyversion)
  if opts.language ~= ""
    pieces[#pieces + 1] = ('\\language "%s"')\format(opts.language)
  if opts.includeHeader
    pieces[#pieces + 1] = ('\\include "%s"')\format(opts.includeHeader)
  layout = layoutBlock(opts)
  fonts = fontsBlock(opts)
  pieces[#pieces + 1] = ("#(set-global-staff-size %s)")\format(opts.staffsize)
  if opts.fullpage
    paper = {}
    frame = SILE.typesetter.frame
    frameWidth = frame and frame\getLineWidth()\tonumber() or 400
    frameHeight = frame and frame\getTargetLength()\tonumber() or 600
    if opts.papersize ~= ""
      paper[#paper + 1] = ('#(set-paper-size "%s")')\format(opts.papersize)
    else
      pw = opts.paperwidth > 0 and opts.paperwidth or frameWidth
      ph = opts.paperheight > 0 and opts.paperheight or frameHeight
      paper[#paper + 1] = ("paper-width = %.4f\\pt")\format(pw)
      paper[#paper + 1] = ("paper-height = %.4f\\pt")\format(ph)
    paper[#paper + 1] = ("top-margin = %.4f\\pt")\format(opts.extratop)
    paper[#paper + 1] = ("bottom-margin = %.4f\\pt")\format(opts.extrabottom)
    paper[#paper + 1] = "print-page-number = ##" .. (opts.printpagenumber and "t" or "f")
    paper[#paper + 1] = "print-first-page-number = ##" .. (opts.printfirstpagenumber and "t" or "f")
    paper[#paper + 1] = "first-page-number = " .. (opts.firstpagenumber ~= "" and opts.firstpagenumber or tostring(currentPageNumber()))
    if opts.systemcount > 0
      paper[#paper + 1] = "system-count = " .. opts.systemcount
    if fonts then paper[#paper + 1] = fonts
    pieces[#pieces + 1] = "\\paper {\n  " .. table.concat(paper, "\n  ") .. "\n}"
  else
    pieces[#pieces + 1] = systemsPreamble()
    paper = {
      ("line-width = %.4f\\pt")\format(opts.linewidth),
      ("indent = %.4f\\pt")\format(opts.indent),
    }
    if opts.raggedright ~= nil
      paper[#paper + 1] = "ragged-right = ##" .. (opts.raggedright and "t" or "f")
    if opts.systemcount > 0
      paper[#paper + 1] = "system-count = " .. opts.systemcount
    if fonts then paper[#paper + 1] = fonts
    pieces[#pieces + 1] = "\\paper {\n  " .. table.concat(paper, "\n  ") .. "\n}"
  if layout then pieces[#pieces + 1] = layout
  -- A top-level \header before a \book applies to the implicit book that
  -- wraps it and may cause warnings; skip it when the user provides a book.
  if not opts.fullpage and not code\find("\\book", 1, true)
    pieces[#pieces + 1] = "\\header { tagline = ##f }"
  return table.concat(pieces, "\n") .. "\n"

lilypondSource = (code, opts) ->
  parts = { sourcePrefix(opts, code) }
  if opts.includeBefore
    parts[#parts + 1] = ('\\include "%s"')\format(opts.includeBefore)
  parts[#parts + 1] = code
  if opts.includeAfter
    parts[#parts + 1] = ('\\include "%s"')\format(opts.includeAfter)
  if opts.includeFooter
    parts[#parts + 1] = ('\\include "%s"')\format(opts.includeFooter)
  return table.concat(parts, "\n") .. "\n"

-- lyluatex's write-headers: export the generated preamble to a .ily file so
-- the score can be previewed in the layout of the document.
writeHeaders = (opts, inputFile) ->
  if opts.writeheaders == "" then return
  if not inputFile
    SU.warn("Ignoring 'write-headers' for non-file score.")
    return
  dest = opts.writeheaders
  path = nil
  if dest\match("%.[%w]+$")
    path = dest
  else
    local base
    base = inputFile\match("([^/]+)%.[^.]*$") or inputFile\match("([^/]+)$")
    path = dest\gsub("/$", "") .. "/" .. base .. "-lyluatex-headers.ily"
  ensureDir(path\match("^(.*)/[^/]+$") or ".")
  file = io.open(path, "w")
  if not file
    SU.warn("Could not write headers to " .. path)
    return
  file\write(sourcePrefix(opts, ""))
  file\close()
  return

-- ---------------------------------------------------------------------------
-- Other music formats (converted to LilyPond)
-- ---------------------------------------------------------------------------

-- Formats understood by \musicfile: the key is the name used in format=,
-- the value gives the file extension of the temporary input file and, when
-- LilyPond itself can convert the format, the LilyPond converter program.
MUSIC_FORMATS = {
  abc: { ext: "abc", lilypond: "abc2ly" }
  mei: { ext: "mei" }
  midi: { ext: "midi", lilypond: "midi2ly" }
  mscx: { ext: "mscx" }
  mscz: { ext: "mscz" }
  musicxml: { ext: "musicxml", lilypond: "musicxml2ly" }
  mxl: { ext: "mxl" }
  ly: { ext: "ly" }
}

EXTENSION_FORMATS = {
  abc: "abc"
  mei: "mei"
  mid: "midi"
  midi: "midi"
  mscx: "mscx"
  mscz: "mscz"
  musicxml: "musicxml"
  xml: "musicxml"
  mxl: "mxl"
  ly: "ly"
}

formatFromPath = (path) ->
  ext = path\match("%.([^./]+)$")
  ext and EXTENSION_FORMATS[ext\lower()] or nil

readFile = (path) ->
  resolved = SILE.resolveFile(path) or path
  file = io.open(resolved, "r")
  if not file
    SU.error("Could not open music file: " .. path)
  content = file\read("*a")
  file\close()
  return content, resolved

-- Version of a converter program, used in the conversion cache key: a new
-- scoretk build must not reuse the .ly files produced by the previous one.
converterVersions = {}
converterVersion = (program) ->
  if converterVersions[program] ~= nil
    return converterVersions[program]
  ok, output = runCommand(shellquote(program) .. " --version")
  version = ok and output\match("(%d+%.%d+%.%d+)") or "unknown"
  converterVersions[program] = version
  return version

-- Comment out a balanced block starting at `start` (position of the opening
-- text, whose first `{` is at `openpos`). Keeps line numbers by prefixing
-- every line with a LilyPond comment.
commentOutBlock = (code, startpos, openpos) ->
  depth = 0
  i = openpos
  while i <= #code
    char = code\sub(i, i)
    if char == "{"
      depth = depth + 1
    elseif char == "}"
      depth = depth - 1
      if depth == 0
        block = code\sub(startpos, i)
        return "% " .. block\gsub("\n", "\n%% "), i + 1
    i = i + 1
  return nil, nil

-- Bump when the neutralization below changes, so that cached converted
-- files from a previous version are not reused.
NEUTRALIZE_VERSION = 2

-- Comment out every balanced block matching `pattern` (a Lua pattern whose
-- match ends with the opening `{`).
commentOutBlocks = (code, pattern) ->
  out = {}
  pos = 1
  while true
    s, e = code\find(pattern, pos)
    if not s
      out[#out + 1] = code\sub(pos)
      break
    out[#out + 1] = code\sub(pos, s - 1)
    block, nextpos = commentOutBlock(code, s, e)
    if not block
      out[#out + 1] = code\sub(s)
      break
    out[#out + 1] = block
    pos = nextpos
  return table.concat(out)

-- Remove `key = "name"` when keep(name) is false.
filterNameAssignment = (code, key, keep) ->
  pattern = key .. "%s*=%s*\"([^\"]*)\""
  return code\gsub(pattern, (name) ->
    if keep(name) then return nil
    return ""
  )

-- scoretk (and musicxml2ly) write their own \paper block and staff size,
-- which would override the frame width and staff size set by this package.
-- They also invent instrument names and, for inline fragments, a title and
-- a time signature. Neutralize all of that in the converted code, without
-- touching the converters.
neutralizeConvertedCode = (code, opts, source) ->
  inline = opts.insert == "inline"
  code = commentOutBlocks(code, "\\paper%s*{")
  -- #(set-global-staff-size ...) would override our staff size too.
  code = code\gsub("#%(set%-global%-staff%-size%s+[%d%.]+%)", "")
  if inline
    -- An inline fragment is not a complete score: no title, no meter.
    code = commentOutBlocks(code, "\\header%s*{")
    code = code\gsub("\\time%s+%d+/%d+", "")
  -- Keep an instrument name only when it really appears in the source
  -- (e.g. a MusicXML part-name); scoretk's defaults ("Voix 1", "Staff 1")
  -- do not. Inline fragments never show instrument names.
  keep = (name) ->
    not inline and name ~= "" and source\find(name, 1, true) ~= nil
  code = filterNameAssignment(code, "instrumentName", keep)
  code = filterNameAssignment(code, "shortInstrumentName", keep)
  return code

-- Convert `source` in `format` to LilyPond, using the converted file cache:
-- the key covers the source, the format, the converter and its version.
convertToLilypond = (source, format, opts) ->
  if format == "ly"
    return source
  info = MUSIC_FORMATS[format]
  if not info
    SU.error("Unknown music format: " .. tostring(format))
  converter = opts.converter
  local program, tool
  if converter == "lilypond"
    tool = info.lilypond
    if not tool
      SU.error("LilyPond has no converter for format " .. format .. " (only abc, musicxml and midi)")
    program = tool
  else
    program = converter
  version = converterVersion(program)
  mode = opts.insert == "inline" and "inline" or "block"
  digest = hashString(table.concat({
    "music-format", format, converter, version, mode,
    tostring(NEUTRALIZE_VERSION), "\0", source,
  }, "\0"))
  lyfile = opts.tmpdir .. "/conv-" .. digest .. ".ly"

  if fileExists(lyfile) and not opts.nocache
    file = io.open(lyfile, "r")
    if file
      code = file\read("*a")
      file\close()
      return code

  ensureDir(opts.tmpdir)
  srcfile = opts.tmpdir .. "/conv-" .. digest .. "." .. info.ext
  src = io.open(srcfile, "wb")
  if not src
    SU.error("Could not write music file " .. srcfile)
  src\write(source)
  src\close()

  rawfile = opts.tmpdir .. "/conv-" .. digest .. ".raw.ly"
  local cmd
  if converter == "lilypond"
    cmd = table.concat({
      shellquote(program), "-o", shellquote(rawfile), shellquote(srcfile),
    }, " ")
  else
    cmd = table.concat({
      shellquote(program), shellquote(srcfile),
      "--from", format, "--to", "ly",
      "-o", shellquote(rawfile),
    }, " ")
  ok, output = runCommand(cmd)
  if not ok or not fileExists(rawfile)
    os.remove(rawfile)
    os.remove(srcfile)
    SU.error(table.concat({
      "Music conversion failed",
      "  command: " .. cmd,
      "  format:  " .. format,
      "  output:",
      output,
    }, "\n"))
  raw = io.open(rawfile, "r")
  code = raw and raw\read("*a") or ""
  if raw then raw\close()
  os.remove(rawfile)
  code = neutralizeConvertedCode(code, opts, source)
  out = io.open(lyfile, "w")
  if not out
    SU.error("Could not write converted music " .. lyfile)
  out\write(code)
  out\close()
  os.remove(srcfile)
  return code

-- ---------------------------------------------------------------------------
-- Compilation and cache
-- ---------------------------------------------------------------------------

readManifest = (path) ->
  file = io.open(path, "r")
  if not file then return nil
  files = {}
  for line in file\lines()
    if line ~= ""
      if not fileExists(line)
        file\close()
        return nil
      files[#files + 1] = line
  file\close()
  if #files == 0 then return nil
  return files

writeManifest = (path, files) ->
  file = io.open(path, "w")
  if not file then return
  for _, name in ipairs(files)
    file\write(name, "\n")
  file\close()
  return

collectOutputs = (prefix) ->
  files = {}
  i = 1
  while fileExists(prefix .. "-" .. i .. ".pdf")
    files[#files + 1] = prefix .. "-" .. i .. ".pdf"
    i = i + 1
  return files

compile = (code, opts) ->
  if code\match("^%s*$")
    SU.error(table.concat({
      "Empty LilyPond code.",
      "Note: this SILE version does not pass braced content after a bare option;",
      "write [inline=true] or [fullpage=true] instead of [inline] or [fullpage].",
    }, "\n"))
  ensureDir(opts.tmpdir)
  source = lilypondSource(code, opts)
  digest = hashString(source)
  prefix = opts.tmpdir .. "/" .. digest
  lyfile = prefix .. ".ly"
  manifest = prefix .. ".files"

  if not opts.nocache
    cached = readManifest(manifest)
    if cached then return cached

  file = io.open(lyfile, "w")
  if not file
    SU.error("Could not write LilyPond file " .. lyfile)
  file\write(source)
  file\close()

  cmdParts = {
    shellquote(opts.program),
    "-dbackend=eps",
    "-dno-gs-load-fonts",
    "-dinclude-eps-fonts",
    "-dseparate-page-formats=pdf",
  }
  includeDirs = {}
  if opts.includedir then includeDirs[#includeDirs + 1] = opts.includedir
  for _, dir in ipairs(opts.includepaths or {})
    includeDirs[#includeDirs + 1] = dir
  for _, dir in ipairs(includeDirs)
    cmdParts[#cmdParts + 1] = "-I " .. shellquote(dir)
  cmdParts[#cmdParts + 1] = "-o " .. shellquote(prefix)
  cmdParts[#cmdParts + 1] = shellquote(lyfile)
  cmd = table.concat(cmdParts, " ")

  ok, output = runCommand(cmd)
  if opts.debug
    log = io.open(prefix .. ".log", "w")
    if log
      log\write(output)
      log\close()
  files = collectOutputs(prefix)
  if not ok or #files == 0
    if opts.showfailed
      SU.warn("LilyPond failed to compile the score.\n" .. output)
      return nil
    SU.error(table.concat({
      "LilyPond compilation failed",
      "  command: " .. cmd,
      "  source:  " .. lyfile,
      "  output:",
      output,
    }, "\n"))
  writeManifest(manifest, files)
  return files

-- ---------------------------------------------------------------------------
-- Insertion
-- ---------------------------------------------------------------------------

imageDimensions = (src) ->
  ok, width, height = pcall(->
    SILE.outputter\getImageSize(src, 1)
  )
  if not ok or not width then return nil
  return width, height

fittedWidth = (src, maxWidth, maxHeight) ->
  width, height = imageDimensions(src)
  if not width then return maxWidth
  scale = 1
  if maxWidth and width > maxWidth
    scale = math.min(scale, maxWidth / width)
  if maxHeight and height > maxHeight
    scale = math.min(scale, maxHeight / height)
  return width * scale

insertImages = (files, opts) ->
  if opts.insert == "inline" or opts.insert == "bare-inline"
    -- As in lyluatex, inline insertion only includes the first system.
    if #files > 1
      SU.warn("Score with more than one system included inline. This will probably cause bad output.")
    src = files[1]
    if not src then return
    width = fittedWidth(src, opts.linewidth)
    _, height = imageDimensions(src)
    offset = 0
    if height
      -- lyluatex's latex_includeinline: bottom = baseline, top = 1em
      -- above the baseline, center = 1/2em above it, plus voffset.
      em = currentFontSize()
      local base
      if opts.valign == "bottom"
        base = 0
      elseif opts.valign == "top"
        base = em - height
      else
        base = (em - height) / 2
      offset = base + opts.voffset
    pad = opts.hpadding
    if pad > 0 then SILE.typesetter\pushGlue(SILE.types.length(pad))
    placeImage = ->
      SILE.call("img", { src: src, width: ("%.4fpt")\format(width) })
      return
    if offset ~= 0
      SILE.call("raise", { height: ("%.4fpt")\format(offset) }, placeImage)
    else
      placeImage()
    if pad > 0 then SILE.typesetter\pushGlue(SILE.types.length(pad))
  elseif opts.insert == "fullpage"
    frame = SILE.typesetter.frame
    available = frame and frame\getTargetLength()\tonumber() or nil
    leading = SILE.settings\get("document.baselineskip")
    if available and leading
      available = available - leading.height\tonumber()
    for _, src in ipairs(files)
      width = fittedWidth(src, opts.linewidth, available)
      SILE.typesetter\leaveHmode()
      if SILE.Commands["eject"] then SILE.call("eject")
      SILE.call("img", { src: src, width: ("%.4fpt")\format(width) })
      SILE.typesetter\leaveHmode()
      if SILE.Commands["eject"]
        SILE.call("eject")
      else
        SILE.typesetter\pushVpenalty(SILE.types.node.penalty(-10000))
  else
    SILE.typesetter\leaveHmode()
    offset = opts.leftoffset or 0
    if #files == 1 and opts.indent > 0 and files[1]\match("%-1%.pdf$")
      offset = offset - opts.indent
      SU.warn("Deactivate indent for single-system score.")
    for i, src in ipairs(files)
      width = fittedWidth(src, opts.linewidth)
      if offset ~= 0 then pushKern(offset)
      SILE.call("img", { src: src, width: ("%.4fpt")\format(width) })
      SILE.typesetter\leaveHmode()
      if i < #files
        SILE.typesetter\pushVglue(opts.systemspacing)
  return

-- lyluatex's print-only / do-not-print: a comma-separated list of numbers and
-- ranges (M-N, N-M, N-) applied to systems, or pages with insert=fullpage.
parseSelection = (spec, count) ->
  list = {}
  addItem = (item) ->
    item = item\gsub("%s", "")
    if item == "" then return
    first, to = item\match("^(%d+)%-(%d*)$")
    if first
      first = tonumber(first)
      to = to == "" and count or tonumber(to)
      step = first <= to and 1 or -1
      for i = first, to, step
        list[#list + 1] = i
    else
      n = tonumber(item)
      if n then list[#list + 1] = n
      else SU.warn("Invalid system/page selection: " .. item)
  for item in tostring(spec)\gmatch("[^,]+")
    addItem(item)
  return list

selectFiles = (files, opts) ->
  count = #files
  keep = {}
  if opts.printonly ~= ""
    for _, n in ipairs(parseSelection(opts.printonly, count))
      keep[n] = true
  else
    for i = 1, count
      keep[i] = true
  if opts.donotprint ~= ""
    for _, n in ipairs(parseSelection(opts.donotprint, count))
      keep[n] = nil
  for n in pairs(keep)
    if n < 1 or n > count
      SU.warn(("Requested system/page %d but the score has %d.")\format(n, count))
  selected = {}
  for i = 1, count
    if keep[i] then selected[#selected + 1] = files[i]
  return selected

render = (code, opts) ->
  files = compile(code, opts)
  if not files then return
  insertImages(selectFiles(files, opts), opts)
  return
