local util = require("obsidianus.util")

local M = {}

local OBSIDIAN_BIN = "obsidian"

local function normalize_result(cmd, result)
  local code = result.code or 0

  return {
    cmd = cmd,
    code = code,
    stdout = util.trim(result.stdout or ""),
    stderr = util.trim(result.stderr or ""),
    ok = code == 0,
  }
end

local function parse_cli_list(stdout)
  local items = {}

  for _, line in ipairs(util.split_lines(stdout)) do
    local label = util.trim(line)
    if label ~= "" then
      local id = label

      if label:find("\t", 1, true) then
        id = util.trim(vim.split(label, "\t", { plain = true })[1])
      elseif label:find("|", 1, true) then
        id = util.trim(vim.split(label, "|", { plain = true })[1])
      end

      table.insert(items, {
        id = id,
        label = label,
      })
    end
  end

  return items
end

local function parse_path_line(line)
  local candidate = util.trim(line)
  if candidate == "" then
    return nil
  end

  candidate = candidate:gsub("^%d+[%).%-]%s*", "")
  candidate = candidate:gsub("^[-*]%s*", "")
  candidate = candidate:gsub("^[Pp]ath%s*[:=]%s*", "")
  candidate = candidate:gsub("^[Vv]ault%s*[:=]%s*", "")

  if candidate:sub(1, 1) == "~" then
    candidate = vim.fn.expand(candidate)
  end

  return vim.fs.normalize(candidate)
end

function M.run(args, opts)
  opts = opts or {}
  local bin = opts.bin or OBSIDIAN_BIN
  local cmd = { bin }
  vim.list_extend(cmd, args or {})

  if vim.fn.executable(bin) ~= 1 then
    return {
      cmd = cmd,
      code = 127,
      stdout = "",
      stderr = "obsidian executable was not found in $PATH",
      ok = false,
    }
  end

  local result = vim.system(cmd, {
    cwd = opts.cwd,
    env = opts.env,
    text = true,
    timeout = opts.timeout,
  }):wait()

  return normalize_result(cmd, result)
end

function M.notify_failure(result, context)
  local reason = result.stderr ~= "" and result.stderr or result.stdout
  if reason == "" then
    reason = "exit code " .. tostring(result.code)
  end

  local message = context and (context .. ": " .. reason) or reason
  util.notify(message, vim.log.levels.ERROR)
end

function M.vault_path(opts)
  local result = M.run({ "vault", "info=path" }, opts)
  if not result.ok then
    return result, nil
  end

  for _, line in ipairs(util.split_lines(result.stdout)) do
    local candidate = parse_path_line(line)
    if candidate then
      return result, candidate
    end
  end

  return result, nil
end

function M.vaults(opts)
  local result = M.run({ "vaults" }, opts)
  if not result.ok then
    return result, {}
  end

  local paths = {}
  for _, line in ipairs(util.split_lines(result.stdout)) do
    local candidate = parse_path_line(line)
    if candidate then
      table.insert(paths, candidate)
    end
  end

  return result, paths
end

function M.create(path, opts)
  opts = opts or {}
  local args = { "create", path }

  if opts.template and opts.template ~= "" then
    table.insert(args, "template=" .. opts.template)
  end

  return M.run(args, opts)
end

function M.daily(opts)
  opts = opts or {}
  local args = { "daily" }

  if opts.info == "path" then
    args = { "daily", "info=path" }
  end

  return M.run(args, opts)
end

function M.templates(opts)
  local result = M.run({ "templates" }, opts)
  if not result.ok then
    return result, {}
  end

  return result, parse_cli_list(result.stdout)
end

function M.search(query, opts)
  local args = { "search" }
  if query and query ~= "" then
    table.insert(args, query)
  end

  return M.run(args, opts)
end

function M.open(path, opts)
  return M.run({ "open", path }, opts)
end

function M.command(id, opts)
  return M.run({ "command", id }, opts)
end

return M
