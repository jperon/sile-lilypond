-- LilyPond package for SILE.
--
-- Integrates LilyPond music in a SILE document, in the spirit of lyluatex
-- for LuaLaTeX, but without any TeX dependency.
--
-- Main commands:
--   \lilypond[options]{code}
--   \begin[options]{lilypond} ... \end{lilypond}
--   \lilypondfile[options]{path.ly}
--   \lilypondsetup[options]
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
   local pipe = io.popen(cmd .. " 2>&1")
   if not pipe then return false, "Could not run command: " .. cmd end
   local output = pipe:read("*a") or ""
   local a, b, c = pipe:close()
   local success
   if a == true then
      success = true
   elseif type(a) == "number" then
      success = (a == 0)
   elseif a == nil and b == "exit" and c == 0 then
      success = true
   else
      success = false
   end
   return success, output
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

local function lilypondSource (code, opts)
   if opts.fullpage then
      return code
   end
   local pieces = {
      systemsPreamble(),
      ("#(set-global-staff-size %s)"):format(opts.staffsize),
      table.concat({
         "\\paper {",
         ("  line-width = %.4f\\pt"):format(opts.linewidth),
         ("  indent = %.4f\\pt"):format(opts.indent),
         "  ragged-right = ##t",
         "}",
      }, "\n"),
   }
   -- A top-level \header before a \book applies to the implicit book that
   -- wraps it and may cause warnings; skip it when the user provides a book.
   if not code:find("\\book", 1, true) then
      pieces[#pieces + 1] = "\\header { tagline = ##f }"
   end
   pieces[#pieces + 1] = code
   return table.concat(pieces, "\n") .. "\n"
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
   if opts.includedir then
      cmdParts[#cmdParts + 1] = "-I " .. shellquote(opts.includedir)
   end
   cmdParts[#cmdParts + 1] = "-o " .. shellquote(prefix)
   cmdParts[#cmdParts + 1] = shellquote(lyfile)
   local cmd = table.concat(cmdParts, " ")

   local ok, output = runCommand(cmd)
   local files = collectOutputs(prefix)
   if not ok or #files == 0 then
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
   if opts.insert == "inline" then
      for i, src in ipairs(files) do
         local width = fittedWidth(src, opts.linewidth)
         SILE.call("img", { src = src, width = ("%.4fpt"):format(width) })
         if i < #files then
            SILE.typesetter:pushGlue(SILE.types.length("0.5em"))
         end
      end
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
      for i, src in ipairs(files) do
         local width = fittedWidth(src, opts.linewidth)
         SILE.call("img", { src = src, width = ("%.4fpt"):format(width) })
         SILE.typesetter:leaveHmode()
         if i < #files then
            SILE.typesetter:pushVglue(opts.systemspacing)
         end
      end
   end
end

-- ---------------------------------------------------------------------------
-- Options
-- ---------------------------------------------------------------------------

local function resolveOptions (options, defaultInline)
   local function setting (name)
      return SILE.settings:get("lilypond." .. name)
   end

   local opts = {}

   local insert = options.insert or setting("insert")
   if SU.boolean(options.inline, setting("inline")) then insert = "inline" end
   if SU.boolean(options.fullpage, setting("fullpage")) then insert = "fullpage" end
   if defaultInline and not options.insert and options.inline == nil and options.fullpage == nil
      and not setting("fullpage") then
      insert = "inline"
   end
   opts.insert = insert
   opts.fullpage = (insert == "fullpage")

   -- Like lyluatex: staffsize 0 means "use the current font size", and
   -- inline fragments default to a smaller staff (staffsize / 1.5).
   -- lyluatex computes lib.current_font_size()/39321.6, where
   -- current_font_size is in scaled points (65536 sp = 1 pt) and
   -- 39321.6 = 65536 * 0.6: the staff size is the font size in points
   -- divided by 0.6 (12 pt -> 20), not the font size itself.
   local staffsize = options.staffsize and SU.cast("number", options.staffsize)
      or setting("staffsize")
   if staffsize == 0 then staffsize = currentFontSize() / 0.6 end
   if insert == "inline" then
      local inlinestaffsize = options.inlinestaffsize
         and SU.cast("number", options.inlinestaffsize)
         or setting("inlinestaffsize")
      if inlinestaffsize == 0 then inlinestaffsize = staffsize / 1.5 end
      staffsize = inlinestaffsize
   end
   opts.staffsize = staffsize

   local linewidth = options.linewidth or setting("linewidth")
   if linewidth and SU.cast("measurement", linewidth):tonumber() > 0 then
      opts.linewidth = SU.cast("measurement", linewidth):tonumber()
   else
      local frame = SILE.typesetter.frame
      opts.linewidth = frame and frame:getLineWidth():tonumber() or 400
   end

   local indent = options.indent
   if indent == nil then indent = setting("indent") end
   opts.indent = SU.cast("measurement", indent):tonumber()

   opts.tmpdir = options.tmpdir or setting("tmpdir")
   opts.program = options.program or setting("program")

   local spacing = options.systemspacing
   if spacing == nil then spacing = setting("systemspacing") end
   opts.systemspacing = SU.cast("vglue", spacing)

   opts.nocache = SU.boolean(options.nocache, setting("nocache"))

   return opts
end

-- ---------------------------------------------------------------------------
-- Package setup
-- ---------------------------------------------------------------------------

function package:_init (options)
   base._init(self, options)
   self:loadPackage("image")
end

function package:declareSettings ()
   SILE.settings:declare({
      parameter = "lilypond.staffsize",
      type = "number",
      default = 0,
      help = "Default staff size for LilyPond scores (0 means the current font size)",
   })
   SILE.settings:declare({
      parameter = "lilypond.inlinestaffsize",
      type = "number",
      default = 0,
      help = "Staff size for inline LilyPond fragments (0 means staffsize / 1.5)",
   })
   SILE.settings:declare({
      parameter = "lilypond.linewidth",
      type = "length",
      default = SILE.types.length(0),
      help = "Line width of LilyPond scores (0 means the current frame width)",
   })
   SILE.settings:declare({
      parameter = "lilypond.indent",
      type = "length",
      default = SILE.types.length(0),
      help = "Indentation of LilyPond systems",
   })
   SILE.settings:declare({
      parameter = "lilypond.tmpdir",
      type = "string",
      default = "tmp-ly",
      help = "Directory used to cache compiled LilyPond scores",
   })
   SILE.settings:declare({
      parameter = "lilypond.program",
      type = "string",
      default = "lilypond",
      help = "LilyPond executable",
   })
   SILE.settings:declare({
      parameter = "lilypond.insert",
      type = "string",
      default = "systems",
      help = "How scores are inserted: systems, fullpage or inline",
   })
   SILE.settings:declare({
      parameter = "lilypond.systemspacing",
      type = "length",
      default = SILE.types.length("12pt"),
      help = "Vertical space between LilyPond systems",
   })
   SILE.settings:declare({
      parameter = "lilypond.inline",
      type = "boolean",
      default = false,
      help = "Insert scores inline by default",
   })
   SILE.settings:declare({
      parameter = "lilypond.fullpage",
      type = "boolean",
      default = false,
      help = "Compile and insert scores as full pages",
   })
   SILE.settings:declare({
      parameter = "lilypond.nocache",
      type = "boolean",
      default = false,
      help = "Always recompile LilyPond scores",
   })
end

function package:registerCommands ()
   self:registerCommand("lilypond", function (options, content)
      local code = astToSource(content)
      local defaultInline = content.id ~= "environment"
      local opts = resolveOptions(options, defaultInline)
      insertImages(compile(code, opts), opts)
   end, "Typeset a LilyPond music fragment")

   self:registerCommand("lilypondfile", function (options, content)
      local path = astToSource(content):match("^%s*(.-)%s*$")
      if path == "" then
         SU.error("\\lilypondfile requires a file path")
      end
      local resolved = SILE.resolveFile(path) or path
      local file = io.open(resolved, "r")
      if not file then
         SU.error("Could not open LilyPond file: " .. path)
      end
      local code = file:read("*a")
      file:close()
      local opts = resolveOptions(options)
      opts.includedir = resolved:match("^(.*)/[^/]*$")
      insertImages(compile(code, opts), opts)
   end, "Typeset a LilyPond file")

   self:registerCommand("lilypondsetup", function (options, _)
      local keys = {}
      for key in pairs(options) do keys[#keys + 1] = key end
      table.sort(keys)
      for _, key in ipairs(keys) do
         local name = "lilypond." .. key
         if SILE.settings.declarations[name] then
            SILE.settings:set(name, options[key])
         else
            SU.warn("Unknown LilyPond setting: " .. key)
         end
      end
   end, "Set global options for LilyPond scores")
end

function package:registerRawHandlers ()
   self:registerRawHandler("lilypond", function (options, content)
      local code = content[1] or ""
      local opts = resolveOptions(options)
      insertImages(compile(code, opts), opts)
   end)
end

return package
