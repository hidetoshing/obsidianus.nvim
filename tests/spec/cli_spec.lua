local helper = require("tests.helpers")

return {
  {
    name = "cli.run passes argv array to vim.system",
    run = function()
      helper.unload("obsidianus")

      local calls, restore_system = helper.stub_system({
        { code = 0, stdout = "ok\n", stderr = "" },
      })

      local original_executable = vim.fn.executable
      vim.fn.executable = function(bin)
        helper.assert_eq(bin, "obsidian")
        return 1
      end

      local cli = require("obsidianus.cli")
      local result = cli.run({ "search", "zettel" }, { cwd = "/vault" })

      restore_system()
      vim.fn.executable = original_executable

      helper.assert_truthy(result.ok)
      helper.assert_eq(result.stdout, "ok")
      helper.assert_eq(#calls, 1)
      helper.assert_eq(calls[1].cmd, { "obsidian", "search", "zettel" })
      helper.assert_eq(calls[1].opts.cwd, "/vault")
      helper.assert_eq(calls[1].opts.text, true)
    end,
  },
  {
    name = "cli.create appends template argument without shell concatenation",
    run = function()
      helper.unload("obsidianus")

      local calls, restore_system = helper.stub_system({
        { code = 0, stdout = "", stderr = "" },
      })

      local original_executable = vim.fn.executable
      vim.fn.executable = function()
        return 1
      end

      local cli = require("obsidianus.cli")
      cli.create("notes/today.md", {
        cwd = "/vault",
        template = "daily-template",
      })

      restore_system()
      vim.fn.executable = original_executable

      helper.assert_eq(calls[1].cmd, {
        "obsidian",
        "create",
        "notes/today.md",
        "template=daily-template",
      })
    end,
  },
  {
    name = "cli.vault_path trims and parses the returned path",
    run = function()
      helper.unload("obsidianus")

      local _, restore_system = helper.stub_system({
        { code = 0, stdout = "Path: ~/vaults/main\n", stderr = "" },
      })

      local original_executable = vim.fn.executable
      vim.fn.executable = function()
        return 1
      end

      local cli = require("obsidianus.cli")
      local result, path = cli.vault_path()

      restore_system()
      vim.fn.executable = original_executable

      helper.assert_truthy(result.ok)
      helper.assert_truthy(type(path) == "string" and path ~= "")
      helper.assert_match(path, "vaults/main$")
    end,
  },
  {
    name = "cli.templates returns parsed template entries",
    run = function()
      helper.unload("obsidianus")

      local _, restore_system = helper.stub_system({
        { code = 0, stdout = "daily\tDaily note\nweekly\tWeekly note\n", stderr = "" },
      })

      local original_executable = vim.fn.executable
      vim.fn.executable = function()
        return 1
      end

      local cli = require("obsidianus.cli")
      local _, items = cli.templates()

      restore_system()
      vim.fn.executable = original_executable

      helper.assert_eq(items, {
        { id = "daily", label = "daily\tDaily note" },
        { id = "weekly", label = "weekly\tWeekly note" },
      })
    end,
  },
}
