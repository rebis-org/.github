local kernel = dofile("kernel.lua")
local A = dofile("agreements.lua")

local M = { doc = {} }

local job

local function docval(k)
  return M.doc[k] or ""
end

function M.field(k, v)
  if docval(k) == "" then
    M.doc[k] = v
  end
end

local function versionhash()
  return (token.get_macro("versionhashA") or "") .. (token.get_macro("versionhashB") or "")
end

local function complete()
  return A.complete(job, M.doc)
end

local function ready()
  return complete() and docval("check") ~= ""
end

local function digest()
  return kernel.digest(A.binding(job, versionhash(), M.doc))
end

local function metadata()
  local name = docval("title") .. " (" .. docval("subtitle") .. ")"
  tex.sprint(
    "\\pdfextension info {/Title (" .. name .. ") /Author (rebis-org) /Creator (rebis-org)}"
  )
  tex.sprint("\\setmetadata dc:title {" .. name .. "}")
  tex.sprint("\\setmetadata dc:creator {rebis-org}")
  tex.sprint("\\setmetadata dc:language {en}")
end

function M.begin(name)
  local I = assert(A.instruments[name], "unknown instrument " .. tostring(name))
  job = name
  M.field("refno", I.refno)
  M.field("issued", I.issued)
  M.field("unit2", I.unit2)
  M.field("unit3", I.unit3)
  M.doc.title = I.title
  M.doc.subtitle = I.subtitle
  for _, lv in ipairs({ { "unit2", 2, "level2" }, { "unit3", 3, "level3" } }) do
    local u = docval(lv[1])
    if u ~= "" and not A.units[lv[3]][u] then
      tex.error("Unknown Level-" .. lv[2] .. " unit name")
    end
  end
  if ready() then
    tex.sprint(
      "\\runmetapost\\bcinst{beginfig(0);"
        .. kernel.barcode(docval("check"), 0.4, 1.2, 7)
        .. "endfig;}"
    )
    tex.sprint("\\boxnextmpimage\\bcinst\\barcodebox ")
  end
  metadata()
end

function M.forms(part)
  for _, r in ipairs(A.rows(job)) do
    if r.part == part then
      if r.seal then
        tex.sprint("\\noindent{\\rm " .. r.seal .. "}\\par")
        tex.sprint("\\hbox to \\hsize{\\hskip 8mm \\hrulefill \\hskip 8mm}")
        tex.sprint("\\vskip 3mm")
      elseif #r.keys == 1 then
        tex.sprint("\\formrow{" .. r.labels[1] .. "}{" .. r.keys[1] .. "}")
      else
        tex.sprint(
          "\\formrowtwo{"
            .. r.labels[1]
            .. "}{"
            .. r.keys[1]
            .. "}{"
            .. r.labels[2]
            .. "}{"
            .. r.keys[2]
            .. "}"
        )
      end
    end
  end
end

function M.filedfont(k)
  return A.prose_field(k) and "\\rm" or "\\rmverb"
end

function M.unit()
  for _, k in ipairs({ "unit2", "unit3" }) do
    local u = docval(k)
    if u ~= "" then
      tex.sprint("\\hbox{\\bf\\relax " .. (u:gsub("&", "\\&")) .. "}")
    end
  end
end

local function digestbox(hex, third)
  return "\\vbox{\\baselineskip=9pt"
    .. "\\hbox{\\monofoot\\relax "
    .. hex:sub(1, 32)
    .. "}"
    .. "\\hbox{\\monofoot\\relax "
    .. hex:sub(33, 64)
    .. "}"
    .. third
    .. "}"
end

function M.footer()
  if ready() then
    tex.sprint(
      digestbox(
        digest(),
        "\\hbox{\\monofoot\\relax CHECK: " .. docval("check") .. "}" .. "\\hbox{\\copy\\barcodebox}"
      )
    )
  elseif complete() then
    tex.sprint(digestbox(digest(), "\\hbox{\\monofoot\\relax CHECK CODE: GENERATED AT FILING}"))
  else
    tex.sprint(
      "\\vbox{\\baselineskip=9pt\\hsize=120mm\\noindent{\\rmfoot\\relax Unsigned copy. "
        .. "Barcode and check code are generated at filing.}\\par"
    )
    tex.sprint(
      "\\noindent{\\rmfoot\\relax SHA-256 "
        .. "(version-hash\\textbar email\\textbar platform-ID\\textbar date).}\\par}"
    )
  end
end

local BP_PER_MM = 72 / 25.4
local FIELD_H_MM = 10 + 25.4 / 72.27
local FIELD_W_FULL_MM = 160
local FIELD_W_HALF_MM = 76

local function appearance(w_mm, h_mm)
  local w = w_mm * BP_PER_MM
  local h = h_mm * BP_PER_MM
  local hbw = 0.5 / h
  local vbw = 0.5 / w
  local function f(x)
    return string.format("%.6f", x)
  end
  local body = table.concat({
    "1 1 1 rg 0 0 1 1 re f",
    "0.45 0.45 0.45 rg",
    "0 0 1 " .. f(hbw) .. " re f",
    "0 " .. f(1 - hbw) .. " 1 " .. f(hbw) .. " re f",
    "0 0 " .. f(vbw) .. " 1 re f",
    f(1 - vbw) .. " 0 " .. f(vbw) .. " 1 re f",
  }, "\n")
  return pdf.obj({
    type = "stream",
    string = body,
    attr = "/Type /XObject /Subtype /Form" .. " /BBox [0 0 1 1] /Matrix [" .. f(w) .. " 0 0 " .. f(
      h
    ) .. " 0 0]" .. " /Resources << >>",
    immediate = true,
  })
end

function M.appearances()
  tex.sprint("\\def\\apfullnum{" .. appearance(FIELD_W_FULL_MM, FIELD_H_MM) .. "}")
  tex.sprint("\\def\\aphalfnum{" .. appearance(FIELD_W_HALF_MM, FIELD_H_MM) .. "}")
end

return M
