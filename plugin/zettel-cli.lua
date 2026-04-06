-- Registers all ZettelCli* user commands.
-- Call require('zettel-cli').setup(opts) in your Neovim config to configure the plugin.

if vim.fn.executable('zettel-cli') == 0 then
  vim.notify('[zettel-cli] binary not found in PATH. Install from https://github.com/your-org/zettel-cli', vim.log.levels.WARN)
end

local function cmd(name, fn, opts)
  vim.api.nvim_create_user_command(name, fn, opts)
end

cmd('ZettelCliNew', function(a)
  require('zettel-cli.commands').new(a.args ~= '' and a.args or nil)
end, { nargs = '?', desc = 'Create a new Zettel note' })

cmd('ZettelCliLucky', function()
  require('zettel-cli.commands').lucky()
end, { desc = 'Open a random Zettel note' })

cmd('ZettelCliPreset', function(a)
  require('zettel-cli.commands').preset(a.args ~= '' and a.args or nil)
end, { nargs = '?', desc = 'Create a note from a preset' })

cmd('ZettelCliPreview', function(a)
  require('zettel-cli.commands').preview(a.args ~= '' and a.args or nil)
end, { nargs = '?', desc = 'Preview a Zettel template (dry-run, no file written)' })

cmd('ZettelCliFindNotes', function()
  require('zettel-cli.picker').find_notes()
end, { desc = 'Fuzzy-search Zettel notes' })

cmd('ZettelCliFindByTag', function()
  require('zettel-cli.picker').find_by_tag()
end, { desc = 'Find Zettel notes by tag' })

cmd('ZettelCliFindBacklinks', function()
  require('zettel-cli.picker').find_backlinks()
end, { desc = 'Find backlinks to the current buffer' })

cmd('ZettelCliFindLinks', function()
  require('zettel-cli.picker').find_links()
end, { desc = 'Find outgoing [[wikilinks]] in the current buffer' })
