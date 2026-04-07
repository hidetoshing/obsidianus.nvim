local cli = require("obsidianus.cli")
local completion = require("obsidianus.completion")
local util = require("obsidianus.util")
local vault = require("obsidianus.vault")

local M = {}

local function strip_wikilink_markup(text)
  local value = util.trim(text or "")
  value = value:gsub("^%[%[", "")
  value = value:gsub("%]%]$", "")
  return util.trim(value)
end

function M.parse_link(text)
  local value = strip_wikilink_markup(text)

  if value == "" then
    return nil
  end

  local target_part = util.trim(vim.split(value, "|", { plain = true })[1] or "")
  local heading = nil
  local headings = {}
  local note = target_part

  if target_part:find("#", 1, true) then
    local parts = vim.split(target_part, "#", { plain = true })
    note = util.trim(parts[1] or "")
    headings = vim.tbl_map(util.trim, vim.list_slice(parts, 2))
    headings = vim.tbl_filter(function(item)
      return item ~= ""
    end, headings)
    heading = util.trim(table.concat(headings, "#"))
    if heading == "" then
      heading = nil
    end
  end

  if note == "" then
    note = nil
  end

  return {
    note = note,
    heading = heading,
    headings = headings,
    raw = value,
  }
end

function M.parse_target(text)
  local link = M.parse_link(text)
  if not link then
    return nil
  end

  return link.note
end

function M.link_at_cursor(bufnr)
  bufnr = bufnr or 0

  local line = vim.api.nvim_buf_get_lines(bufnr, vim.fn.line(".") - 1, vim.fn.line("."), false)[1] or ""
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1
  local init = 1

  while true do
    local start_col, end_col = line:find("%[%[[^%[%]]-%]%]", init)
    if not start_col then
      return nil
    end

    if col >= start_col and col <= end_col then
      local raw = line:sub(start_col, end_col)
      local parsed = M.parse_link(raw) or {}
      return {
        raw = raw,
        target = parsed.note,
        heading = parsed.heading,
        headings = parsed.headings or {},
        start_col = start_col,
        end_col = end_col,
      }
    end

    init = end_col + 1
  end
end

local function resolve_vault_root(opts)
  local vault_root, meta_or_error
  if opts.vault_root then
    return opts.vault_root
  end

  vault_root, meta_or_error = vault.resolve(opts.bufnr or 0)
  if not vault_root then
    return nil, meta_or_error
  end

  return vault_root
end

local function candidate_path_for_missing(vault_root, note)
  local normalized_note = util.ensure_markdown_extension(note)
  local candidate_path, err = util.safe_join(vault_root, normalized_note)
  if err then
    return nil, err
  end

  return candidate_path
end

function M.resolve_target(target, opts)
  opts = opts or {}
  local link = M.parse_link(target)

  if not link or not link.note then
    return nil, "wikilink target is empty"
  end

  local vault_root, err = resolve_vault_root(opts)
  if not vault_root then
    return nil, err
  end

  local normalized_target = link.note
  local items = completion.get(vault_root, { force = false })
  local lowered_target = normalized_target:lower()
  local lowered_link_target = util.strip_markdown_extension(normalized_target):lower()
  local exact_stem_match = nil

  for _, item in ipairs(items) do
    if item.link:lower() == lowered_link_target or item.rel:lower() == lowered_target or item.rel:lower() == lowered_target .. ".md" then
      return item.path
    end

    if item.stem:lower() == lowered_link_target and not exact_stem_match then
      exact_stem_match = item.path
    end
  end

  if exact_stem_match then
    return exact_stem_match
  end

  local candidate_path, candidate_err = candidate_path_for_missing(vault_root, normalized_target)
  if candidate_err then
    return nil, candidate_err
  end

  if not candidate_err and util.exists(candidate_path) then
    return candidate_path
  end

  return nil, "could not resolve wikilink target: " .. normalized_target
end

local function normalize_heading(value)
  if not value or value == "" then
    return nil
  end

  local normalized = value:lower()
  normalized = normalized:gsub("\\(.)", "%1")
  normalized = normalized:gsub("<[^>]+>", " ")
  normalized = normalized:gsub("`", "")
  normalized = normalized:gsub("[%[%]%(%)%{%}%.,!?:;\"'/_%^]", " ")
  normalized = normalized:gsub("&nbsp;", " ")
  normalized = normalized:gsub("&amp;", " and ")
  normalized = normalized:gsub("[%*_~=]+", "")
  normalized = normalized:gsub("%-", " ")
  normalized = normalized:gsub("%s+", " ")
  normalized = util.trim(normalized)

  return normalized
end

local function heading_segments(value)
  if type(value) == "table" then
    return vim.tbl_filter(function(item)
      return item and item ~= ""
    end, vim.tbl_map(util.trim, value))
  end

  if not value or value == "" then
    return {}
  end

  local parsed = M.parse_link(value)
  if parsed and parsed.heading then
    return parsed.headings or {}
  end

  return vim.tbl_filter(function(item)
    return item ~= ""
  end, vim.tbl_map(util.trim, vim.split(value, "#", { plain = true })))
end

local function stack_suffix_matches(stack, query)
  local compact_stack = {}
  for _, item in ipairs(stack) do
    if item and item ~= "" then
      table.insert(compact_stack, item)
    end
  end

  if #query == 0 or #compact_stack < #query then
    return false
  end

  local offset = #compact_stack - #query
  for index, value in ipairs(query) do
    if compact_stack[offset + index] ~= value then
      return false
    end
  end

  return true
end

local function find_heading_line_in_lines(lines, heading)
  local query_segments = heading_segments(heading)
  if vim.tbl_isempty(query_segments) then
    return nil
  end

  local normalized_query = vim.tbl_map(normalize_heading, query_segments)
  local stack = {}

  for index, line in ipairs(lines) do
    local hashes, markdown_heading = line:match("^(%s*#+)%s+(.-)%s*$")
    if markdown_heading then
      local level = #hashes:gsub("%s+", "")
      stack[level] = normalize_heading(markdown_heading)
      for deeper = level + 1, #stack do
        stack[deeper] = nil
      end

      if #normalized_query == 1 and stack[level] == normalized_query[1] then
        return index
      end

      if stack_suffix_matches(stack, normalized_query) then
        return index
      end
    end
  end

  return nil
end

function M.find_heading_line(bufnr, heading)
  local lines = vim.api.nvim_buf_get_lines(bufnr or 0, 0, -1, false)
  return find_heading_line_in_lines(lines, heading)
end

function M.jump_to_heading(bufnr, heading)
  local line = M.find_heading_line(bufnr, heading)
  if not line then
    local label = type(heading) == "table" and table.concat(heading, " > ") or tostring(heading)
    return false, "could not find heading: " .. label
  end

  vim.api.nvim_win_set_cursor(0, { line, 0 })
  return true
end

function M.create_missing_note(target, opts)
  opts = opts or {}
  local link = M.parse_link(target)
  if not link or not link.note then
    return nil, "wikilink target is empty"
  end

  local vault_root, err = resolve_vault_root(opts)
  if not vault_root then
    return nil, err
  end

  local absolute_path, path_err = candidate_path_for_missing(vault_root, link.note)
  if not absolute_path then
    return nil, path_err
  end

  local ok, ensure_err = util.ensure_dir(util.parent(absolute_path))
  if not ok then
    return nil, ensure_err
  end

  local relative_path = util.relative_to(vault_root, absolute_path) or util.ensure_markdown_extension(link.note)
  local result = cli.create(relative_path, {
    cwd = vault_root,
  })

  if not result.ok then
    return nil, result.stderr ~= "" and result.stderr or ("obsidian create failed with exit code " .. tostring(result.code))
  end

  completion.build(vault_root, { force = true })

  if not vim.tbl_isempty(link.headings or {}) then
    local current = util.read_file(absolute_path)
    if current == nil then
      current = ""
    end

    if not find_heading_line_in_lines(vim.split(current or "", "\n", { plain = true }), link.headings) then
      local heading_lines = {}
      for index, heading in ipairs(link.headings) do
        table.insert(heading_lines, string.rep("#", index) .. " " .. heading)
        if index < #link.headings then
          table.insert(heading_lines, "")
        end
      end

      local prefix = current
      if prefix ~= "" and not prefix:match("\n$") then
        prefix = prefix .. "\n"
      end
      if prefix ~= "" and not prefix:match("\n\n$") then
        prefix = prefix .. "\n"
      end

      local content = prefix .. table.concat(heading_lines, "\n") .. "\n"
      local write_ok, write_err = util.write_file(absolute_path, content)
      if not write_ok then
        return nil, write_err or ("failed to seed heading in note: " .. absolute_path)
      end
    end
  end

  return absolute_path
end

local function fallback_gx(bufnr)
  bufnr = bufnr or 0

  vim.b[bufnr].obsidianus_wikilink_setup = nil
  pcall(vim.keymap.del, "n", "gx", { buffer = bufnr })

  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(bufnr) then
      M.setup_buffer(bufnr)
    end
  end)

  local keys = vim.api.nvim_replace_termcodes("gx", true, false, true)
  vim.api.nvim_feedkeys(keys, "m", false)
end

function M.jump_under_cursor()
  local link = M.link_at_cursor(0)
  if not link or (not link.target and not link.heading) then
    fallback_gx(0)
    return
  end

  local path, err
  if link.target then
    path, err = M.resolve_target(link.raw, { bufnr = 0 })
    if not path then
      path, err = M.create_missing_note(link.raw, { bufnr = 0 })
      if not path then
        util.notify(err, vim.log.levels.WARN)
        return
      end
    end
  else
    path = util.current_buffer_path(0)
    if not path then
      util.notify("current buffer does not have a file path", vim.log.levels.WARN)
      return
    end
  end

  if not path then
    util.notify(err, vim.log.levels.WARN)
    return
  end

  if link.target then
    util.edit(path)
  end

  if link.heading then
    local ok, jump_err = M.jump_to_heading(0, link.headings or link.heading)
    if not ok then
      util.notify(jump_err, vim.log.levels.WARN)
    end
  end
end

function M.setup_buffer(bufnr)
  bufnr = bufnr or 0

  if vim.b[bufnr].obsidianus_wikilink_setup then
    return
  end

  vim.b[bufnr].obsidianus_wikilink_setup = true

  vim.cmd.highlight({ "default", "link", "ObsidianusWikiLink", "Underlined" })
  vim.api.nvim_buf_call(bufnr, function()
    vim.cmd([[syntax region ObsidianusWikiLink start=/\[\[/ end=/\]\]/ oneline keepend contains=NONE]])
  end)

  vim.keymap.set("n", "gx", function()
    require("obsidianus.wikilink").jump_under_cursor()
  end, {
    buffer = bufnr,
    silent = true,
    desc = "Jump to Obsidian WikiLink under cursor",
  })
end

return M
