local M = {}

local function deepcopy(value)
  return vim.deepcopy(value)
end

function M.assert_eq(actual, expected, message)
  if not vim.deep_equal(actual, expected) then
    error(message or string.format("expected %s, got %s", vim.inspect(expected), vim.inspect(actual)))
  end
end

function M.assert_truthy(value, message)
  if not value then
    error(message or "expected value to be truthy")
  end
end

function M.assert_falsy(value, message)
  if value then
    error(message or "expected value to be falsy")
  end
end

function M.assert_match(value, pattern, message)
  if type(value) ~= "string" or not value:match(pattern) then
    error(message or string.format("expected %q to match %q", tostring(value), pattern))
  end
end

function M.spy(fn)
  local calls = {}
  local spy = {
    calls = calls,
  }

  spy.called = function()
    return #calls > 0
  end

  spy.last_call = function()
    return calls[#calls]
  end

  return setmetatable(spy, {
    __call = function(_, ...)
      local args = { ... }
      table.insert(calls, deepcopy(args))

      if fn then
        return fn(...)
      end
    end,
  })
end

function M.stub_system(queue, sink)
  sink = sink or {}
  queue = queue or {}

  local original = vim.system
  vim.system = function(cmd, opts)
    table.insert(sink, {
      cmd = deepcopy(cmd),
      opts = deepcopy(opts or {}),
    })

    local response = table.remove(queue, 1) or {}

    return {
      wait = function()
        return {
          code = response.code or 0,
          stdout = response.stdout or "",
          stderr = response.stderr or "",
        }
      end,
    }
  end

  return sink, function()
    vim.system = original
  end
end

function M.stub_notify(messages)
  messages = messages or {}

  local original_notify = vim.notify
  local original_schedule = vim.schedule

  vim.notify = function(message, level, opts)
    table.insert(messages, {
      message = message,
      level = level,
      opts = deepcopy(opts or {}),
    })
  end

  vim.schedule = function(cb)
    cb()
  end

  return messages, function()
    vim.notify = original_notify
    vim.schedule = original_schedule
  end
end

function M.with_package_overrides(overrides, fn)
  local previous = {}

  for key, value in pairs(overrides) do
    previous[key] = package.loaded[key]
    package.loaded[key] = value
  end

  local ok, result = xpcall(fn, debug.traceback)

  for key, value in pairs(previous) do
    package.loaded[key] = value
  end

  if not ok then
    error(result)
  end

  return result
end

function M.unload(prefix)
  for key in pairs(package.loaded) do
    if key == prefix or vim.startswith(key, prefix .. ".") then
      package.loaded[key] = nil
    end
  end
end

function M.tempdir(prefix)
  local dir = string.format("%s-%s", vim.fn.tempname(), prefix or "obsidianus-test")
  if vim.fn.mkdir(dir, "p") == 0 then
    error("failed to create temporary directory")
  end

  return vim.fs.normalize(dir)
end

function M.make_dir(path)
  vim.fn.mkdir(path, "p")
  return path
end

function M.write_file(path, content)
  local fd = assert(vim.uv.fs_open(path, "w", 420))
  assert(vim.uv.fs_write(fd, content or ""))
  assert(vim.uv.fs_close(fd))
  return path
end

function M.rmdir(path)
  local stat = vim.uv.fs_stat(path)
  if not stat then
    return
  end

  if stat.type == "directory" then
    local fs = vim.uv.fs_scandir(path)
    if fs then
      while true do
        local name, file_type = vim.uv.fs_scandir_next(fs)
        if not name then
          break
        end

        local child = vim.fs.normalize(path .. "/" .. name)
        if file_type == "directory" then
          M.rmdir(child)
        else
          vim.uv.fs_unlink(child)
        end
      end
    end

    vim.uv.fs_rmdir(path)
  else
    vim.uv.fs_unlink(path)
  end
end

return M
