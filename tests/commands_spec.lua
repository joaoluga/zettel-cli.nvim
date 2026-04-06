local commands = require('zettel-cli.commands')
local runner   = require('zettel-cli.runner')
local config   = require('zettel-cli.config')

-- Helpers to stub runner.run without touching the real zettel-cli binary.
local function stub_runner(captured)
  local original = runner.run
  runner.run = function(args, opts)
    captured.args = vim.deepcopy(args)
    captured.opts = opts
    if opts and opts.on_exit then opts.on_exit(0, 'stub output') end
  end
  return function() runner.run = original end
end

describe('commands', function()
  before_each(function()
    config.reload()
    vim.env.ZETTEL_CLI_CONFIG = nil
  end)

  -- ── new ────────────────────────────────────────────────────────────────────

  describe('new()', function()
    it('passes title as the last positional argument', function()
      local cap = {}
      local restore = stub_runner(cap)

      commands.new('My Note')

      restore()
      assert.are.equal('new',     cap.args[1])
      assert.are.equal('My Note', cap.args[2])
    end)

    it('prompts for title when none is provided', function()
      local prompted = false
      local original_input = vim.ui.input
      vim.ui.input = function(opts, cb)
        prompted = true
        cb('Prompted Title')
      end

      local cap = {}
      local restore = stub_runner(cap)

      commands.new(nil)

      restore()
      vim.ui.input = original_input

      assert.is_true(prompted)
      assert.are.equal('Prompted Title', cap.args[2])
    end)
  end)

  -- ── lucky ──────────────────────────────────────────────────────────────────

  describe('lucky()', function()
    it('calls zettel-cli lucky', function()
      local cap = {}
      local restore = stub_runner(cap)

      commands.lucky()

      restore()
      assert.are.equal('lucky', cap.args[1])
    end)
  end)

  -- ── preset ────────────────────────────────────────────────────────────────

  describe('preset()', function()
    it('runs without --title when preset has a default_title', function()
      local tmp = vim.fn.tempname() .. '.toml'
      local f = io.open(tmp, 'w')
      f:write('[preset.daily]\ntemplate_path = "~/t.md"\ntarget_path = "~/notes"\ndefault_title = "{{ date }}"\n')
      f:close()
      vim.env.ZETTEL_CLI_CONFIG = tmp
      config.reload()

      local cap = {}
      local restore = stub_runner(cap)

      commands.preset('daily')

      restore()
      os.remove(tmp)

      assert.are.equal('preset', cap.args[1])
      assert.are.equal('daily',  cap.args[2])
      assert.is_nil(cap.args[3])  -- no --title injected
    end)

    it('prompts for a title when preset has no default_title', function()
      local tmp = vim.fn.tempname() .. '.toml'
      local f = io.open(tmp, 'w')
      f:write('[preset.default]\ntemplate_path = "~/t.md"\ntarget_path = "~/notes"\n')
      f:close()
      vim.env.ZETTEL_CLI_CONFIG = tmp
      config.reload()

      local prompted = false
      local original_input = vim.ui.input
      vim.ui.input = function(opts, cb)
        prompted = true
        cb('My Custom Title')
      end

      local cap = {}
      local restore = stub_runner(cap)

      commands.preset('default')

      restore()
      vim.ui.input = original_input
      os.remove(tmp)

      assert.is_true(prompted)
      assert.are.equal('preset',           cap.args[1])
      assert.are.equal('default',          cap.args[2])
      assert.are.equal('--title',          cap.args[3])
      assert.are.equal('My Custom Title',  cap.args[4])
    end)

    it('shows a selector when no name is given', function()
      -- Write a temp config with a preset so the selector has something to show
      local tmp = vim.fn.tempname() .. '.toml'
      local f = io.open(tmp, 'w')
      f:write('[preset.daily]\ntemplate_path = "~/t.md"\ntarget_path = "~/notes"\n')
      f:close()
      vim.env.ZETTEL_CLI_CONFIG = tmp
      config.reload()

      local selected_items
      local original_select = vim.ui.select
      vim.ui.select = function(items, opts, cb)
        selected_items = items
        cb(items[1])
      end

      local cap = {}
      local restore = stub_runner(cap)

      commands.preset(nil)

      restore()
      vim.ui.select = original_select
      os.remove(tmp)

      assert.is_not_nil(selected_items)
      assert.is_true(#selected_items > 0)
      assert.are.equal('preset', cap.args[1])
    end)

    it('warns when no presets are configured', function()
      vim.env.ZETTEL_CLI_CONFIG = '/nonexistent/config.toml'
      config.reload()

      local warned = false
      local original_notify = vim.notify
      vim.notify = function(msg, level)
        if level == vim.log.levels.WARN then warned = true end
      end

      commands.preset(nil)

      vim.notify = original_notify
      assert.is_true(warned)
    end)
  end)

  -- ── preview ───────────────────────────────────────────────────────────────

  describe('preview()', function()
    it('sets no_file_reader=true and passes --dry-run', function()
      local cap = {}
      local restore = stub_runner(cap)

      commands.preview('My Note')

      restore()
      assert.is_true(vim.tbl_contains(cap.args, '--dry-run'))
      assert.is_true(cap.opts.no_file_reader)
    end)

    it('opens a scratch buffer with the stub output', function()
      local cap = {}
      local restore = stub_runner(cap)

      -- Manually trigger on_exit with fake content
      runner.run = function(args, opts)
        if opts and opts.on_exit then opts.on_exit(0, 'preview content') end
      end

      commands.preview('My Note')

      restore()

      local buf   = vim.api.nvim_get_current_buf()
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      assert.truthy(table.concat(lines, '\n'):find('preview content'))
    end)
  end)
end)
