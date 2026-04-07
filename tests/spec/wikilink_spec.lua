local helper = require("tests.helpers")

return {
  {
    name = "wikilink.parse_target strips alias and heading suffixes",
    run = function()
      helper.unload("obsidianus")

      local wikilink = require("obsidianus.wikilink")
      helper.assert_eq(wikilink.parse_target("[[folder/note#Heading|Alias]]"), "folder/note")
      helper.assert_eq(wikilink.parse_target("[[Daily Note]]"), "Daily Note")
      helper.assert_eq(wikilink.parse_link("[[#Heading Only]]").heading, "Heading Only")
    end,
  },
  {
    name = "wikilink.resolve_target prefers exact cached links",
    run = function()
      helper.unload("obsidianus")

      local resolved = helper.with_package_overrides({
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.completion"] = {
          get = function()
            return {
              {
                path = "/tmp/obsidianus-vault/notes/daily.md",
                rel = "notes/daily.md",
                link = "notes/daily",
                stem = "daily",
              },
            }
          end,
        },
      }, function()
        local wikilink = require("obsidianus.wikilink")
        return wikilink.resolve_target("notes/daily", { bufnr = 0 })
      end)

      helper.assert_eq(resolved, "/tmp/obsidianus-vault/notes/daily.md")
    end,
  },
  {
    name = "wikilink.find_heading_line matches nested heading paths with normalized anchors",
    run = function()
      helper.unload("obsidianus")

      local original_get_lines = vim.api.nvim_buf_get_lines
      vim.api.nvim_buf_get_lines = function()
        return {
          "# Inbox",
          "text",
          "## Today Plan",
          "text",
          "### Ship v1.0!",
        }
      end

      local wikilink = require("obsidianus.wikilink")
      local line = wikilink.find_heading_line(0, { "Today Plan", "Ship v1 0" })

      vim.api.nvim_buf_get_lines = original_get_lines

      helper.assert_eq(line, 5)
    end,
  },
  {
    name = "wikilink.setup_buffer defines wikilinks as a standalone syntax region",
    run = function()
      helper.unload("obsidianus")

      local wikilink = require("obsidianus.wikilink")
      wikilink.setup_buffer(0)

      local output = vim.api.nvim_exec2("syntax list ObsidianusWikiLink", { output = true }).output
      helper.assert_truthy(string.find(output, "start=/\\[\\[/", 1, true))
      helper.assert_truthy(string.find(output, "end=/\\]\\]/", 1, true))
      helper.assert_truthy(string.find(output, "contains=NONE", 1, true))
      helper.assert_falsy(output:match(" match "))
    end,
  },
  {
    name = "wikilink.jump_under_cursor opens resolved link targets",
    run = function()
      helper.unload("obsidianus")

      local edit_spy = helper.spy()
      local original_win_get_cursor = vim.api.nvim_win_get_cursor
      local original_get_lines = vim.api.nvim_buf_get_lines

      vim.api.nvim_win_get_cursor = function()
        return { 1, 3 }
      end

      vim.api.nvim_buf_get_lines = function(_, start, stop)
        helper.assert_eq(start, 0)
        helper.assert_eq(stop, 1)
        return { "[[notes/daily]]" }
      end

      helper.with_package_overrides({
        ["obsidianus.util"] = vim.tbl_extend("force", require("obsidianus.util"), {
          edit = edit_spy,
          notify = function()
          end,
        }),
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.completion"] = {
          get = function()
            return {
              {
                path = "/tmp/obsidianus-vault/notes/daily.md",
                rel = "notes/daily.md",
                link = "notes/daily",
                stem = "daily",
              },
            }
          end,
        },
      }, function()
        local wikilink = require("obsidianus.wikilink")
        wikilink.jump_under_cursor()
      end)

      vim.api.nvim_win_get_cursor = original_win_get_cursor
      vim.api.nvim_buf_get_lines = original_get_lines

      helper.assert_eq(edit_spy.calls[1][1], "/tmp/obsidianus-vault/notes/daily.md")
    end,
  },
  {
    name = "wikilink.jump_under_cursor falls back to the original gx mapping outside wikilinks",
    run = function()
      helper.unload("obsidianus")

      local setup_spy = helper.spy()
      local original_win_get_cursor = vim.api.nvim_win_get_cursor
      local original_get_lines = vim.api.nvim_buf_get_lines
      local original_feedkeys = vim.api.nvim_feedkeys
      local original_schedule = vim.schedule
      local original_keymap_del = vim.keymap.del
      local original_buf_is_valid = vim.api.nvim_buf_is_valid
      local feedkeys_calls = {}
      local keymap_del_calls = {}

      vim.api.nvim_win_get_cursor = function()
        return { 1, 3 }
      end

      vim.api.nvim_buf_get_lines = function(_, start, stop)
        helper.assert_eq(start, 0)
        helper.assert_eq(stop, 1)
        return { "plain text" }
      end

      vim.api.nvim_feedkeys = function(keys, mode, escape_ks)
        table.insert(feedkeys_calls, { keys, mode, escape_ks })
      end

      vim.schedule = function(cb)
        cb()
      end

      vim.keymap.del = function(mode, lhs, opts)
        table.insert(keymap_del_calls, { mode, lhs, opts })
      end

      vim.api.nvim_buf_is_valid = function(bufnr)
        return bufnr == 0
      end

      local wikilink = require("obsidianus.wikilink")
      wikilink.setup_buffer = setup_spy
      wikilink.jump_under_cursor()

      vim.api.nvim_win_get_cursor = original_win_get_cursor
      vim.api.nvim_buf_get_lines = original_get_lines
      vim.api.nvim_feedkeys = original_feedkeys
      vim.schedule = original_schedule
      vim.keymap.del = original_keymap_del
      vim.api.nvim_buf_is_valid = original_buf_is_valid

      helper.assert_eq(keymap_del_calls[1][1], "n")
      helper.assert_eq(keymap_del_calls[1][2], "gx")
      helper.assert_eq(keymap_del_calls[1][3], { buffer = 0 })
      helper.assert_eq(feedkeys_calls[1][1], "gx")
      helper.assert_eq(feedkeys_calls[1][2], "m")
      helper.assert_eq(feedkeys_calls[1][3], false)
      helper.assert_eq(setup_spy.calls[1][1], 0)
    end,
  },
  {
    name = "wikilink.jump_under_cursor moves to a heading after opening the note",
    run = function()
      helper.unload("obsidianus")

      local edit_spy = helper.spy()
      local original_win_get_cursor = vim.api.nvim_win_get_cursor
      local original_get_lines = vim.api.nvim_buf_get_lines
      local original_set_cursor = vim.api.nvim_win_set_cursor
      local cursor_moves = {}

      vim.api.nvim_win_get_cursor = function()
        return { 1, 3 }
      end

      vim.api.nvim_buf_get_lines = function(_, start, stop)
        if start == 0 and stop == 1 then
          return { "[[notes/daily#Today Plan]]" }
        end

        return {
          "# Inbox",
          "text",
          "## Today Plan",
          "next",
        }
      end

      vim.api.nvim_win_set_cursor = function(_, pos)
        table.insert(cursor_moves, pos)
      end

      helper.with_package_overrides({
        ["obsidianus.util"] = vim.tbl_extend("force", require("obsidianus.util"), {
          edit = edit_spy,
          notify = function()
          end,
        }),
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.completion"] = {
          get = function()
            return {
              {
                path = "/tmp/obsidianus-vault/notes/daily.md",
                rel = "notes/daily.md",
                link = "notes/daily",
                stem = "daily",
              },
            }
          end,
        },
      }, function()
        local wikilink = require("obsidianus.wikilink")
        wikilink.jump_under_cursor()
      end)

      vim.api.nvim_win_get_cursor = original_win_get_cursor
      vim.api.nvim_buf_get_lines = original_get_lines
      vim.api.nvim_win_set_cursor = original_set_cursor

      helper.assert_eq(edit_spy.calls[1][1], "/tmp/obsidianus-vault/notes/daily.md")
      helper.assert_eq(cursor_moves[1], { 3, 0 })
    end,
  },
  {
    name = "wikilink.jump_under_cursor creates a missing note before opening it",
    run = function()
      helper.unload("obsidianus")

      local edit_spy = helper.spy()
      local create_spy = helper.spy(function()
        return { ok = true, code = 0, stdout = "", stderr = "" }
      end)
      local build_spy = helper.spy()
      local original_win_get_cursor = vim.api.nvim_win_get_cursor
      local original_get_lines = vim.api.nvim_buf_get_lines

      vim.api.nvim_win_get_cursor = function()
        return { 1, 3 }
      end

      vim.api.nvim_buf_get_lines = function(_, start, stop)
        helper.assert_eq(start, 0)
        helper.assert_eq(stop, 1)
        return { "[[scratch/new-note]]" }
      end

      helper.with_package_overrides({
        ["obsidianus.util"] = vim.tbl_extend("force", require("obsidianus.util"), {
          edit = edit_spy,
          exists = function()
            return false
          end,
          ensure_dir = function()
            return true
          end,
          notify = function()
          end,
        }),
        ["obsidianus.cli"] = {
          create = create_spy,
        },
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.completion"] = {
          get = function()
            return {}
          end,
          build = build_spy,
        },
      }, function()
        local wikilink = require("obsidianus.wikilink")
        wikilink.jump_under_cursor()
      end)

      vim.api.nvim_win_get_cursor = original_win_get_cursor
      vim.api.nvim_buf_get_lines = original_get_lines

      helper.assert_eq(create_spy.calls[1][1], "scratch/new-note.md")
      helper.assert_eq(create_spy.calls[1][2], { cwd = "/tmp/obsidianus-vault" })
      helper.assert_eq(edit_spy.calls[1][1], "/tmp/obsidianus-vault/scratch/new-note.md")
      helper.assert_eq(build_spy.calls[1][1], "/tmp/obsidianus-vault")
      helper.assert_eq(build_spy.calls[1][2], { force = true })
    end,
  },
  {
    name = "wikilink.create_missing_note seeds heading structure for missing note targets",
    run = function()
      helper.unload("obsidianus")

      local create_spy = helper.spy(function()
        return { ok = true, code = 0, stdout = "", stderr = "" }
      end)
      local build_spy = helper.spy()
      local writes = {}

      helper.with_package_overrides({
        ["obsidianus.util"] = vim.tbl_extend("force", require("obsidianus.util"), {
          ensure_dir = function()
            return true
          end,
          read_file = function()
            return ""
          end,
          write_file = function(path, content)
            writes[#writes + 1] = {
              path = path,
              content = content,
            }
            return true
          end,
        }),
        ["obsidianus.cli"] = {
          create = create_spy,
        },
        ["obsidianus.vault"] = {
          resolve = function()
            return "/tmp/obsidianus-vault", { source = "test" }
          end,
        },
        ["obsidianus.completion"] = {
          build = build_spy,
          get = function()
            return {}
          end,
        },
      }, function()
        local wikilink = require("obsidianus.wikilink")
        local path = wikilink.create_missing_note("[[scratch/new-note#Plan#Ship v1.0!]]", { bufnr = 0 })
        helper.assert_eq(path, "/tmp/obsidianus-vault/scratch/new-note.md")
      end)

      helper.assert_eq(create_spy.calls[1][1], "scratch/new-note.md")
      helper.assert_eq(create_spy.calls[1][2], { cwd = "/tmp/obsidianus-vault" })
      helper.assert_eq(writes[1].path, "/tmp/obsidianus-vault/scratch/new-note.md")
      helper.assert_eq(writes[1].content, "# Plan\n\n## Ship v1.0!\n")
      helper.assert_eq(build_spy.calls[1][1], "/tmp/obsidianus-vault")
      helper.assert_eq(build_spy.calls[1][2], { force = true })
    end,
  },
}
