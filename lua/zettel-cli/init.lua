local M = {}

--- Default options. Override by calling setup(opts).
M._opts = {
  -- Set to true to register default <leader>z* keymaps.
  keymaps    = false,
  -- Set to false to disable gf wikilink navigation in markdown buffers.
  wikilinks  = true,
  -- Set to false to disable [[wikilink]] insert-mode autocomplete.
  completion = true,
}

--- Configure the plugin.
-- @param opts table  Optional overrides for M._opts.
function M.setup(opts)
  M._opts = vim.tbl_deep_extend('force', M._opts, opts or {})

  if M._opts.keymaps then
    require('zettel-cli.keymaps').setup()
  end

  if M._opts.wikilinks then
    require('zettel-cli.wikilink').setup()
  end

  if M._opts.completion then
    require('zettel-cli.complete').setup()
  end
end

return M
