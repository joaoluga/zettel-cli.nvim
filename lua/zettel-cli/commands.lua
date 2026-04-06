--- Implements the logic behind all ZettelCli* user commands.

local M = {}

local runner = require('zettel-cli.runner')
local ui     = require('zettel-cli.ui')
local config = require('zettel-cli.config')

-- ─── :ZettelCliNew [title] ───────────────────────────────────────────────────

--- Create a new note from the default template.
-- Prompts for a title when none is provided.
-- @param title string|nil
function M.new(title)
  local function execute(t)
    runner.run({ 'new', t }, {
      on_exit = function(code)
        if code == 0 then
          vim.notify('[zettel-cli] created: ' .. t, vim.log.levels.INFO)
          require('zettel-cli.complete').invalidate()
        end
      end,
    })
  end

  if title then
    execute(title)
  else
    ui.prompt_title(execute)
  end
end

-- ─── :ZettelCliLucky ────────────────────────────────────────────────────────

--- Open a random note from the configured notes directory.
function M.lucky()
  runner.run({ 'lucky' }, {})
end

-- ─── :ZettelCliPreset [name] ────────────────────────────────────────────────

--- Create a note using a saved preset.
-- When no name is given, shows the available presets via vim.ui.select.
-- When the chosen preset has no default_title, prompts for a title before running.
-- @param name string|nil
function M.preset(name)
  local function execute(n)
    local preset_cfg = ((config.get_config()).preset or {})[n] or {}

    local function run(title)
      local args = { 'preset', n }
      if title then
        vim.list_extend(args, { '--title', title })
      end
      runner.run(args, {
        on_exit = function(code)
          if code == 0 then
            vim.notify('[zettel-cli] preset note created: ' .. n, vim.log.levels.INFO)
          end
        end,
      })
    end

    if preset_cfg.default_title then
      run(nil)
    else
      ui.prompt_title(run)
    end
  end

  if name then
    execute(name)
  else
    local cfg     = config.get_config()
    local presets = vim.tbl_keys(cfg.preset or {})
    if #presets == 0 then
      vim.notify('[zettel-cli] no presets found in config', vim.log.levels.WARN)
      return
    end
    ui.select_preset(presets, execute)
  end
end

-- ─── :ZettelCliPreview [title] ──────────────────────────────────────────────

--- Render the default template to a scratch buffer without writing a file.
-- Uses zettel-cli new --dry-run internally.
-- @param title string|nil
function M.preview(title)
  local function execute(t)
    runner.run({ 'new', '--dry-run', t }, {
      no_file_reader = true,
      on_exit = function(code, stdout)
        if code == 0 then
          ui.open_scratch_buffer(stdout, 'markdown')
        end
      end,
    })
  end

  if title then
    execute(title)
  else
    ui.prompt_title(execute)
  end
end

return M
