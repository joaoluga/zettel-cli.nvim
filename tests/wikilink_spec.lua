local wikilink = require('zettel-cli.wikilink')
local config   = require('zettel-cli.config')

describe('wikilink', function()
  local notes_dir
  local orig_notes_path

  before_each(function()
    notes_dir = vim.fn.tempname()
    vim.fn.mkdir(notes_dir, 'p')
    orig_notes_path    = config.notes_path
    config.notes_path  = function() return notes_dir end
  end)

  after_each(function()
    vim.fn.delete(notes_dir, 'rf')
    config.notes_path = orig_notes_path
  end)

  -- ── resolve (via follow) ───────────────────────────────────────────────────

  it('opens a note that matches the wikilink text exactly', function()
    local note = notes_dir .. '/my-note.md'
    local f = io.open(note, 'w') ; f:write('# My Note\n') ; f:close()

    -- Set up a buffer with a wikilink and place the cursor on it
    vim.cmd('enew')
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'See [[my-note]] for details.' })
    vim.api.nvim_win_set_cursor(0, { 1, 7 })  -- cursor inside [[my-note]]

    wikilink.follow()

    assert.are.equal(note, vim.api.nvim_buf_get_name(0))
  end)

  it('opens a note by slugifying the wikilink text', function()
    local note = notes_dir .. '/my-note-title.md'
    local f = io.open(note, 'w') ; f:write('# My Note Title\n') ; f:close()

    vim.cmd('enew')
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[[My Note Title]]' })
    vim.api.nvim_win_set_cursor(0, { 1, 5 })

    wikilink.follow()

    assert.are.equal(note, vim.api.nvim_buf_get_name(0))
  end)

  it('prompts to create a note when the linked target does not exist', function()
    vim.cmd('enew')
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { '[[nonexistent-note]]' })
    vim.api.nvim_win_set_cursor(0, { 1, 5 })

    local prompted_default
    local orig_input = vim.ui.input
    vim.ui.input = function(opts, cb)
      prompted_default = opts.default
      -- Simulate the user cancelling so no runner side-effects occur.
    end

    wikilink.follow()

    vim.ui.input = orig_input
    assert.are.equal('nonexistent-note', prompted_default)
  end)
end)
