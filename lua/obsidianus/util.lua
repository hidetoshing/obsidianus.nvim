local M = {}

local sep = package.config:sub(1, 1)
local sep_pattern = vim.pesc(sep)

function M.trim(value)
  if value == nil then
    return ""
  end

  return (tostring(value):gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.notify(message, level, opts)
  local notify_opts = vim.tbl_extend("force", {
    title = "obsidianus.nvim",
  }, opts or {})

  vim.schedule(function()
    vim.notify(message, level or vim.log.levels.INFO, notify_opts)
  end)
end

function M.expand(path)
  if not path or path == "" then
    return nil
  end

  return vim.fn.expand(path)
end

function M.absolute(path)
  if not path or path == "" then
    return nil
  end

  local expanded = M.expand(path)
  return vim.fs.normalize(vim.fn.fnamemodify(expanded, ":p"))
end

function M.normalize(path)
  if not path or path == "" then
    return nil
  end

  return vim.fs.normalize(path)
end

function M.is_absolute(path)
  if not path or path == "" then
    return false
  end

  if vim.fs.isabspath then
    return vim.fs.isabspath(path)
  end

  if sep == "\\" then
    return path:match("^%a:[/\\]") ~= nil or path:match("^[/\\][/\\]") ~= nil
  end

  return path:sub(1, 1) == "/"
end

function M.join_paths(...)
  local path = nil

  for _, part in ipairs({ ... }) do
    if part and part ~= "" then
      if path == nil or path == "" then
        path = part
      else
        path = path:gsub(sep_pattern .. "+$", "") .. sep .. tostring(part):gsub("^" .. sep_pattern .. "+", "")
      end
    end
  end

  return path and vim.fs.normalize(path) or ""
end

function M.parent(path)
  if not path or path == "" then
    return nil
  end

  return vim.fs.dirname(path)
end

function M.exists(path)
  return path ~= nil and vim.uv.fs_stat(path) ~= nil
end

function M.is_dir(path)
  local stat = path and vim.uv.fs_stat(path) or nil
  return stat ~= nil and stat.type == "directory"
end

function M.is_file(path)
  local stat = path and vim.uv.fs_stat(path) or nil
  return stat ~= nil and stat.type == "file"
end

function M.ensure_dir(path)
  if not path or path == "" then
    return false, "directory path is empty"
  end

  local ok = vim.fn.mkdir(path, "p")
  if ok == 1 then
    return true
  end

  if M.is_dir(path) then
    return true
  end

  return false, "failed to create directory: " .. path
end

function M.current_buffer_path(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr or 0)
  if name == "" then
    return nil
  end

  return M.absolute(name)
end

function M.current_buffer_dir(bufnr)
  local path = M.current_buffer_path(bufnr)
  if path then
    return M.parent(path)
  end

  local cwd = vim.uv.cwd()
  return cwd and vim.fs.normalize(cwd) or nil
end

function M.starts_with(value, prefix)
  return value ~= nil and prefix ~= nil and value:sub(1, #prefix) == prefix
end

function M.is_subpath(path, root)
  local normalized_path = M.absolute(path)
  local normalized_root = M.absolute(root)

  if not normalized_path or not normalized_root then
    return false
  end

  return normalized_path == normalized_root or M.starts_with(normalized_path, normalized_root .. sep)
end

function M.safe_join(root, relative_path)
  if not relative_path or M.trim(relative_path) == "" then
    return nil, "path is required"
  end

  if M.is_absolute(relative_path) then
    return nil, "path must be relative to the vault root: " .. relative_path
  end

  local absolute_path = M.absolute(M.join_paths(root, relative_path))
  if not absolute_path or not M.is_subpath(absolute_path, root) then
    return nil, "path escapes the vault root: " .. relative_path
  end

  return absolute_path
end

function M.ensure_markdown_extension(path)
  if not path or path == "" then
    return path
  end

  if path:lower():sub(-3) == ".md" then
    return path
  end

  return path .. ".md"
end

function M.relative_to(root, path)
  local normalized_root = M.absolute(root)
  local normalized_path = M.absolute(path)

  if not normalized_root or not normalized_path then
    return nil
  end

  local ok, rel = pcall(vim.fs.relpath, normalized_root, normalized_path)
  if ok and rel then
    return rel
  end

  if normalized_path == normalized_root then
    return "."
  end

  local prefix = normalized_root .. sep
  if M.starts_with(normalized_path, prefix) then
    return normalized_path:sub(#prefix + 1)
  end

  return nil
end

function M.split_lines(text)
  local lines = {}

  for _, line in ipairs(vim.split(text or "", "\n", { plain = true })) do
    local trimmed = line:gsub("\r$", "")
    if trimmed ~= "" then
      table.insert(lines, trimmed)
    end
  end

  return lines
end

function M.edit(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
end

function M.edit_and_write(path)
  M.edit(path)
  return pcall(vim.cmd.write)
end

function M.read_file(path)
  local fd, err = vim.uv.fs_open(path, "r", 438)
  if not fd then
    return nil, err
  end

  local stat, stat_err = vim.uv.fs_fstat(fd)
  if not stat then
    vim.uv.fs_close(fd)
    return nil, stat_err
  end

  local content, read_err = vim.uv.fs_read(fd, stat.size, 0)
  vim.uv.fs_close(fd)

  if content == nil then
    return nil, read_err
  end

  return content
end

function M.write_file(path, content)
  local fd, err = vim.uv.fs_open(path, "w", 420)
  if not fd then
    return false, err
  end

  local ok, write_err = vim.uv.fs_write(fd, content or "", 0)
  vim.uv.fs_close(fd)

  if not ok then
    return false, write_err
  end

  return true
end

function M.basename(path)
  return path and vim.fs.basename(path) or nil
end

function M.strip_markdown_extension(path)
  if not path then
    return nil
  end

  return (path:gsub("%.md$", ""))
end

return M
