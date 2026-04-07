local M = {}

local bootstrapped = false

function M._bootstrap()
  if bootstrapped then
    return
  end

  bootstrapped = true
  require("obsidianus.commands").register()
  require("obsidianus.completion").setup()

  _G.obsidianus_completefunc = function(findstart, base)
    return require("obsidianus.completion").completefunc(findstart, base)
  end
end

function M.setup(opts)
  require("obsidianus.config").setup(opts or {})
  M._bootstrap()
end

return M
