local util = require("obsidianus.util")
local vault = require("obsidianus.vault")

local M = {}

local cache = {}
local autocmds_ready = false

local function make_note_item(vault_root, path)
  local rel = util.relative_to(vault_root, path) or path
  rel = rel:gsub("\\", "/")

  local link = util.strip_markdown_extension(rel)
  local stem = util.strip_markdown_extension(util.basename(rel))

  return {
    path = path,
    rel = rel,
    link = link,
    stem = stem,
  }
end

local function list_with_rg(vault_root)
  if vim.fn.executable("rg") ~= 1 then
    return nil
  end

  local result = vim.system({
    "rg",
    "--files",
    "--no-config",
    "-g",
    "*.md",
    "-g",
    "!.obsidian/**",
  }, {
    cwd = vault_root,
    text = true,
  }):wait()

  if (result.code or 1) ~= 0 then
    return nil
  end

  local paths = {}
  for _, line in ipairs(util.split_lines(result.stdout or "")) do
    table.insert(paths, util.join_paths(vault_root, line))
  end

  return paths
end

local function list_with_fd(vault_root)
  if vim.fn.executable("fd") ~= 1 then
    return nil
  end

  local result = vim.system({
    "fd",
    "--type",
    "file",
    "--extension",
    "md",
    "--exclude",
    ".obsidian",
    ".",
    vault_root,
  }, {
    text = true,
  }):wait()

  if (result.code or 1) ~= 0 then
    return nil
  end

  local paths = {}
  for _, line in ipairs(util.split_lines(result.stdout or "")) do
    local candidate = util.trim(line)
    if candidate ~= "" then
      if util.is_absolute(candidate) then
        table.insert(paths, util.normalize(candidate))
      else
        table.insert(paths, util.join_paths(vault_root, candidate))
      end
    end
  end

  return paths
end

local function walk_dir(dir, acc)
  local fs = vim.uv.fs_scandir(dir)
  if not fs then
    return
  end

  while true do
    local name, file_type = vim.uv.fs_scandir_next(fs)
    if not name then
      break
    end

    if name ~= ".obsidian" then
      local full_path = util.join_paths(dir, name)
      if file_type == "directory" then
        walk_dir(full_path, acc)
      elseif file_type == "file" and name:sub(-3):lower() == ".md" then
        table.insert(acc, full_path)
      end
    end
  end
end

local function list_with_lua(vault_root)
  local paths = {}
  walk_dir(vault_root, paths)
  return paths
end

local function collect_note_paths(vault_root)
  return list_with_rg(vault_root) or list_with_fd(vault_root) or list_with_lua(vault_root)
end

function M.build(vault_root, opts)
  opts = opts or {}

  if not vault_root or vault_root == "" then
    return {}
  end

  if not opts.force and cache[vault_root] then
    return cache[vault_root].items
  end

  local paths = collect_note_paths(vault_root)
  local items = {}

  for _, path in ipairs(paths) do
    table.insert(items, make_note_item(vault_root, path))
  end

  table.sort(items, function(left, right)
    return left.rel < right.rel
  end)

  cache[vault_root] = {
    items = items,
    updated_at = vim.uv.now(),
  }

  return items
end

function M.get(vault_root, opts)
  return M.build(vault_root, opts)
end

function M.refresh_current_vault(bufnr, opts)
  local vault_root = vault.from_buffer(bufnr)
  if not vault_root then
    return
  end

  M.build(vault_root, opts)
end

local function find_wikilink_start()
  local line = vim.api.nvim_get_current_line()
  local col = vim.fn.col(".") - 1
  local before_cursor = line:sub(1, col)
  local start_col = before_cursor:match(".*()%[%[[^%[%]]*$")

  if not start_col then
    return -2
  end

  return start_col + 1
end

function M.complete_items(vault_root, base)
  local matches = {}
  local query = (base or ""):lower()

  for _, item in ipairs(M.get(vault_root)) do
    local link = item.link:lower()
    local stem = item.stem:lower()

    if query == "" or link:find(query, 1, true) or stem:find(query, 1, true) then
      table.insert(matches, {
        word = item.link,
        abbr = item.stem,
        menu = item.rel,
        info = item.path,
      })
    end
  end

  return matches
end

function M.completefunc(findstart, base)
  if findstart == 1 then
    return find_wikilink_start()
  end

  local vault_root = vault.from_buffer(0)
  if not vault_root then
    return {}
  end

  return M.complete_items(vault_root, base)
end

function M.setup()
  if autocmds_ready then
    return
  end

  autocmds_ready = true
  local group = vim.api.nvim_create_augroup("obsidianus-completion", { clear = true })

  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    pattern = "*.md",
    callback = function(args)
      require("obsidianus.completion").refresh_current_vault(args.buf, { force = false })
    end,
  })

  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    pattern = "*.md",
    callback = function(args)
      require("obsidianus.completion").refresh_current_vault(args.buf, { force = true })
    end,
  })
end

return M
