local cli = require("obsidianus.cli")
local config = require("obsidianus.config")
local util = require("obsidianus.util")

local M = {}

local function upward_search(start_path)
  if not start_path or start_path == "" then
    return nil
  end

  local matches = vim.fs.find(".obsidian", {
    path = start_path,
    upward = true,
    limit = 1,
    type = "directory",
  })

  if #matches == 0 then
    return nil
  end

  local root = util.parent(matches[1])
  if root and util.is_dir(root) then
    return root
  end

  return nil
end

function M.from_buffer(bufnr)
  local start_dir = util.current_buffer_dir(bufnr or 0)
  return upward_search(start_dir)
end

function M.resolve(bufnr)
  local errors = {}
  local vault_root = M.from_buffer(bufnr)

  if vault_root then
    return vault_root, { source = "upward-search" }
  end

  table.insert(errors, "current buffer path is not inside a directory containing `.obsidian`")

  local info_result, info_path = cli.vault_path()
  if info_result.ok and info_path and util.is_dir(info_path) then
    return info_path, { source = "obsidian vault info=path" }
  end

  if not info_result.ok then
    table.insert(errors, "`obsidian vault info=path` failed: " .. (info_result.stderr ~= "" and info_result.stderr or ("exit code " .. info_result.code)))
  else
    table.insert(errors, "`obsidian vault info=path` did not return an existing directory")
  end

  local vaults_result, known_vaults = cli.vaults()
  if vaults_result.ok then
    for _, path in ipairs(known_vaults) do
      if util.is_dir(path) then
        return path, { source = "obsidian vaults" }
      end
    end

    table.insert(errors, "`obsidian vaults` did not return an existing directory")
  else
    table.insert(errors, "`obsidian vaults` failed: " .. (vaults_result.stderr ~= "" and vaults_result.stderr or ("exit code " .. vaults_result.code)))
  end

  local default_vault = config.get().default_vault
  if default_vault and default_vault ~= "" then
    local expanded_default = util.absolute(default_vault)
    if util.is_dir(expanded_default) then
      return expanded_default, { source = "setup().default_vault" }
    end

    table.insert(errors, "`default_vault` does not exist: " .. default_vault)
  else
    table.insert(errors, "`default_vault` is not configured")
  end

  return nil, "failed to resolve Obsidian vault root:\n- " .. table.concat(errors, "\n- ")
end

function M.templates_dir(vault_root)
  local templates_dir = config.get().templates_dir
  if util.is_absolute(templates_dir) then
    return util.absolute(templates_dir)
  end

  return util.join_paths(vault_root, templates_dir)
end

return M
