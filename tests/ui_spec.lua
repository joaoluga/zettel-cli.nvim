local ui = require('zettel-cli.ui')

describe('ui', function()
  describe('open_scratch_buffer', function()
    it('creates a scratch buffer with the correct lines', function()
      ui.open_scratch_buffer('line1\nline2\nline3', 'markdown')

      local buf = vim.api.nvim_get_current_buf()
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)

      assert.are.same({ 'line1', 'line2', 'line3' }, lines)
    end)

    it('sets buftype to nofile', function()
      ui.open_scratch_buffer('content', 'markdown')
      local buf = vim.api.nvim_get_current_buf()
      assert.are.equal('nofile', vim.bo[buf].buftype)
    end)

    it('sets the requested filetype', function()
      ui.open_scratch_buffer('content', 'markdown')
      local buf = vim.api.nvim_get_current_buf()
      assert.are.equal('markdown', vim.bo[buf].filetype)
    end)

    it('does not create a swap file', function()
      ui.open_scratch_buffer('content', 'text')
      local buf = vim.api.nvim_get_current_buf()
      assert.is_false(vim.bo[buf].swapfile)
    end)
  end)

  describe('select_preset', function()
    it('sorts preset names before passing to vim.ui.select', function()
      local received_items
      local original = vim.ui.select
      vim.ui.select = function(items, opts, cb)
        received_items = items
      end

      ui.select_preset({ 'weekly', 'daily', 'monthly' }, function() end)

      vim.ui.select = original

      assert.are.same({ 'daily', 'monthly', 'weekly' }, received_items)
    end)

    it('does not call callback when selection is cancelled', function()
      local called = false
      local original = vim.ui.select
      vim.ui.select = function(items, opts, cb) cb(nil) end

      ui.select_preset({ 'daily' }, function() called = true end)

      vim.ui.select = original
      assert.is_false(called)
    end)
  end)

  describe('prompt_title', function()
    it('does not call callback for empty input', function()
      local called = false
      local original = vim.ui.input
      vim.ui.input = function(opts, cb) cb('') end

      ui.prompt_title(function() called = true end)

      vim.ui.input = original
      assert.is_false(called)
    end)

    it('calls callback with the entered title', function()
      local result
      local original = vim.ui.input
      vim.ui.input = function(opts, cb) cb('My Note') end

      ui.prompt_title(function(t) result = t end)

      vim.ui.input = original
      assert.are.equal('My Note', result)
    end)
  end)
end)
