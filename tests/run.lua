vim.opt.runtimepath:append(vim.fn.getcwd())

local helper = require("tests.helpers")

local specs = {
  "tests.spec.cli_spec",
  "tests.spec.vault_spec",
  "tests.spec.commands_spec",
  "tests.spec.wikilink_spec",
}

local total = 0
local failed = 0

for _, spec_name in ipairs(specs) do
  helper.unload(spec_name)
  local spec = require(spec_name)

  for _, case in ipairs(spec) do
    total = total + 1
    local ok, err = xpcall(case.run, debug.traceback)

    if ok then
      print(string.format("ok - %s", case.name))
    else
      failed = failed + 1
      print(string.format("not ok - %s", case.name))
      print(err)
    end
  end
end

print(string.format("%d/%d tests passed", total - failed, total))

if failed > 0 then
  vim.cmd.cquit({ count = failed })
else
  vim.cmd.quit()
end
