local M = {}

local LEVEL2 = { "Assembly", "Board", "Officer", "Secretariat" }
local LEVEL3 = {
  "Council of (to) the Assembly",
  "Council of (to) the Board",
  "Executive Committee",
  "Technical (R&D) Committee",
  "Commission of Discipline",
  "Commission of Inquiry",
  "Functional Group",
  "Administrative Group",
  "Working Group",
  "Special Interest Group",
}

local function set(list)
  local s = {}
  for _, v in ipairs(list) do
    s[v] = true
  end
  return s
end

M.units = { level2 = set(LEVEL2), level3 = set(LEVEL3) }

M.prose = { name = true, title = true }

function M.prose_field(k)
  return M.prose[k:match("([^_]+)$")] == true
end

M.instruments = {
  CCLA = {
    title = "Corporate Contributor License Agreement",
    subtitle = "CCLA",
    refno = "A/1/RES/1[U/N]",
    issued = "2026-09-19",
    unit2 = "Board",
    unit3 = "Executive Committee",
    forms = {
      {
        "sig",
        {
          { "Entity legal name:", "entity_name" },
          { "Representative (CCLA only):", "rep_title", "Contact email:", "contact_email" },
          { seal = "Seal (affix imprint below):" },
          { "Date:", "date", "Signature (sign or commit ref):", "signature" },
        },
      },
      {
        "sched",
        {
          {
            schedule = 3,
            fields = {
              { "Name:", "name" },
              { "Email:", "email" },
              { "Platform IDs:", "ids", "Valid from:", "from" },
            },
          },
        },
      },
      {
        "tail",
        {
          { "Continuation sheets attached (number; 0 if none):", "sched_extra" },
        },
      },
    },
  },
  ICLA = {
    title = "Individual Contributor License Agreement",
    subtitle = "ICLA",
    refno = "A/1/RES/2[U/N]",
    issued = "2026-09-19",
    unit2 = "Board",
    unit3 = "Executive Committee",
    forms = {
      {
        "sig",
        {
          { "Name:", "name" },
          { "Personal email:", "email" },
          { "Platform IDs:", "platform" },
          { "Signing key fingerprint (GPG/SSH):", "keyfp" },
          { "Date:", "date", "Signature (sign or commit ref):", "signature" },
        },
      },
    },
  },
}

local ROWS = {}

local function expand(job)
  local out = {}
  for _, group in ipairs(M.instruments[job].forms) do
    local part, decls = group[1], group[2]
    for _, d in ipairs(decls) do
      if d.seal then
        out[#out + 1] = { part = part, seal = d.seal }
      elseif d.schedule then
        for i = 1, d.schedule do
          for _, f in ipairs(d.fields) do
            local labels, keys = {}, {}
            for k = 1, #f, 2 do
              labels[#labels + 1] = "Row " .. i .. ": " .. f[k]
              keys[#keys + 1] = job .. "_sched" .. i .. "_" .. f[k + 1]
            end
            out[#out + 1] = { part = part, labels = labels, keys = keys }
          end
        end
      else
        local labels, keys = {}, {}
        for k = 1, #d, 2 do
          labels[#labels + 1] = d[k]
          keys[#keys + 1] = job .. "_" .. d[k + 1]
        end
        out[#out + 1] = { part = part, labels = labels, keys = keys }
      end
    end
  end
  return out
end

function M.rows(job)
  ROWS[job] = ROWS[job] or expand(job)
  return ROWS[job]
end

function M.fields(job)
  local out = {}
  for _, r in ipairs(M.rows(job)) do
    for _, k in ipairs(r.keys or {}) do
      out[#out + 1] = k
    end
  end
  return out
end

function M.bound(job, v)
  return { v.email or "", v.platformid or "", v[job .. "_date"] or "" }
end

function M.binding(job, verghash, v)
  local b = M.bound(job, v)
  return { verghash, b[1], b[2], b[3] }
end

function M.complete(job, v)
  for _, s in ipairs(M.bound(job, v)) do
    if s == "" then
      return false
    end
  end
  return true
end

return M
