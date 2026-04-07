local helper = require("tests.helpers")

return {
  {
    name = "commands.new invokes cli.create with vault-relative markdown path",
    run = function()
      helper.unload("obsidianus")

      local create_spy = helper.spy(function()
        return { ok = true, code = 0, stdout = "", stderr = "" }
      end)
      local edit_and_write_spy = helper.spy(function()
        return true
      end)
      local build_spy = helper.spy()

      helper.with_package_overrides({
        ["obsidianus.cli"] = {
          create = create_spy,
        },
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.util"] = vim.tbl_extend("force", require("obsidianus.util"), {
          edit_and_write = edit_and_write_spy,
          ensure_dir = function()
            return true
          end,
        }),
        ["obsidianus.completion"] = {
          build = build_spy,
        },
      }, function()
        local commands = require("obsidianus.commands")
        commands.new("daily/entry")
      end)

      helper.assert_eq(create_spy.calls[1][1], "daily/entry.md")
      helper.assert_eq(create_spy.calls[1][2].cwd, "/tmp/obsidianus-vault")
      helper.assert_eq(edit_and_write_spy.calls[1][1], "/tmp/obsidianus-vault/daily/entry.md")
      helper.assert_eq(build_spy.calls[1][1], "/tmp/obsidianus-vault")
      helper.assert_eq(build_spy.calls[1][2], { force = true })
    end,
  },
  {
    name = "commands.template uses selected template id for note creation",
    run = function()
      helper.unload("obsidianus")

      local create_spy = helper.spy(function()
        return { ok = true, code = 0, stdout = "", stderr = "" }
      end)
      local edit_and_write_spy = helper.spy(function()
        return true
      end)
      local build_spy = helper.spy()

      local original_ui_input = vim.ui.input
      vim.ui.input = function(_, on_confirm)
        on_confirm("from-template")
      end

      local original_isempty = vim.tbl_isempty

      helper.with_package_overrides({
        ["obsidianus.cli"] = {
          templates = function()
            return { ok = true, code = 0, stdout = "", stderr = "" }, {
              { id = "meeting", label = "meeting" },
            }
          end,
          create = create_spy,
        },
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.util"] = vim.tbl_extend("force", require("obsidianus.util"), {
          edit_and_write = edit_and_write_spy,
          ensure_dir = function()
            return true
          end,
          notify = function()
          end,
        }),
        ["obsidianus.completion"] = {
          build = build_spy,
        },
        ["obsidianus.telescope"] = {
          pick_templates = function(items, on_select)
            helper.assert_eq(items[1].id, "meeting")
            on_select(items[1])
            return true
          end,
        },
        ["obsidianus.config"] = {
          get = function()
            return {
              picker = "telescope",
              notes_subdir = "",
            }
          end,
        },
      }, function()
        local commands = require("obsidianus.commands")
        commands.template()
      end)

      vim.ui.input = original_ui_input
      vim.tbl_isempty = original_isempty

      helper.assert_eq(create_spy.calls[1][1], "from-template.md")
      helper.assert_eq(create_spy.calls[1][2].template, "meeting")
      helper.assert_eq(edit_and_write_spy.calls[1][1], "/tmp/obsidianus-vault/from-template.md")
    end,
  },
  {
    name = "commands.search forwards the joined query to cli.search and fills quickfix",
    run = function()
      helper.unload("obsidianus")

      local search_spy = helper.spy(function()
        return {
          ok = true,
          code = 0,
          stdout = "notes/entry.md:12:3:matched text\n",
          stderr = "",
        }
      end)

      local original_setqflist = vim.fn.setqflist
      local quickfix = {}
      vim.fn.setqflist = function(_, _, payload)
        quickfix = payload
      end

      local original_cmd = vim.cmd
      local commands_run = {}
      vim.cmd = setmetatable({}, {
        __index = function(_, key)
          return function(arg)
            table.insert(commands_run, { key = key, arg = arg })
          end
        end,
        __call = function(_, arg)
          table.insert(commands_run, { key = "call", arg = arg })
        end,
      })

      helper.with_package_overrides({
        ["obsidianus.cli"] = {
          search = search_spy,
        },
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.util"] = vim.tbl_extend("force", require("obsidianus.util"), {
          notify = function()
          end,
        }),
      }, function()
        local commands = require("obsidianus.commands")
        commands.search("project alpha")
      end)

      vim.fn.setqflist = original_setqflist
      vim.cmd = original_cmd

      helper.assert_eq(search_spy.calls[1][1], "project alpha")
      helper.assert_eq(search_spy.calls[1][2].cwd, "/tmp/obsidianus-vault")
      helper.assert_eq(quickfix.title, "Obsidian search: project alpha")
      helper.assert_eq(quickfix.items[1].filename, "/tmp/obsidianus-vault/notes/entry.md")
      helper.assert_eq(quickfix.items[1].lnum, 12)
      helper.assert_eq(quickfix.items[1].col, 3)
      helper.assert_eq(commands_run[1].key, "copen")
    end,
  },
  {
    name = "commands.daily runs daily first, then resolves and opens the resulting note path",
    run = function()
      helper.unload("obsidianus")

      local daily_spy = helper.spy(function(_, opts)
        if opts and opts.info == "path" then
          return {
            ok = true,
            code = 0,
            stdout = "Path: /tmp/obsidianus-vault/daily/2026-04-07.md\n",
            stderr = "",
          }
        end

        return {
          ok = true,
          code = 0,
          stdout = "Created: daily/2026-04-07.md\n",
          stderr = "",
        }
      end)
      local edit_spy = helper.spy()
      local build_spy = helper.spy()

      helper.with_package_overrides({
        ["obsidianus.cli"] = {
          daily = daily_spy,
        },
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.util"] = vim.tbl_extend("force", require("obsidianus.util"), {
          edit = edit_spy,
          exists = function(path)
            return path == "/tmp/obsidianus-vault/daily/2026-04-07.md"
          end,
          notify = function()
          end,
        }),
        ["obsidianus.completion"] = {
          build = build_spy,
        },
      }, function()
        local commands = require("obsidianus.commands")
        commands.daily()
      end)

      helper.assert_eq(daily_spy.calls[1][1], { cwd = "/tmp/obsidianus-vault" })
      helper.assert_eq(daily_spy.calls[2][1], {
        cwd = "/tmp/obsidianus-vault",
        info = "path",
      })
      helper.assert_eq(edit_spy.calls[1][1], "/tmp/obsidianus-vault/daily/2026-04-07.md")
      helper.assert_eq(build_spy.calls[1][1], "/tmp/obsidianus-vault")
      helper.assert_eq(build_spy.calls[1][2], { force = true })
    end,
  },
  {
    name = "commands.command validates usage before invoking cli",
    run = function()
      helper.unload("obsidianus")

      local notified, restore_notify = helper.stub_notify()
      local command_spy = helper.spy()

      helper.with_package_overrides({
        ["obsidianus.cli"] = {
          command = command_spy,
        },
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
      }, function()
        local commands = require("obsidianus.commands")
        commands.command("")
      end)

      restore_notify()

      helper.assert_falsy(command_spy.called())
      helper.assert_match(notified[1].message, "usage: :Obsidian command")
    end,
  },
}
