local helper = require("tests.helpers")

return {
  {
    name = "vault.resolve prefers upward search from the current buffer",
    run = function()
      helper.unload("obsidianus")

      local dir = vim.fn.tempname()
      vim.fn.mkdir(dir .. "/.obsidian", "p")

      local original_find = vim.fs.find
      vim.fs.find = function(target, opts)
        helper.assert_eq(target, ".obsidian")
        helper.assert_truthy(opts.upward)
        return { dir .. "/.obsidian" }
      end

      local result = helper.with_package_overrides({
        ["obsidianus.cli"] = {
          vault_path = function()
            error("cli should not be called when upward search succeeds")
          end,
          vaults = function()
            error("cli should not be called when upward search succeeds")
          end,
        },
        ["obsidianus.config"] = {
          get = function()
            return {}
          end,
        },
      }, function()
        local vault = require("obsidianus.vault")
        return { vault.resolve(0) }
      end)

      vim.fs.find = original_find
      vim.fn.delete(dir, "rf")

      helper.assert_eq(result[1], vim.fs.normalize(dir))
      helper.assert_eq(result[2].source, "upward-search")
    end,
  },
  {
    name = "vault.resolve falls back to obsidian vault info=path",
    run = function()
      helper.unload("obsidianus")

      local original_find = vim.fs.find
      vim.fs.find = function()
        return {}
      end

      local dir = vim.fn.tempname()
      vim.fn.mkdir(dir, "p")

      local result = helper.with_package_overrides({
        ["obsidianus.cli"] = {
          vault_path = function()
            return { ok = true, stderr = "", code = 0 }, dir
          end,
          vaults = function()
            return { ok = true, stderr = "", code = 0 }, {}
          end,
        },
        ["obsidianus.config"] = {
          get = function()
            return {}
          end,
        },
      }, function()
        local vault = require("obsidianus.vault")
        return { vault.resolve(0) }
      end)

      vim.fs.find = original_find
      vim.fn.delete(dir, "rf")

      helper.assert_eq(result[1], vim.fs.normalize(dir))
      helper.assert_eq(result[2].source, "obsidian vault info=path")
    end,
  },
  {
    name = "vault.resolve falls back to default_vault after CLI failures",
    run = function()
      helper.unload("obsidianus")

      local original_find = vim.fs.find
      vim.fs.find = function()
        return {}
      end

      local dir = vim.fn.tempname()
      vim.fn.mkdir(dir, "p")

      local result = helper.with_package_overrides({
        ["obsidianus.cli"] = {
          vault_path = function()
            return { ok = false, stderr = "missing context", code = 1 }, nil
          end,
          vaults = function()
            return { ok = false, stderr = "no vaults", code = 1 }, {}
          end,
        },
        ["obsidianus.config"] = {
          get = function()
            return { default_vault = dir }
          end,
        },
      }, function()
        local vault = require("obsidianus.vault")
        return { vault.resolve(0) }
      end)

      vim.fs.find = original_find
      vim.fn.delete(dir, "rf")

      helper.assert_eq(result[1], vim.fs.normalize(dir))
      helper.assert_eq(result[2].source, "setup().default_vault")
    end,
  },
}
