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

local base = require("packages.base")
local lfs = require("lfs")

local package = pl.class(base)
package._name = "lilypond"

-- ---------------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------------

local function shellquote (str)
   str = tostring(str)
   return "'" .. str:gsub("'", "'\\''") .. "'"
end

local function fileExists (path)
   return lfs.attributes(path, "mode") == "file"
end

-- Current font size in points, whether it was set as a plain number or as a
-- measurement (e.g. by \font[size=12pt]{...}).
local function currentFontSize ()
   return SILE.types.measurement(SILE.settings:get("font.size")):tonumber()
end

local function dirExists (path)
   return lfs.attributes(path, "mode") == "directory"
end

local function ensureDir (path)
   if dirExists(path) then return end
   local parent = path:match("^(.*)/[^/]+$")
   if parent and parent ~= "" and parent ~= path then
      ensureDir(parent)
   end
   local ok, err = lfs.mkdir(path)
   if not ok and not dirExists(path) then
      SU.error("Could not create directory " .. path .. ": " .. tostring(err))
   end
end

-- Pure Lua 32-bit hashes (two of them, concatenated). Good enough for a
-- content-addressed cache key; no external dependency needed.
local function hashString (str)
   local h1, h2 = 5381, 0
   for i = 1, #str do
      local byte = str:byte(i)
      h1 = (h1 * 33 + byte) % 4294967296
      h2 = (byte + h2 * 65599) % 4294967296
   end
   return string.format("%08x%08x", h1, h2)
end

local function runCommand (cmd)
   -- os.execute gives a reliable exit status (LuaJIT's io.popen:close always
   -- reports success), so capture the output through a temporary file.
   local tmp = os.tmpname()
   local status = os.execute(cmd .. " > " .. shellquote(tmp) .. " 2>&1")
   local file = io.open(tmp, "r")
   local output = file and file:read("*a") or ""
   if file then file:close() end
   os.remove(tmp)
   local success
   if status == true then
      success = true
   elseif type(status) == "number" then
      local code = status
      if code >= 256 then code = math.floor(code / 256) end
      success = (code == 0)
   else
      success = false
   end
   return success, output
end

-- Version of the LilyPond program, cached: the generated preamble depends on
-- it (fonts, for instance).
local lilypondVersions = {}
local function lilypondVersion (program)
   if lilypondVersions[program] ~= nil then
      return lilypondVersions[program] or nil
   end
   local ok, output = runCommand(shellquote(program) .. " --version")
   local version
   if ok then
      local major, minor, patch = output:match("GNU LilyPond%s+(%d+)%.(%d+)%.?(%d*)")
      if major then
         version = { tonumber(major), tonumber(minor), tonumber(patch) or 0 }
      end
   end
   lilypondVersions[program] = version or false
   return version
end

local function versionAtLeast (version, major, minor, patch)
   if not version then return true end -- assume a current LilyPond when unknown
   for i, expected in ipairs({ major, minor, patch or 0 }) do
      local actual = version[i] or 0
      if actual ~= expected then return actual > expected end
   end
   return true
end

-- Zero-width box used as a horizontal kern: it takes up room in the line
-- but draws nothing.
local function pushKern (width)
   SILE.typesetter:pushHbox({
      width = SILE.types.length(width),
      height = SILE.types.length(0),
      depth = SILE.types.length(0),
      outputYourself = function (node, typesetter, _)
         typesetter.frame:advanceWritingDirection(node.width)
      end,
   })
end

local function expandHome (path)
   if path:sub(1, 1) == "~" then
      return (os.getenv("HOME") or "") .. path:sub(2)
   end
   return path
end

-- Comma-separated list (SILE option values keep braces out of the game; use
-- quotes for values containing commas).
local function splitList (value)
   local list = {}
   for item in tostring(value):gmatch("[^,]+") do
      item = item:match("^%s*(.-)%s*$")
      if item ~= "" then list[#list + 1] = expandHome(item) end
   end
   return list
end

local function locateFile (path, includepaths)
   if fileExists(path) then return path end
   for _, dir in ipairs(includepaths or {}) do
      local candidate = dir:gsub("/$", "") .. "/" .. path
      if fileExists(candidate) then return candidate end
   end
   return SILE.resolveFile(path)
end

-- Serialize a SILE content AST back to something that looks like the
-- original LilyPond source. SILE parses the content of \lilypond{...} and
-- \begin{lilypond} as SIL, so commands, braced groups and text have to be
-- put back together. For fully literal code, use \lilypondfile or
-- \begin[type=lilypond]{raw}.
local function astToSource (content)
   local out = {}
   local walk
   local function walkChildren (node)
      for i = 1, #node do walk(node[i]) end
   end
   walk = function (node)
      if type(node) == "string" then
         out[#out + 1] = node
      elseif type(node) == "table" then
         if node.command then
            if node.command == "raw" then
               -- Raw passthrough block: its content is already literal.
               out[#out + 1] = node[1] or ""
            else
               out[#out + 1] = "\\" .. node.command
               if node.options then
                  local keys = {}
                  for k in pairs(node.options) do keys[#keys + 1] = k end
                  table.sort(keys)
                  local opts = {}
                  for _, k in ipairs(keys) do
                     local v = node.options[k]
                     if v == true then
                        opts[#opts + 1] = k
                     else
                        opts[#opts + 1] = k .. "=" .. tostring(v)
                     end
                  end
                  if #opts > 0 then
                     out[#out + 1] = "[" .. table.concat(opts, ",") .. "]"
                  end
               end
               walkChildren(node)
            end
         else
            -- A braced group. SILE usually flattens these, but another
            -- inputter may hand us an explicit group: preserve it.
            out[#out + 1] = "{"
            walkChildren(node)
            out[#out + 1] = "}"
         end
      end
   end
   -- The top-level content table carries the command name as metadata;
   -- only walk its children.
   walkChildren(content)
   return table.concat(out)
end

-- ---------------------------------------------------------------------------
-- LilyPond source preparation
-- ---------------------------------------------------------------------------

-- This reproduces what lilypond-book does: each system is written to its
-- own output file, so that SILE can flow them independently.
local function systemsPreamble ()
   return table.concat({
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
end

-- Staff display options: remove engravers or timing from the score.
local function layoutBlock (opts)
   local lines = {}
   if SU.boolean(opts.noclef) then
      lines[#lines + 1] = '\\context { \\Staff \\remove "Clef_engraver" }'
   end
   if SU.boolean(opts.notiming) then
      lines[#lines + 1] = "\\context { \\Score timing = ##f }"
   end
   if SU.boolean(opts.notimesig) then
      lines[#lines + 1] = '\\context { \\Staff \\remove "Time_signature_engraver" }'
   end
   if SU.boolean(opts.nostaffsymbol) then
      lines[#lines + 1] = '\\context { \\Staff \\remove "Staff_symbol_engraver" }'
   end
   if opts.fixbrackets then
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
   end
   if #lines == 0 then return nil end
   return "\\layout {\n  " .. table.concat(lines, "\n  ") .. "\n}"
end

-- Fonts of the document passed to LilyPond (text, lyrics, titles...).
local function fontsBlock (opts)
   if not opts.passfonts then return nil end
   local rm, sf, tt = opts.fontrm, opts.fontsf, opts.fonttt
   local version = lilypondVersion(opts.program)
   if versionAtLeast(version, 2, 25, 6) then
      return table.concat({
         ('property-defaults.fonts.serif = "%s"'):format(rm),
         ('property-defaults.fonts.sans = "%s"'):format(sf),
         ('property-defaults.fonts.typewriter = "%s"'):format(tt),
      }, "\n")
   elseif versionAtLeast(version, 2, 25, 5) then
      return table.concat({
         ('fonts.serif = "%s"'):format(rm),
         ('fonts.sans = "%s"'):format(sf),
         ('fonts.typewriter = "%s"'):format(tt),
      }, "\n")
   elseif versionAtLeast(version, 2, 25, 4) then
      return table.concat({
         ('fonts.roman = "%s"'):format(rm),
         ('fonts.sans = "%s"'):format(sf),
         ('fonts.typewriter = "%s"'):format(tt),
      }, "\n")
   end
   return ('#(define fonts (make-pango-font-tree "%s" "%s" "%s" (/ staff-height pt 20)))')
      :format(rm, sf, tt)
end

-- Current page number for LilyPond's first-page-number, when SILE has a
-- folio counter.
local function currentPageNumber ()
   local counters = SILE.scratch and SILE.scratch.counters
   local folio = counters and counters.folio
   return folio and folio.value or 1
end

-- Everything written before the user's code (preamble, paper, layout).
local function sourcePrefix (opts, code)
   local pieces = {}
   if opts.lyversion ~= "" then
      pieces[#pieces + 1] = ('\\version "%s"'):format(opts.lyversion)
   end
   if opts.language ~= "" then
      pieces[#pieces + 1] = ('\\language "%s"'):format(opts.language)
   end
   if opts.includeHeader then
      pieces[#pieces + 1] = ('\\include "%s"'):format(opts.includeHeader)
   end
   local layout = layoutBlock(opts)
   local fonts = fontsBlock(opts)
   pieces[#pieces + 1] = ("#(set-global-staff-size %s)"):format(opts.staffsize)
   if opts.fullpage then
      local paper = {}
      local frame = SILE.typesetter.frame
      local frameWidth = frame and frame:getLineWidth():tonumber() or 400
      local frameHeight = frame and frame:getTargetLength():tonumber() or 600
      if opts.papersize ~= "" then
         paper[#paper + 1] = ('#(set-paper-size "%s")'):format(opts.papersize)
      else
         local pw = opts.paperwidth > 0 and opts.paperwidth or frameWidth
         local ph = opts.paperheight > 0 and opts.paperheight or frameHeight
         paper[#paper + 1] = ("paper-width = %.4f\\pt"):format(pw)
         paper[#paper + 1] = ("paper-height = %.4f\\pt"):format(ph)
      end
      paper[#paper + 1] = ("top-margin = %.4f\\pt"):format(opts.extratop)
      paper[#paper + 1] = ("bottom-margin = %.4f\\pt"):format(opts.extrabottom)
      paper[#paper + 1] = "print-page-number = ##" .. (opts.printpagenumber and "t" or "f")
      paper[#paper + 1] = "print-first-page-number = ##" .. (opts.printfirstpagenumber and "t" or "f")
      paper[#paper + 1] = "first-page-number = "
         .. (opts.firstpagenumber ~= "" and opts.firstpagenumber or tostring(currentPageNumber()))
      if opts.systemcount > 0 then
         paper[#paper + 1] = "system-count = " .. opts.systemcount
      end
      if fonts then paper[#paper + 1] = fonts end
      pieces[#pieces + 1] = "\\paper {\n  " .. table.concat(paper, "\n  ") .. "\n}"
   else
      pieces[#pieces + 1] = systemsPreamble()
      local paper = {
         ("line-width = %.4f\\pt"):format(opts.linewidth),
         ("indent = %.4f\\pt"):format(opts.indent),
      }
      if opts.raggedright ~= nil then
         paper[#paper + 1] = "ragged-right = ##" .. (opts.raggedright and "t" or "f")
      end
      if opts.systemcount > 0 then
         paper[#paper + 1] = "system-count = " .. opts.systemcount
      end
      if fonts then paper[#paper + 1] = fonts end
      pieces[#pieces + 1] = "\\paper {\n  " .. table.concat(paper, "\n  ") .. "\n}"
   end
   if layout then pieces[#pieces + 1] = layout end
   -- A top-level \header before a \book applies to the implicit book that
   -- wraps it and may cause warnings; skip it when the user provides a book.
   if not opts.fullpage and not code:find("\\book", 1, true) then
      pieces[#pieces + 1] = "\\header { tagline = ##f }"
   end
   return table.concat(pieces, "\n") .. "\n"
end

local function lilypondSource (code, opts)
   local parts = { sourcePrefix(opts, code) }
   if opts.includeBefore then
      parts[#parts + 1] = ('\\include "%s"'):format(opts.includeBefore)
   end
   parts[#parts + 1] = code
   if opts.includeAfter then
      parts[#parts + 1] = ('\\include "%s"'):format(opts.includeAfter)
   end
   if opts.includeFooter then
      parts[#parts + 1] = ('\\include "%s"'):format(opts.includeFooter)
   end
   return table.concat(parts, "\n") .. "\n"
end

-- lyluatex's write-headers: export the generated preamble to a .ily file so
-- the score can be previewed in the layout of the document.
local function writeHeaders (opts, inputFile)
   if opts.writeheaders == "" then return end
   if not inputFile then
      SU.warn("Ignoring 'write-headers' for non-file score.")
      return
   end
   local dest = opts.writeheaders
   local path
   if dest:match("%.[%w]+$") then
      path = dest
   else
      local base = inputFile:match("([^/]+)%.[^.]*$") or inputFile:match("([^/]+)$")
      path = dest:gsub("/$", "") .. "/" .. base .. "-lyluatex-headers.ily"
   end
   ensureDir(path:match("^(.*)/[^/]+$") or ".")
   local file = io.open(path, "w")
   if not file then
      SU.warn("Could not write headers to " .. path)
      return
   end
   file:write(sourcePrefix(opts, ""))
   file:close()
end

-- ---------------------------------------------------------------------------
-- Other music formats (converted to LilyPond)
-- ---------------------------------------------------------------------------

-- Formats understood by \musicfile: the key is the name used in format=,
-- the value gives the file extension of the temporary input file and, when
-- LilyPond itself can convert the format, the LilyPond converter program.
local MUSIC_FORMATS = {
   abc = { ext = "abc", lilypond = "abc2ly" },
   mei = { ext = "mei" },
   midi = { ext = "midi", lilypond = "midi2ly" },
   mscx = { ext = "mscx" },
   mscz = { ext = "mscz" },
   musicxml = { ext = "musicxml", lilypond = "musicxml2ly" },
   mxl = { ext = "mxl" },
   ly = { ext = "ly" },
}

local EXTENSION_FORMATS = {
   abc = "abc",
   mei = "mei",
   mid = "midi",
   midi = "midi",
   mscx = "mscx",
   mscz = "mscz",
   musicxml = "musicxml",
   xml = "musicxml",
   mxl = "mxl",
   ly = "ly",
}

local function formatFromPath (path)
   local ext = path:match("%.([^./]+)$")
   return ext and EXTENSION_FORMATS[ext:lower()] or nil
end

local function readFile (path)
   local resolved = SILE.resolveFile(path) or path
   local file = io.open(resolved, "r")
   if not file then
      SU.error("Could not open music file: " .. path)
   end
   local content = file:read("*a")
   file:close()
   return content, resolved
end

-- Version of a converter program, used in the conversion cache key: a new
-- scoretk build must not reuse the .ly files produced by the previous one.
local converterVersions = {}
local function converterVersion (program)
   if converterVersions[program] ~= nil then
      return converterVersions[program]
   end
   local ok, output = runCommand(shellquote(program) .. " --version")
   local version = ok and output:match("(%d+%.%d+%.%d+)") or "unknown"
   converterVersions[program] = version
   return version
end

-- Comment out a balanced block starting at `start` (position of the opening
-- text, whose first `{` is at `openpos`). Keeps line numbers by prefixing
-- every line with a LilyPond comment.
local function commentOutBlock (code, startpos, openpos)
   local depth = 0
   local i = openpos
   while i <= #code do
      local char = code:sub(i, i)
      if char == "{" then
         depth = depth + 1
      elseif char == "}" then
         depth = depth - 1
         if depth == 0 then
            local block = code:sub(startpos, i)
            return "% " .. block:gsub("\n", "\n%% "), i + 1
         end
      end
      i = i + 1
   end
   return nil, nil
end

-- Bump when the neutralization below changes, so that cached converted
-- files from a previous version are not reused.
local NEUTRALIZE_VERSION = 2

-- Comment out every balanced block matching `pattern` (a Lua pattern whose
-- match ends with the opening `{`).
local function commentOutBlocks (code, pattern)
   local out = {}
   local pos = 1
   while true do
      local s, e = code:find(pattern, pos)
      if not s then
         out[#out + 1] = code:sub(pos)
         break
      end
      out[#out + 1] = code:sub(pos, s - 1)
      local block, nextpos = commentOutBlock(code, s, e)
      if not block then
         out[#out + 1] = code:sub(s)
         break
      end
      out[#out + 1] = block
      pos = nextpos
   end
   return table.concat(out)
end

-- Remove `key = "name"` when keep(name) is false.
local function filterNameAssignment (code, key, keep)
   local pattern = key .. "%s*=%s*\"([^\"]*)\""
   return code:gsub(pattern, function (name)
      if keep(name) then return nil end
      return ""
   end)
end

-- scoretk (and musicxml2ly) write their own \paper block and staff size,
-- which would override the frame width and staff size set by this package.
-- They also invent instrument names and, for inline fragments, a title and
-- a time signature. Neutralize all of that in the converted code, without
-- touching the converters.
local function neutralizeConvertedCode (code, opts, source)
   local inline = opts.insert == "inline"
   code = commentOutBlocks(code, "\\paper%s*{")
   -- #(set-global-staff-size ...) would override our staff size too.
   code = code:gsub("#%(set%-global%-staff%-size%s+[%d%.]+%)", "")
   if inline then
      -- An inline fragment is not a complete score: no title, no meter.
      code = commentOutBlocks(code, "\\header%s*{")
      code = code:gsub("\\time%s+%d+/%d+", "")
   end
   -- Keep an instrument name only when it really appears in the source
   -- (e.g. a MusicXML part-name); scoretk's defaults ("Voix 1", "Staff 1")
   -- do not. Inline fragments never show instrument names.
   local function keep (name)
      return not inline and name ~= "" and source:find(name, 1, true) ~= nil
   end
   code = filterNameAssignment(code, "instrumentName", keep)
   code = filterNameAssignment(code, "shortInstrumentName", keep)
   return code
end

-- Convert `source` in `format` to LilyPond, using the converted file cache:
-- the key covers the source, the format, the converter and its version.
local function convertToLilypond (source, format, opts)
   if format == "ly" then
      return source
   end
   local info = MUSIC_FORMATS[format]
   if not info then
      SU.error("Unknown music format: " .. tostring(format))
   end
   local converter = opts.converter
   local program, tool
   if converter == "lilypond" then
      tool = info.lilypond
      if not tool then
         SU.error("LilyPond has no converter for format " .. format
            .. " (only abc, musicxml and midi)")
      end
      program = tool
   else
      program = converter
   end
   local version = converterVersion(program)
   local mode = opts.insert == "inline" and "inline" or "block"
   local digest = hashString(table.concat({
      "music-format", format, converter, version, mode,
      tostring(NEUTRALIZE_VERSION), "\0", source,
   }, "\0"))
   local lyfile = opts.tmpdir .. "/conv-" .. digest .. ".ly"

   if fileExists(lyfile) and not opts.nocache then
      local file = io.open(lyfile, "r")
      if file then
         local code = file:read("*a")
         file:close()
         return code
      end
   end

   ensureDir(opts.tmpdir)
   local srcfile = opts.tmpdir .. "/conv-" .. digest .. "." .. info.ext
   local src = io.open(srcfile, "wb")
   if not src then
      SU.error("Could not write music file " .. srcfile)
   end
   src:write(source)
   src:close()

   local rawfile = opts.tmpdir .. "/conv-" .. digest .. ".raw.ly"
   local cmd
   if converter == "lilypond" then
      cmd = table.concat({
         shellquote(program), "-o", shellquote(rawfile), shellquote(srcfile),
      }, " ")
   else
      cmd = table.concat({
         shellquote(program), shellquote(srcfile),
         "--from", format, "--to", "ly",
         "-o", shellquote(rawfile),
      }, " ")
   end
   local ok, output = runCommand(cmd)
   if not ok or not fileExists(rawfile) then
      os.remove(rawfile)
      os.remove(srcfile)
      SU.error(table.concat({
         "Music conversion failed",
         "  command: " .. cmd,
         "  format:  " .. format,
         "  output:",
         output,
      }, "\n"))
   end
   local raw = io.open(rawfile, "r")
   local code = raw and raw:read("*a") or ""
   if raw then raw:close() end
   os.remove(rawfile)
   code = neutralizeConvertedCode(code, opts, source)
   local out = io.open(lyfile, "w")
   if not out then
      SU.error("Could not write converted music " .. lyfile)
   end
   out:write(code)
   out:close()
   os.remove(srcfile)
   return code
end

-- ---------------------------------------------------------------------------
-- Compilation and cache
-- ---------------------------------------------------------------------------

local function readManifest (path)
   local file = io.open(path, "r")
   if not file then return nil end
   local files = {}
   for line in file:lines() do
      if line ~= "" then
         if not fileExists(line) then
            file:close()
            return nil
         end
         files[#files + 1] = line
      end
   end
   file:close()
   if #files == 0 then return nil end
   return files
end

local function writeManifest (path, files)
   local file = io.open(path, "w")
   if not file then return end
   for _, name in ipairs(files) do file:write(name, "\n") end
   file:close()
end

local function collectOutputs (prefix)
   local files = {}
   local i = 1
   while fileExists(prefix .. "-" .. i .. ".pdf") do
      files[#files + 1] = prefix .. "-" .. i .. ".pdf"
      i = i + 1
   end
   return files
end

local function compile (code, opts)
   if code:match("^%s*$") then
      SU.error(table.concat({
         "Empty LilyPond code.",
         "Note: this SILE version does not pass braced content after a bare option;",
         "write [inline=true] or [fullpage=true] instead of [inline] or [fullpage].",
      }, "\n"))
   end
   ensureDir(opts.tmpdir)
   local source = lilypondSource(code, opts)
   local digest = hashString(source)
   local prefix = opts.tmpdir .. "/" .. digest
   local lyfile = prefix .. ".ly"
   local manifest = prefix .. ".files"

   if not opts.nocache then
      local cached = readManifest(manifest)
      if cached then return cached end
   end

   local file = io.open(lyfile, "w")
   if not file then
      SU.error("Could not write LilyPond file " .. lyfile)
   end
   file:write(source)
   file:close()

   local cmdParts = {
      shellquote(opts.program),
      "-dbackend=eps",
      "-dno-gs-load-fonts",
      "-dinclude-eps-fonts",
      "-dseparate-page-formats=pdf",
   }
   local includeDirs = {}
   if opts.includedir then includeDirs[#includeDirs + 1] = opts.includedir end
   for _, dir in ipairs(opts.includepaths or {}) do includeDirs[#includeDirs + 1] = dir end
   for _, dir in ipairs(includeDirs) do
      cmdParts[#cmdParts + 1] = "-I " .. shellquote(dir)
   end
   cmdParts[#cmdParts + 1] = "-o " .. shellquote(prefix)
   cmdParts[#cmdParts + 1] = shellquote(lyfile)
   local cmd = table.concat(cmdParts, " ")

   local ok, output = runCommand(cmd)
   if opts.debug then
      local log = io.open(prefix .. ".log", "w")
      if log then
         log:write(output)
         log:close()
      end
   end
   local files = collectOutputs(prefix)
   if not ok or #files == 0 then
      if opts.showfailed then
         SU.warn("LilyPond failed to compile the score.\n" .. output)
         return nil
      end
      SU.error(table.concat({
         "LilyPond compilation failed",
         "  command: " .. cmd,
         "  source:  " .. lyfile,
         "  output:",
         output,
      }, "\n"))
   end
   writeManifest(manifest, files)
   return files
end

-- ---------------------------------------------------------------------------
-- Insertion
-- ---------------------------------------------------------------------------

local function imageDimensions (src)
   local ok, width, height = pcall(function ()
      return SILE.outputter:getImageSize(src, 1)
   end)
   if not ok or not width then return nil end
   return width, height
end

local function fittedWidth (src, maxWidth, maxHeight)
   local width, height = imageDimensions(src)
   if not width then return maxWidth end
   local scale = 1
   if maxWidth and width > maxWidth then
      scale = math.min(scale, maxWidth / width)
   end
   if maxHeight and height > maxHeight then
      scale = math.min(scale, maxHeight / height)
   end
   return width * scale
end

local function insertImages (files, opts)
   if opts.insert == "inline" or opts.insert == "bare-inline" then
      -- As in lyluatex, inline insertion only includes the first system.
      if #files > 1 then
         SU.warn("Score with more than one system included inline. This will probably cause bad output.")
      end
      local src = files[1]
      if not src then return end
      local width = fittedWidth(src, opts.linewidth)
      local _, height = imageDimensions(src)
      local offset = 0
      if height then
         -- lyluatex's latex_includeinline: bottom = baseline, top = 1em
         -- above the baseline, center = 1/2em above it, plus voffset.
         local em = currentFontSize()
         local base
         if opts.valign == "bottom" then
            base = 0
         elseif opts.valign == "top" then
            base = em - height
         else
            base = (em - height) / 2
         end
         offset = base + opts.voffset
      end
      local pad = opts.hpadding
      if pad > 0 then SILE.typesetter:pushGlue(SILE.types.length(pad)) end
      local function placeImage ()
         SILE.call("img", { src = src, width = ("%.4fpt"):format(width) })
      end
      if offset ~= 0 then
         SILE.call("raise", { height = ("%.4fpt"):format(offset) }, placeImage)
      else
         placeImage()
      end
      if pad > 0 then SILE.typesetter:pushGlue(SILE.types.length(pad)) end
   elseif opts.insert == "fullpage" then
      local frame = SILE.typesetter.frame
      local available = frame and frame:getTargetLength():tonumber() or nil
      local leading = SILE.settings:get("document.baselineskip")
      if available and leading then
         available = available - leading.height:tonumber()
      end
      for _, src in ipairs(files) do
         local width = fittedWidth(src, opts.linewidth, available)
         SILE.typesetter:leaveHmode()
         if SILE.Commands["eject"] then SILE.call("eject") end
         SILE.call("img", { src = src, width = ("%.4fpt"):format(width) })
         SILE.typesetter:leaveHmode()
         if SILE.Commands["eject"] then
            SILE.call("eject")
         else
            SILE.typesetter:pushVpenalty(SILE.types.node.penalty(-10000))
         end
      end
   else
      SILE.typesetter:leaveHmode()
      local offset = opts.leftoffset or 0
      if #files == 1 and opts.indent > 0 and files[1]:match("%-1%.pdf$") then
         offset = offset - opts.indent
         SU.warn("Deactivate indent for single-system score.")
      end
      for i, src in ipairs(files) do
         local width = fittedWidth(src, opts.linewidth)
         if offset ~= 0 then pushKern(offset) end
         SILE.call("img", { src = src, width = ("%.4fpt"):format(width) })
         SILE.typesetter:leaveHmode()
         if i < #files then
            SILE.typesetter:pushVglue(opts.systemspacing)
         end
      end
   end
end

-- lyluatex's print-only / do-not-print: a comma-separated list of numbers and
-- ranges (M-N, N-M, N-) applied to systems, or pages with insert=fullpage.
local function parseSelection (spec, count)
   local list = {}
   local function addItem (item)
      item = item:gsub("%s", "")
      if item == "" then return end
      local from, to = item:match("^(%d+)%-(%d*)$")
      if from then
         from = tonumber(from)
         to = to == "" and count or tonumber(to)
         local step = from <= to and 1 or -1
         for i = from, to, step do list[#list + 1] = i end
      else
         local n = tonumber(item)
         if n then list[#list + 1] = n
         else SU.warn("Invalid system/page selection: " .. item) end
      end
   end
   for item in tostring(spec):gmatch("[^,]+") do addItem(item) end
   return list
end

local function selectFiles (files, opts)
   local count = #files
   local keep = {}
   if opts.printonly ~= "" then
      for _, n in ipairs(parseSelection(opts.printonly, count)) do keep[n] = true end
   else
      for i = 1, count do keep[i] = true end
   end
   if opts.donotprint ~= "" then
      for _, n in ipairs(parseSelection(opts.donotprint, count)) do keep[n] = nil end
   end
   for n in pairs(keep) do
      if n < 1 or n > count then
         SU.warn(("Requested system/page %d but the score has %d."):format(n, count))
      end
   end
   local selected = {}
   for i = 1, count do
      if keep[i] then selected[#selected + 1] = files[i] end
   end
   return selected
end

local function render (code, opts)
   local files = compile(code, opts)
   if not files then return end
   insertImages(selectFiles(files, opts), opts)
end

-- Canonical option names follow lyluatex (see docs/options.md). The names
-- this package used before are kept as silent aliases, as are lyluatex's
-- negated forms (nofragment, noindent, ...).
local OPTION_SPECS = {
   { name = "insert", type = "string", default = "systems" },
   { name = "staffsize", type = "measurement", default = 0 },
   { name = "inline-staffsize", type = "measurement", default = 0, aliases = { "inlinestaffsize" } },
   { name = "line-width", type = "length", default = 0, aliases = { "linewidth" } },
   { name = "indent", type = "length", default = 0, negations = { "noindent" }, negatedValue = 0 },
   { name = "autoindent", type = "boolean", default = true },
   { name = "fullpagealign", type = "string", default = "crop" },
   { name = "autoindent", type = "boolean", default = true },
   { name = "ragged-right", type = "string", default = "default", negations = { "noragged-right" } },
   { name = "system-count", type = "integer", default = 0 },
   { name = "quote", type = "boolean", default = false },
   { name = "gutter", type = "length", default = "0.4in", aliases = { "exampleindent" } },
   { name = "leftgutter", type = "length", default = 0 },
   { name = "rightgutter", type = "length", default = 0 },
   { name = "hpadding", type = "measurement", default = "0.75ex" },
   { name = "valign", type = "string", default = "center" },
   { name = "voffset", type = "measurement", default = 0 },
   { name = "fragment", type = "string", default = "", negations = { "nofragment" } },
   { name = "relative", type = "string", default = "", negations = { "norelative" } },
   { name = "noclef", type = "boolean", default = false },
   { name = "notimesig", type = "boolean", default = false },
   { name = "nostaffsymbol", type = "boolean", default = false },
   { name = "notiming", type = "boolean", default = false },
   { name = "notime", type = "boolean", default = false },
   { name = "nostaff", type = "boolean", default = false },
   { name = "pass-fonts", type = "boolean", default = false },
   { name = "current-font", type = "string", default = "" },
   { name = "current-font-as-main", type = "boolean", default = false },
   { name = "rmfamily", type = "string", default = "" },
   { name = "sffamily", type = "string", default = "" },
   { name = "ttfamily", type = "string", default = "" },
   { name = "verbatim", type = "boolean", default = false },
   { name = "addversion", type = "boolean", default = false },
   { name = "intertext", type = "string", default = "" },
   { name = "printfilename", type = "boolean", default = false },
   { name = "print-only", type = "string", default = "" },
   { name = "do-not-print", type = "string", default = "" },
   { name = "language", type = "string", default = "" },
   { name = "ly-version", type = "string", default = "" },
   { name = "includepaths", type = "string", default = "./" },
   { name = "write-headers", type = "string", default = "" },
   { name = "debug", type = "boolean", default = false },
   { name = "showfailed", type = "boolean", default = false },
   { name = "papersize", type = "string", default = "" },
   { name = "paperwidth", type = "length", default = 0 },
   { name = "paperheight", type = "length", default = 0 },
   { name = "extra-top-margin", type = "length", default = 0 },
   { name = "extra-bottom-margin", type = "length", default = 0 },
   { name = "print-page-number", type = "boolean", default = false },
   { name = "first-page-number", type = "string", default = "" },
   { name = "print-first-page-number", type = "boolean", default = true },
   { name = "fix_badly_cropped_staffgroup_brackets", type = "boolean", default = false,
      negations = { "nofix_badly_cropped_staffgroup_brackets" } },
   { name = "include_before_body", type = "string", default = "" },
   { name = "include_after_body", type = "string", default = "" },
   { name = "include_header", type = "string", default = "" },
   { name = "include_footer", type = "string", default = "" },
   { name = "tmpdir", type = "string", default = "tmp-ly" },
   { name = "program", type = "string", default = "lilypond" },
   { name = "converter", type = "string", default = "scoretk" },
   { name = "systemspacing", type = "vglue", default = "12pt" },
   { name = "inline", type = "boolean", default = false },
   { name = "fullpage", type = "boolean", default = false },
   { name = "force-compilation", type = "boolean", default = false, aliases = { "nocache" } },
}

local SPECS = {}
local ALIASES = {}
for _, spec in ipairs(OPTION_SPECS) do
   SPECS[spec.name] = spec
   for _, alias in ipairs(spec.aliases or {}) do
      ALIASES[alias] = { name = spec.name }
   end
   for _, negation in ipairs(spec.negations or {}) do
      ALIASES[negation] = { name = spec.name, negate = true, value = spec.negatedValue or false }
   end
end

-- Whether an option value (boolean, string, SILE measurement...) means
-- "on" for a negated alias.
local function optionEnabled (value)
   if value == true then return true end
   if value == false or value == nil then return false end
   local kind = SU.type(value)
   if kind == "length" or kind == "measurement" or kind == "glue" then
      return value:tonumber() ~= 0
   end
   local str = tostring(value)
   return str == "true" or str == "yes" or str == "1" or str == ""
end

-- Resolve an option name and value through the alias table. Returns nil
-- when a negated alias is given as false (nothing to do).
local function normalizeOption (key, value)
   local target = ALIASES[key]
   if not target then return key, value end
   if target.negate then
      if optionEnabled(value) then return target.name, target.value end
      return nil
   end
   return target.name, value
end

local function resolveOptions (options, kind)
   kind = kind or "command"
   local function setting (name)
      return SILE.settings:get("lilypond." .. name)
   end

   local opts = {}
   for _, spec in ipairs(OPTION_SPECS) do
      opts[spec.name] = setting(spec.name)
   end
   for key, value in pairs(options or {}) do
      if key ~= "format" and key ~= "type" then
         local name, val = normalizeOption(key, value)
         if name and val ~= nil then
            if SPECS[name] then opts[name] = val
            else SU.warn("Unknown LilyPond option: " .. key) end
         end
      end
   end

   local insert = tostring(opts.insert)
   if SU.boolean(opts.inline) then insert = "inline" end
   if SU.boolean(opts.fullpage) then insert = "fullpage" end
   if kind == "command" and options.insert == nil and options.inline == nil and options.fullpage == nil
      and insert == "systems" then
      insert = "inline"
   end
   opts.insert = insert
   opts.fullpage = (insert == "fullpage")

   -- bare-inline is inline with no staff, as in lyluatex.
   if insert == "bare-inline" then opts.nostaff = true end
   -- Meta options: notime is notimesig + notiming; nostaff removes the
   -- staff symbol, the time signature and the clef, but keeps timing.
   if SU.boolean(opts.notime) then
      opts.notimesig = true
      opts.notiming = true
   end
   if SU.boolean(opts.nostaff) then
      opts.nostaffsymbol = true
      opts.notimesig = true
      opts.noclef = true
   end

   -- Like lyluatex: staffsize 0 means "use the current font size", and
   -- inline fragments default to a smaller staff (staffsize / 1.5).
   -- lyluatex computes lib.current_font_size()/39321.6, where
   -- current_font_size is in scaled points (65536 sp = 1 pt) and
   -- 39321.6 = 65536 * 0.6: the staff size is the font size in points
   -- divided by 0.6 (12 pt -> 20), not the font size itself.
   local staffsize = SU.cast("measurement", opts.staffsize):tonumber()
   if staffsize == 0 then staffsize = currentFontSize() / 0.6 end
   if insert == "inline" or insert == "bare-inline" then
      local inlinestaffsize = SU.cast("measurement", opts["inline-staffsize"]):tonumber()
      if inlinestaffsize == 0 then inlinestaffsize = staffsize / 1.5 end
      staffsize = inlinestaffsize
   end
   opts.staffsize = staffsize

   local linewidth = SU.cast("measurement", opts["line-width"]):tonumber()
   if linewidth > 0 then
      opts.linewidth = linewidth
   else
      local frame = SILE.typesetter.frame
      opts.linewidth = frame and frame:getLineWidth():tonumber() or 400
   end

   opts.indent = SU.cast("measurement", opts.indent):tonumber()

   local ragged = tostring(opts["ragged-right"])
   if ragged == "" or ragged == "default" then
      opts.raggedright = nil
   else
      opts.raggedright = SU.boolean(ragged)
   end

   opts.systemcount = SU.cast("integer", opts["system-count"])

   opts.hpadding = SU.cast("measurement", opts.hpadding):tonumber()
   opts.voffset = SU.cast("measurement", opts.voffset):tonumber()
   opts.valign = tostring(opts.valign)
   opts.autoindent = SU.boolean(opts.autoindent)
   local fullpagealign = tostring(opts.fullpagealign)
   if fullpagealign ~= "crop" and fullpagealign ~= "" then
      SU.warn("fullpagealign=" .. fullpagealign .. " is not implemented under SILE; using crop.")
   end
   opts.fullpagealign = "crop"

   -- quote: shrink the line by the gutters and keep the score clear of the
   -- left gutter, as lyluatex does with lilypond-book's quote option.
   local quote = SU.boolean(opts.quote)
   local left, right = 0, 0
   if quote then
      left = SU.cast("measurement", opts.leftgutter):tonumber()
      if left == 0 then left = SU.cast("measurement", opts.gutter):tonumber() end
      right = SU.cast("measurement", opts.rightgutter):tonumber()
      if right == 0 then right = SU.cast("measurement", opts.gutter):tonumber() end
      opts.linewidth = opts.linewidth - left - right
   end
   opts.quote = quote
   opts.leftoffset = left

   opts.fragmentDefault = (kind == "command" or kind == "environment")
   local fragment = opts.fragment
   if type(fragment) ~= "boolean" then
      local str = tostring(fragment)
      if str == "" or str == "default" then
         fragment = nil
      else
         fragment = SU.boolean(str)
      end
   end
   opts.fragment = fragment

   local relative = opts.relative
   if relative == true then
      relative = 1
   elseif relative == false or relative == nil then
      relative = false
   else
      local str = tostring(relative)
      if str == "true" then
         relative = 1
      elseif str == "" or str == "false" then
         relative = false
      else
         relative = tonumber(str) or 1
      end
   end
   opts.relative = relative

   -- Fonts: SILE has a single current family, so rm/sf/tt all default to it
   -- unless given explicitly (lyluatex asks the TeX engine for each family).
   local current = tostring(opts["current-font"])
   if current == "" then current = SILE.settings:get("font.family") or "" end
   local rm = tostring(opts.rmfamily)
   local sf = tostring(opts.sffamily)
   local tt = tostring(opts.ttfamily)
   if SU.boolean(opts["current-font-as-main"]) and rm == "" then rm = current end
   local passfonts = SU.boolean(opts["pass-fonts"]) or rm ~= "" or sf ~= "" or tt ~= ""
   if passfonts then
      if rm == "" then rm = current end
      if sf == "" then sf = rm end
      if tt == "" then tt = rm end
   end
   opts.passfonts = passfonts
   opts.fontrm, opts.fontsf, opts.fonttt = rm, sf, tt

   opts.verbatim = SU.boolean(opts.verbatim)
   opts.addversion = SU.boolean(opts.addversion)
   opts.intertext = tostring(opts.intertext)
   opts.printfilename = SU.boolean(opts.printfilename)
   opts.includepaths = splitList(opts.includepaths)
   opts.language = tostring(opts.language)
   opts.lyversion = tostring(opts["ly-version"])
   opts.writeheaders = tostring(opts["write-headers"])
   opts.debug = SU.boolean(opts.debug)
   opts.showfailed = SU.boolean(opts.showfailed)
   opts.printonly = tostring(opts["print-only"])
   opts.donotprint = tostring(opts["do-not-print"])
   opts.papersize = tostring(opts.papersize)
   opts.paperwidth = SU.cast("measurement", opts.paperwidth):tonumber()
   opts.paperheight = SU.cast("measurement", opts.paperheight):tonumber()
   opts.extratop = SU.cast("measurement", opts["extra-top-margin"]):tonumber()
   opts.extrabottom = SU.cast("measurement", opts["extra-bottom-margin"]):tonumber()
   opts.printpagenumber = SU.boolean(opts["print-page-number"])
   opts.printfirstpagenumber = SU.boolean(opts["print-first-page-number"])
   opts.firstpagenumber = tostring(opts["first-page-number"])
   opts.fixbrackets = SU.boolean(opts["fix_badly_cropped_staffgroup_brackets"])
   local function includeFile (name)
      local value = tostring(opts[name])
      if value == "" or value == "false" then return nil end
      return value
   end
   opts.includeHeader = includeFile("include_header")
   opts.includeFooter = includeFile("include_footer")
   opts.includeBefore = includeFile("include_before_body")
   opts.includeAfter = includeFile("include_after_body")

   opts.tmpdir = tostring(opts.tmpdir)
   opts.program = tostring(opts.program)
   opts.converter = tostring(opts.converter)
   opts.systemspacing = SU.cast("vglue", opts.systemspacing)
   opts.nocache = SU.boolean(opts["force-compilation"])

   return opts
end

-- Wrap the code in a music expression (fragment) and/or \relative, as
-- lyluatex does. Complete documents (\book, \header, \layout, \paper,
-- \score) automatically disable both.
local function prepareCode (code, opts)
   local fragment = opts.fragment
   if fragment == nil then fragment = opts.fragmentDefault end
   local relative = opts.relative
   if relative then fragment = true end
   if fragment and (code:find("\\book", 1, true)
         or code:find("\\header", 1, true)
         or code:find("\\layout", 1, true)
         or code:find("\\paper", 1, true)
         or code:find("\\score", 1, true)) then
      SU.warn("Found something incompatible with fragment (or relative). Setting them to false.")
      fragment = false
      relative = false
   end
   if relative then
      local octaves = ""
      if relative < 0 then
         for _ = -1, relative, -1 do octaves = octaves .. "," end
      elseif relative > 0 then
         for _ = 1, relative do octaves = octaves .. "'" end
      end
      return ("\\relative c%s {%s}"):format(octaves, code)
   elseif fragment then
      return "{" .. code .. "}"
   end
   return code
end

-- lyluatex's verbatim/intertext/printfilename: print the LilyPond input (and
-- optionally the file name or LilyPond version) before the score.
local function printBefore (opts, code, filename)
   if opts.printfilename and filename then
      SILE.typesetter:leaveHmode()
      SILE.call("code", {}, { filename })
      SILE.typesetter:leaveHmode()
      SILE.typesetter:pushVglue(SILE.types.node.vglue("6pt"))
   end
   if not opts.verbatim then return end
   if opts.addversion then
      local version = lilypondVersion(opts.program)
      if version then
         SILE.typesetter:typeset(("GNU LilyPond %d.%d.%d"):format(version[1], version[2], version[3]))
      end
   end
   -- Partial printing, as in lyluatex: hide everything up to
   -- "% begin verbatim" and after "% end verbatim".
   local shown = code:gsub(".*%%%s*begin verbatim", ""):gsub("%%%s*end verbatim.*", "")
   SILE.typesetter:leaveHmode()
   SILE.call("verbatim", {}, { shown })
   if opts.intertext ~= "" then
      SILE.typesetter:leaveHmode()
      SILE.typesetter:typeset(opts.intertext)
      SILE.typesetter:leaveHmode()
   end
end

-- ---------------------------------------------------------------------------
-- Package setup
-- ---------------------------------------------------------------------------

function package:_init (options)
   base._init(self, options)
   self:loadPackage("image")
   self:loadPackage("raiselower")
   self:loadPackage("verbatim")
end

function package:declareSettings ()
   for _, spec in ipairs(OPTION_SPECS) do
      SILE.settings:declare({
         parameter = "lilypond." .. spec.name,
         type = spec.type,
         default = spec.default,
         help = spec.help or ("LilyPond option " .. spec.name),
      })
   end
   for alias, targetSpec in pairs(ALIASES) do
      local target = targetSpec
      local spec = SPECS[target.name]
      local aliasDefault
      if target.negate then
         aliasDefault = spec.negatedValue or false
      else
         aliasDefault = spec.default
      end
      SILE.settings:declare({
         parameter = "lilypond." .. alias,
         type = spec.type,
         default = aliasDefault,
         help = "Alias of lilypond." .. target.name,
         hook = function (value)
            if target.negate then
               if optionEnabled(value) then
                  SILE.settings:set("lilypond." .. target.name, target.value)
               end
            else
               SILE.settings:set("lilypond." .. target.name, value)
            end
         end,
      })
   end
end

function package:registerCommands ()
   self:registerCommand("lilypond", function (options, content)
      local kind = content.id == "environment" and "environment" or "command"
      local opts = resolveOptions(options, kind)
      local code = astToSource(content)
      printBefore(opts, code)
      render(prepareCode(code, opts), opts)
   end, "Typeset a LilyPond music fragment")

   self:registerCommand("lilypondfile", function (options, content)
      local path = astToSource(content):match("^%s*(.-)%s*$")
      if path == "" then
         SU.error("\\lilypondfile requires a file path")
      end
      local opts = resolveOptions(options, "file")
      local resolved = locateFile(path, opts.includepaths)
      if not resolved then
         SU.error("Could not open LilyPond file: " .. path)
      end
      local file = io.open(resolved, "r")
      if not file then
         SU.error("Could not open LilyPond file: " .. path)
      end
      local code = file:read("*a")
      file:close()
      opts.includedir = resolved:match("^(.*)/[^/]*$")
      writeHeaders(opts, resolved)
      printBefore(opts, code, resolved:match("[^/]*$"))
      render(prepareCode(code, opts), opts)
   end, "Typeset a LilyPond file")

   self:registerCommand("musicfile", function (options, content)
      local path = astToSource(content):match("^%s*(.-)%s*$")
      if path == "" then
         SU.error("\\musicfile requires a file path")
      end
      local format = options.format
      if format == nil or format == "auto" then
         format = formatFromPath(path)
      end
      if not format then
         SU.error("Could not determine the music format of " .. path
            .. "; use format=abc, mei, musicxml, mxl, midi, mscz, mscx or ly")
      end
      local opts = resolveOptions(options, "file")
      local resolved = locateFile(path, opts.includepaths)
      if not resolved then
         SU.error("Could not open music file: " .. path)
      end
      local source = readFile(resolved)
      opts.includedir = resolved:match("^(.*)/[^/]*$")
      local code = convertToLilypond(source, format, opts)
      writeHeaders(opts, resolved)
      printBefore(opts, code, resolved:match("[^/]*$"))
      render(prepareCode(code, opts), opts)
   end, "Typeset a music file, converting it to LilyPond if needed")

   self:registerCommand("abc", function (options, content)
      local source = astToSource(content)
      local opts = resolveOptions(options, "converted")
      local code = convertToLilypond(source, "abc", opts)
      printBefore(opts, code)
      render(prepareCode(code, opts), opts)
   end, "Typeset a short ABC music fragment")

   self:registerCommand("lilypondsetup", function (options, _)
      local keys = {}
      for key in pairs(options) do keys[#keys + 1] = key end
      table.sort(keys)
      for _, key in ipairs(keys) do
         local name, value = normalizeOption(key, options[key])
         if name and value ~= nil then
            if SILE.settings.declarations["lilypond." .. name] then
               SILE.settings:set("lilypond." .. name, value)
            else
               SU.warn("Unknown LilyPond setting: " .. key)
            end
         end
      end
   end, "Set global options for LilyPond scores")

   -- lyluatex command names (see docs/options.md).
   self:registerCommand("lily", function (options, content)
      SILE.call("lilypond", options, content)
   end, "Alias of \\lilypond")

   self:registerCommand("includely", function (options, content)
      SILE.call("lilypondfile", options, content)
   end, "Alias of \\lilypondfile")

   self:registerCommand("lysetup", function (options, content)
      SILE.call("lilypondsetup", options, content)
   end, "Alias of \\lilypondsetup")
end

-- Formats accepted by the raw `music` handler: text formats only. MXL is a
-- zip archive, MSCZ is compressed and MIDI is binary, so those can only be
-- read from a file, with \musicfile.
local RAW_MUSIC_FORMATS = {
   abc = true,
   ly = true,
   mei = true,
   mscx = true,
   musicxml = true,
}

local function rawMusicFormat (options)
   local format = options.format
   if type(format) ~= "string" or format == "" or format == "auto" then
      SU.error(table.concat({
         "The raw music handler needs a format.",
         "Write \\begin[type=music, format=abc]{raw} ... \\end{raw},",
         "with format one of: abc, mei, musicxml, mscx, ly.",
         "Binary formats (mxl, mscz, midi) can only be read from a file, with \\musicfile.",
      }, "\n"))
   end
   format = format:lower()
   if MUSIC_FORMATS[format] and not RAW_MUSIC_FORMATS[format] then
      SU.error("Music format " .. format .. " cannot be used in a raw block: "
         .. "it is binary. Use \\musicfile{...} instead; "
         .. "raw blocks accept abc, mei, musicxml, mscx and ly.")
   end
   if not RAW_MUSIC_FORMATS[format] then
      SU.error("Unknown music format for a raw block: " .. format
         .. " (accepted: abc, mei, musicxml, mscx, ly)")
   end
   return format
end

function package:registerRawHandlers ()
   self:registerRawHandler("lilypond", function (options, content)
      local code = content[1] or ""
      local opts = resolveOptions(options, "raw")
      printBefore(opts, code)
      render(prepareCode(code, opts), opts)
   end)
   -- One raw handler for every music format, so that short names like `abc`
   -- or `mei` do not collide with raw handlers of other packages.
   self:registerRawHandler("music", function (options, content)
      local format = rawMusicFormat(options)
      local source = content[1] or ""
      local opts = resolveOptions(options, "raw")
      local code = convertToLilypond(source, format, opts)
      printBefore(opts, code)
      render(prepareCode(code, opts), opts)
   end)
end

return package
