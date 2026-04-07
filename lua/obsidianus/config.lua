local M = {}

local defaults = {
  default_vault = nil,
  templates_dir = "Templates",
  picker = "telescope",
  notes_subdir = "",
}

local options = vim.deepcopy(defaults)

local function normalize_opts(opts)
  local normalized = vim.deepcopy(opts or {})

  if normalized.default_vault ~= nil and normalized.default_vault ~= "" then
    normalized.default_vault = vim.fs.normalize(vim.fn.expand(normalized.default_vault))
  else
    normalized.default_vault = nil
  end

  if normalized.templates_dir == nil or normalized.templates_dir == "" then
    normalized.templates_dir = defaults.templates_dir
  end

  if normalized.picker == nil or normalized.picker == "" then
    normalized.picker = defaults.picker
  end

  if normalized.notes_subdir == nil then
    normalized.notes_subdir = defaults.notes_subdir
  end

  return normalized
end

function M.setup(opts)
  options = vim.tbl_deep_extend("force", vim.deepcopy(defaults), normalize_opts(opts))
  return options
end

function M.get()
  return options
end

function M.defaults()
  return vim.deepcopy(defaults)
end

return M
