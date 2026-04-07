local cli = require("obsidianus.cli")
local completion = require("obsidianus.completion")
local config = require("obsidianus.config")
local telescope = require("obsidianus.telescope")
local util = require("obsidianus.util")
local vault = require("obsidianus.vault")

local M = {}

local registered = false
local subcommands = {
  "new",
  "daily",
  "template",
  "find",
  "search",
  "open",
  "mkdir",
  "command",
}

local function resolve_vault_or_notify()
  local vault_root, meta_or_error = vault.resolve(0)
  if not vault_root then
    util.notify(meta_or_error, vim.log.levels.ERROR)
    return nil
  end

  return vault_root, meta_or_error
end

local function note_path_suggestion()
  local notes_subdir = config.get().notes_subdir or ""
  local basename = os.date("%Y-%m-%d-%H%M%S")

  if notes_subdir == "" then
    return basename
  end

  return util.join_paths(notes_subdir, basename)
end

local function normalize_relative_note_path(input)
  local value = util.trim(input)
  if value == "" then
    return nil, "note path is required"
  end

  return util.ensure_markdown_extension(value)
end

local function prompt_note_path(opts, on_confirm)
  vim.ui.input({
    prompt = opts.prompt or "Obsidian note path: ",
    default = opts.default or note_path_suggestion(),
  }, function(input)
    if input == nil then
      return
    end

    on_confirm(input)
  end)
end

local function open_relative_note(vault_root, relative_path, opts)
  opts = opts or {}

  local note_path = relative_path
  if opts.ensure_extension ~= false then
    note_path = util.ensure_markdown_extension(relative_path)
  end

  local absolute_path, err = util.safe_join(vault_root, note_path)
  if not absolute_path then
    util.notify(err, vim.log.levels.ERROR)
    return
  end

  if not util.exists(absolute_path) then
    util.notify("note does not exist: " .. note_path, vim.log.levels.ERROR)
    return
  end

  util.edit(absolute_path)
end

local function create_note(vault_root, requested_path, opts)
  opts = opts or {}

  local relative_path, err = normalize_relative_note_path(requested_path)
  if not relative_path then
    util.notify(err, vim.log.levels.ERROR)
    return
  end

  local absolute_path, path_err = util.safe_join(vault_root, relative_path)
  if not absolute_path then
    util.notify(path_err, vim.log.levels.ERROR)
    return
  end

  local ok, ensure_err = util.ensure_dir(util.parent(absolute_path))
  if not ok then
    util.notify(ensure_err, vim.log.levels.ERROR)
    return
  end

  local result = cli.create(relative_path, {
    cwd = vault_root,
    template = opts.template,
  })

  if not result.ok then
    cli.notify_failure(result, "obsidian create failed")
    return
  end

  local wrote, write_err = util.edit_and_write(absolute_path)
  if not wrote then
    util.notify("note was created and opened, but could not be saved: " .. tostring(write_err), vim.log.levels.WARN)
  end

  completion.build(vault_root, { force = true })
end

local function parse_search_results(stdout, vault_root)
  local items = {}

  for _, line in ipairs(util.split_lines(stdout)) do
    local path, lnum, col, text = line:match("^([^:]+):(%d+):(%d+):(.*)$")
    if path and lnum and col then
      local filename = path
      if not util.is_absolute(filename) then
        local resolved = util.safe_join(vault_root, filename)
        filename = resolved or filename
      end

      table.insert(items, {
        filename = filename,
        lnum = tonumber(lnum),
        col = tonumber(col),
        text = util.trim(text),
      })
    else
      table.insert(items, {
        text = line,
      })
    end
  end

  return items
end

local function normalize_candidate_path(vault_root, candidate)
  local value = util.trim(candidate)
  if value == "" then
    return nil
  end

  value = value:gsub("^%d+[%).%-]%s*", "")
  value = value:gsub("^[-*]%s*", "")
  value = value:gsub("^[Pp]ath%s*[:=]%s*", "")
  value = value:gsub("^[Ff]ile%s*[:=]%s*", "")
  value = value:gsub("^[Nn]ote%s*[:=]%s*", "")
  value = value:gsub("^[Cc]reated%s*[:=]%s*", "")
  value = value:gsub("^[Oo]pened%s*[:=]%s*", "")

  if value:sub(1, 1) == "~" then
    value = vim.fn.expand(value)
  end

  if util.is_absolute(value) then
    return util.normalize(value)
  end

  if value:find("%.md$") then
    local joined, err = util.safe_join(vault_root, value)
    if not err then
      return joined
    end
  end

  return nil
end

local function resolve_daily_note_path(vault_root, outputs)
  local fallback = nil

  for _, output in ipairs(outputs or {}) do
    for _, line in ipairs(util.split_lines(output)) do
      local candidate = normalize_candidate_path(vault_root, line)
      if candidate then
        if util.exists(candidate) then
          return candidate
        end

        fallback = fallback or candidate
      end
    end
  end

  return fallback
end

local function require_telescope_picker()
  if config.get().picker ~= "telescope" then
    util.notify("only `picker = \"telescope\"` is supported in Phase 1", vim.log.levels.ERROR)
    return false
  end

  return true
end

function M.root()
  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  vim.cmd.cd(vim.fn.fnameescape(vault_root))
  util.notify("changed directory to vault root: " .. vault_root)
end

function M.new(raw_path)
  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  if raw_path and util.trim(raw_path) ~= "" then
    create_note(vault_root, raw_path)
    return
  end

  prompt_note_path({}, function(input)
    create_note(vault_root, input)
  end)
end

function M.daily()
  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  local result = cli.daily({ cwd = vault_root })
  if not result.ok then
    cli.notify_failure(result, "obsidian daily failed")
    return
  end

  local info_result = cli.daily({
    cwd = vault_root,
    info = "path",
  })

  local daily_path = resolve_daily_note_path(vault_root, {
    result.stdout,
    result.stderr,
    info_result.ok and info_result.stdout or "",
    info_result.ok and info_result.stderr or "",
  })

  if daily_path then
    util.edit(daily_path)
    completion.build(vault_root, { force = true })
    return
  end

  util.notify("obsidian daily succeeded, but the daily note path could not be determined", vim.log.levels.WARN)
end

function M.template()
  if not require_telescope_picker() then
    return
  end

  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  local result, templates = cli.templates({ cwd = vault_root })
  if not result.ok then
    cli.notify_failure(result, "obsidian templates failed")
    return
  end

  if vim.tbl_isempty(templates) then
    util.notify("obsidian templates returned no templates", vim.log.levels.WARN)
    return
  end

  local ok, err = telescope.pick_templates(templates, function(selected)
    prompt_note_path({
      prompt = "Obsidian note path for template: ",
    }, function(input)
      create_note(vault_root, input, {
        template = selected.id,
      })
    end)
  end)

  if not ok then
    util.notify(err, vim.log.levels.ERROR)
  end
end

function M.find()
  if not require_telescope_picker() then
    return
  end

  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  local notes = completion.build(vault_root, { force = true })
  if vim.tbl_isempty(notes) then
    util.notify("no markdown notes were found in the vault", vim.log.levels.WARN)
    return
  end

  local ok, err = telescope.pick_notes(notes, function(selected)
    util.edit(selected.path)
  end)

  if not ok then
    util.notify(err, vim.log.levels.ERROR)
  end
end

function M.search(query)
  local trimmed_query = util.trim(query)
  if trimmed_query == "" then
    util.notify("usage: :Obsidian search [query...]", vim.log.levels.ERROR)
    return
  end

  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  local result = cli.search(trimmed_query, { cwd = vault_root })
  if not result.ok then
    cli.notify_failure(result, "obsidian search failed")
    return
  end

  local items = parse_search_results(result.stdout, vault_root)
  if vim.tbl_isempty(items) then
    util.notify("obsidian search returned no results", vim.log.levels.INFO)
    return
  end

  vim.fn.setqflist({}, " ", {
    title = "Obsidian search: " .. trimmed_query,
    items = items,
  })
  vim.cmd.copen()
end

function M.open(raw_path)
  local target = util.trim(raw_path)
  if target == "" then
    util.notify("usage: :Obsidian open [path]", vim.log.levels.ERROR)
    return
  end

  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  open_relative_note(vault_root, target)
end

function M.mkdir(raw_path)
  local relative_path = util.trim(raw_path)
  if relative_path == "" then
    util.notify("usage: :Obsidian mkdir [path]", vim.log.levels.ERROR)
    return
  end

  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  local absolute_path, err = util.safe_join(vault_root, relative_path)
  if not absolute_path then
    util.notify(err, vim.log.levels.ERROR)
    return
  end

  local ok, mkdir_err = util.ensure_dir(absolute_path)
  if not ok then
    util.notify(mkdir_err, vim.log.levels.ERROR)
    return
  end

  util.notify("created directory: " .. relative_path)
end

function M.command(id)
  local trimmed_id = util.trim(id)
  if trimmed_id == "" then
    util.notify("usage: :Obsidian command [id]", vim.log.levels.ERROR)
    return
  end

  local vault_root = resolve_vault_or_notify()
  if not vault_root then
    return
  end

  local result = cli.command(trimmed_id, { cwd = vault_root })
  if not result.ok then
    cli.notify_failure(result, "obsidian command failed")
    return
  end

  util.notify("obsidian command succeeded: " .. trimmed_id)
end

function M.complete(arglead, cmdline, _)
  local args = vim.split(cmdline, "%s+", { trimempty = true })
  if #args <= 2 then
    return vim.tbl_filter(function(item)
      return vim.startswith(item, arglead)
    end, subcommands)
  end

  return {}
end

function M.execute(opts)
  local raw = util.trim(opts.args or "")
  if raw == "" then
    M.root()
    return
  end

  local subcommand, rest = raw:match("^(%S+)%s*(.-)%s*$")
  rest = rest or ""

  if subcommand == "new" then
    M.new(rest)
  elseif subcommand == "daily" then
    M.daily()
  elseif subcommand == "template" then
    M.template()
  elseif subcommand == "find" then
    M.find()
  elseif subcommand == "search" then
    M.search(rest)
  elseif subcommand == "open" then
    M.open(rest)
  elseif subcommand == "mkdir" then
    M.mkdir(rest)
  elseif subcommand == "command" then
    M.command(rest)
  else
    util.notify("unknown Obsidian subcommand: " .. subcommand, vim.log.levels.ERROR)
  end
end

function M.register()
  if registered then
    return
  end

  registered = true
  vim.api.nvim_create_user_command("Obsidian", function(opts)
    require("obsidianus.commands").execute(opts)
  end, {
    nargs = "*",
    complete = function(arglead, cmdline, cursorpos)
      return require("obsidianus.commands").complete(arglead, cmdline, cursorpos)
    end,
    desc = "Obsidian CLI-first integration",
  })
end

return M
