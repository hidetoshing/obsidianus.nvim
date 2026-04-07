local M = {}

local function require_telescope()
  local ok_pickers, pickers = pcall(require, "telescope.pickers")
  local ok_finders, finders = pcall(require, "telescope.finders")
  local ok_config, config = pcall(require, "telescope.config")
  local ok_actions, actions = pcall(require, "telescope.actions")
  local ok_state, action_state = pcall(require, "telescope.actions.state")

  if not (ok_pickers and ok_finders and ok_config and ok_actions and ok_state) then
    return nil, "telescope.nvim is required for this picker"
  end

  return {
    pickers = pickers,
    finders = finders,
    conf = config.values,
    actions = actions,
    action_state = action_state,
  }
end

local function build_picker(title, items, entry_maker, on_select)
  local telescope, err = require_telescope()
  if not telescope then
    return nil, err
  end

  telescope.pickers.new({}, {
    prompt_title = title,
    finder = telescope.finders.new_table({
      results = items,
      entry_maker = entry_maker,
    }),
    sorter = telescope.conf.generic_sorter({}),
    attach_mappings = function(prompt_bufnr)
      telescope.actions.select_default:replace(function()
        local selection = telescope.action_state.get_selected_entry()
        telescope.actions.close(prompt_bufnr)

        if selection and selection.value then
          on_select(selection.value)
        end
      end)

      return true
    end,
  }):find()

  return true
end

function M.pick_templates(items, on_select)
  return build_picker("Obsidian Templates", items, function(item)
    return {
      value = item,
      display = item.label,
      ordinal = item.label,
    }
  end, on_select)
end

function M.pick_notes(items, on_select)
  return build_picker("Obsidian Notes", items, function(item)
    return {
      value = item,
      display = item.rel,
      ordinal = table.concat({ item.rel, item.stem, item.link }, " "),
      path = item.path,
    }
  end, on_select)
end

return M
