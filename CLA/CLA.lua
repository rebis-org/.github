local kernel = assert(dofile("kernel.lua"))
local A = assert(dofile("agreements.lua"))

local function q(s)
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

local function sh(cmd)
  local ok, how, code = os.execute(cmd)
  if ok ~= true and ok ~= 0 then
    error(string.format("command failed (%s %s): %s", tostring(how), tostring(code), cmd), 0)
  end
end

local function capture(cmd)
  local p = assert(io.popen(cmd, "r"))
  local out = p:read("a")
  assert(p:close(), "command failed: " .. cmd)
  return out
end

local function read(path)
  local f = assert(io.open(path, "rb"), "missing " .. path)
  local s = f:read("a")
  f:close()
  return s
end

local function write(path, s)
  local f = assert(io.open(path, "wb"), "cannot write " .. path)
  f:write(s)
  f:close()
end

local ENV

local function env()
  if not ENV then
    local f = assert(io.open(".env", "r"), "missing .env (copy .env.example)")
    ENV = {}
    for line in f:lines() do
      local k, v = line:match("^%s*([A-Za-z_][A-Za-z0-9_]*)%s*=%s*(.-)%s*$")
      if k then
        ENV[k] = v
      end
    end
    f:close()
  end
  return ENV
end

local function tool(k)
  local v = env()[k]
  assert(v and v ~= "", k .. " missing in .env")
  return v
end

local function qpdf()
  local v = env().QPDF
  if v and v ~= "" then
    return v
  end
  return "qpdf"
end

local ZERO = string.rep("0", 32)

local function normalize(path)
  local s, n =
    read(path):gsub("/ID %[ <%x+> <%x+> %]", "/ID [ <" .. ZERO .. "> <" .. ZERO .. "> ]", 1)
  assert(n == 1, "trailer ID not found exactly once in " .. path)
  write(path, s)
end

local function pdf_text(path)
  return (capture("pdftotext " .. q(path) .. " -"):gsub("%s+", ""))
end

local function unmapped(s)
  return (
    s:gsub("’", "'"):gsub("–", "--"):gsub("—", "---"):gsub("“", "``"):gsub("”", "''")
  )
end

local function squash(s)
  return (s:gsub("%s+", ""))
end

local function vh_text(a, b)
  return "\\def\\versionhashA{" .. a .. "}\n\\def\\versionhashB{" .. b .. "}\n"
end

local function read_vh(job)
  local a, b = read(job .. ".vh"):match("\\def\\versionhashA{(%x+)}%s*\\def\\versionhashB{(%x+)}")
  assert(a and b, "cannot parse " .. job .. ".vh")
  return a .. b
end

local function luatex(dir, args)
  return "cd "
    .. q(dir)
    .. " && "
    .. q(tool("LUATEX"))
    .. " --fmt=minim --interaction=nonstopmode "
    .. args
end

local function compile(job, dir, quiet)
  sh(luatex(dir, job .. ".tex" .. (quiet and " > /dev/null" or "")))
end

local function count(s, pat)
  local n = 0
  for _ in s:gmatch(pat) do
    n = n + 1
  end
  return n
end

local function verify(job, dir)
  dir = dir or "."
  local pdf = dir .. "/" .. job .. ".pdf"
  assert(kernel.selftest())
  print("lib OK")
  local raw = read(pdf)
  assert(raw:sub(1, 5) == "%PDF-", pdf .. " is not a PDF")
  assert(raw:find(string.rep("V", 64), 1, true) == nil, pdf .. " still carries the placeholder")
  local tmp = dir .. "/" .. job .. "-qdf.tmp.pdf"
  sh(qpdf() .. " --qdf --object-streams=disable " .. q(pdf) .. " " .. q(tmp))
  local expanded = read(tmp)
  os.remove(tmp)
  assert(expanded:find("/AcroForm", 1, true) ~= nil, pdf .. " lacks an AcroForm dictionary")
  local widgets = count(expanded, "/Subtype /Widget")
  print(job .. ".pdf widgets: " .. widgets)
  local want = #A.fields(job)
  assert(widgets == want, pdf .. " widget count is not " .. want)
  local ap = count(expanded, "/AP%s+<<%s+/N%s+%d+%s+0%s+R%s*>>")
  print(job .. ".pdf appearances: " .. ap)
  assert(ap == widgets, pdf .. " appearance count is not " .. widgets)
  local bangs = 0
  for line in io.lines(dir .. "/" .. job .. ".log") do
    if line:sub(1, 1) == "!" then
      bangs = bangs + 1
    end
  end
  print(job .. ".log bang lines: " .. bangs)
  assert(bangs == 0, job .. ".log contains TeX errors")
  sh(qpdf() .. " --check " .. q(pdf))
  print("VERIFY OK: " .. pdf)
end

local function build(job, dir)
  dir = dir or "."
  local vh = dir .. "/" .. job .. ".vh"
  local blank = string.rep("V", 32)
  write(vh, vh_text(blank, blank))
  compile(job, dir)
  normalize(dir .. "/" .. job .. ".pdf")
  local h = kernel.sha256(read(dir .. "/" .. job .. ".pdf"))
  write(vh, vh_text(h:sub(1, 32), h:sub(33)))
  compile(job, dir)
  normalize(dir .. "/" .. job .. ".pdf")
  verify(job, dir)
  print(job .. " " .. h)
  return h
end

local function archive(job)
  sh(
    luatex(
      ".",
      "--jobname="
        .. job
        .. "-A2b "
        .. q("\\pdfalevel 2b\\def\\CLAARCHIVAL{}\\input " .. job .. ".tex")
    )
  )
  normalize(job .. "-A2b.pdf")
  local out = capture(q(tool("VERAPDF")) .. " -f 2b " .. q(job .. "-A2b.pdf"))
  assert(out:find('isCompliant="true"', 1, true), job .. "-A2b.pdf is not PDF/A-2b compliant")
  print(job .. "-A2b.pdf verified")
end

local function scratch(name, body)
  sh("rm -rf " .. q(name) .. " && mkdir " .. q(name))
  sh("cp *.tex *.lua minim.fmt LOGO.pdf " .. q(name) .. "/")
  local ok, err = pcall(body, name)
  sh("rm -rf " .. q(name))
  assert(ok, err)
end

local function registry()
  local out = {}
  for line in (read("VERSIONS"):gmatch("[^\n]+")) do
    local job, h = line:match("^(%S+) (%x+)$")
    if job then
      out[job] = h
    end
  end
  return out
end

local function blob(path)
  local p = assert(io.popen("git show :./" .. q(path), "r"))
  local s = p:read("a")
  assert(p:close(), "cannot read " .. path .. " from the index")
  return s
end

local function pristine(jobs)
  scratch(".pristine", function(dir)
    local want = registry()
    for _, job in ipairs(jobs) do
      local blank = string.rep("V", 32)
      write(dir .. "/" .. job .. ".vh", vh_text(blank, blank))
      compile(job, dir, true)
      normalize(dir .. "/" .. job .. ".pdf")
      local h = kernel.sha256(read(dir .. "/" .. job .. ".pdf"))
      assert(h == want[job], job .. " pristine hash differs from VERSIONS")
    end
  end)
  print("PRISTINE MATCH")
end

local function reproduce(jobs)
  scratch(".repro", function(dir)
    for _, job in ipairs(jobs) do
      build(job, dir)
    end
    for _, job in ipairs(jobs) do
      assert(
        read(dir .. "/" .. job .. ".pdf") == read(job .. ".pdf"),
        job .. ".pdf is not reproducible"
      )
    end
  end)
  print("REPRODUCIBLE")
end

local function check(jobs)
  scratch(".check", function(dir)
    local h = {}
    for _, job in ipairs(jobs) do
      h[job] = build(job, dir)
      assert(read(dir .. "/" .. job .. ".pdf") == blob(job .. ".pdf"), job .. ".pdf is stale")
    end
    local lines = {}
    for _, job in ipairs(jobs) do
      lines[#lines + 1] = job .. " " .. h[job]
    end
    assert(table.concat(lines, "\n") .. "\n" == blob("VERSIONS"), "VERSIONS is stale")
  end)
  for line in (blob("SHA256SUMS"):gmatch("[^\n]+")) do
    local h, name = line:match("^(%x+)%s+(.+)$")
    assert(h and name, "malformed SHA256SUMS line: " .. line)
    assert(kernel.sha256(blob(name)) == h, name .. " does not match SHA256SUMS")
  end
  print("REGENERATION MATCH")
end

local function versions(jobs)
  local lines = {}
  for _, job in ipairs(jobs) do
    local h = read_vh(job)
    assert(pdf_text(job .. ".pdf"):match(string.rep("%x", 64)) == h, job .. ".pdf display mismatch")
    print(job .. " display matches registry")
    lines[#lines + 1] = job .. " " .. h
  end
  write("VERSIONS", table.concat(lines, "\n") .. "\n")
  print(table.concat(lines, "\n"))
end

local function sums(files)
  local lines = {}
  for _, name in ipairs(files) do
    lines[#lines + 1] = kernel.sha256(read(name)) .. "  " .. name
  end
  write("SHA256SUMS", table.concat(lines, "\n") .. "\n")
  print(table.concat(lines, "\n"))
end

local PLACEHOLDER = "change-me-to-a-long-random-string"

local function secret()
  local s = env().FILING_SECRET
  assert(s and s ~= "" and s ~= PLACEHOLDER, "FILING_SECRET is missing or still the placeholder")
  return s
end

local RESERVED = "\\%&#^_~${}"

local function printable(field, s)
  assert(type(s) == "string", field .. " must be a string")
  for i = 1, #s do
    local b = s:byte(i)
    local c = s:sub(i, i)
    assert(
      b >= 32 and b <= 126 and not RESERVED:find(c, 1, true),
      field .. ": character not permitted at byte " .. i .. " (printable US-ASCII, single line)"
    )
  end
end

local function filed(job, path)
  assert(A.instruments[job], "job must be CCLA or ICLA")
  local key = secret()
  local v = assert(loadfile(path), "cannot load " .. path)()
  local fields = A.fields(job)
  local allowed = { verghash = true, email = true, platformid = true }
  for _, k in ipairs(fields) do
    allowed[k] = true
  end
  for k in pairs(v) do
    assert(allowed[k], "unknown value key: " .. tostring(k))
  end
  for _, k in ipairs(fields) do
    v[k] = v[k] or ""
    printable(k, v[k])
  end
  for _, k in ipairs({ "email", "platformid" }) do
    v[k] = v[k] or ""
    printable(k, v[k])
  end
  assert(
    v.verghash == read_vh(job),
    "verghash does not match " .. job .. ".vh (wrong instrument version)"
  )
  assert(A.complete(job, v), "email, platformid and " .. job .. "_date are required")

  local digest = kernel.digest(A.binding(job, v.verghash, v))
  local checkcode = kernel.check_code(key, digest)

  local lines = { "% generated by CLA.lua filed; deleted after the run" }
  for _, k in ipairs(fields) do
    lines[#lines + 1] = "\\docfield{" .. k .. "}{" .. v[k] .. "}"
  end
  lines[#lines + 1] = "\\docfield{email}{" .. v.email .. "}"
  lines[#lines + 1] = "\\docfield{platformid}{" .. v.platformid .. "}"
  lines[#lines + 1] = "\\docfield{check}{" .. checkcode .. "}"
  write("values.tex", table.concat(lines, "\n") .. "\n")
  sh("chmod 600 values.tex")

  local out = job .. "-filed.pdf"
  local ok, err = pcall(function()
    sh(
      luatex(
        ".",
        "--jobname="
          .. job
          .. "-filed "
          .. q("\\def\\CLAFILED{}\\input " .. job .. ".tex")
          .. " > "
          .. job
          .. "-filed.stdout 2>&1"
      )
    )
    normalize(out)
    assert(read(out):find("/AcroForm", 1, true) == nil, "live AcroForm remains in " .. out)
    local text = unmapped(pdf_text(out))
    assert(text:find(string.rep("V", 8), 1, true) == nil, "unstamped placeholder in " .. out)
    assert(text:find(digest, 1, true), "footer digest missing from " .. out)
    assert(text:find("CHECK:" .. checkcode, 1, true), "footer check code missing from " .. out)
    for _, k in ipairs(fields) do
      local want = squash(v[k])
      assert(want == "" or text:find(want, 1, true), out .. " lost the value of " .. k)
    end
    if env().QPDF and env().QPDF ~= "" then
      sh(qpdf() .. " --check " .. out)
    end
  end)
  os.remove("values.tex")
  assert(ok, err)

  print("digest:     " .. digest)
  print("check code: " .. checkcode)
  print("filed copy: " .. out)
end

local function mint(hex)
  assert(#hex == 64 and hex:match("^%x+$"), "digest must be 64 hex characters")
  print(kernel.check_code(secret(), hex:lower()))
end

local function each(fn)
  return function(...)
    for _, a in ipairs({ ... }) do
      fn(a)
    end
  end
end

local function list(fn)
  return function(...)
    fn({ ... })
  end
end

local CMD = {
  build = each(build),
  archive = each(archive),
  versions = list(versions),
  sums = list(sums),
  pristine = list(pristine),
  reproduce = list(reproduce),
  check = list(check),
  filed = filed,
  code = mint,
  fmt = function()
    sh(q(tool("LUATEX")) .. " --ini minim.ini")
  end,
  logo = function()
    sh(q(tool("RSVG")) .. " -f pdf -o LOGO.pdf " .. q(tool("SVG")))
  end,
}

local name = arg and arg[1]
local cmd = name and CMD[name]
if not cmd then
  local keys = {}
  for k in pairs(CMD) do
    keys[#keys + 1] = k
  end
  table.sort(keys)
  io.stderr:write("usage: lua CLA.lua <" .. table.concat(keys, "|") .. "> [args]\n")
  os.exit(2)
end
cmd(table.unpack(arg, 2))
