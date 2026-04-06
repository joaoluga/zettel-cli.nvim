-- Tests for picker.lua.
-- Data gathering is delegated to `zettel-cli search` (runner.search), so tests
-- mock that function rather than creating real note files with content.
-- The builtin (vim.ui.select) fallback is forced so tests do not depend on
-- snacks or telescope being installed.

local config = require('zettel-cli.config')
local runner = require('zettel-cli.runner')
local picker = require('zettel-cli.picker')

-- ─── Helpers ─────────────────────────────────────────────────────────────────

-- Force the builtin fallback for the duration of `fn`.
local function with_builtin_backend(fn)
  local saved_snacks    = package.loaded['snacks']
  local saved_telescope = package.loaded['telescope']
  package.loaded['snacks']    = nil
  package.loaded['telescope'] = nil
  local ok, err = pcall(fn)
  package.loaded['snacks']    = saved_snacks
  package.loaded['telescope'] = saved_telescope
  if not ok then error(err, 2) end
end

-- Stub runner.search for the duration of `fn`.
-- `responses` maps the first search arg (e.g. '--by-tag') to a list of lines.
local function with_search_mock(responses, fn)
  local saved = runner.search
  runner.search = function(args)
    return responses[args[1]] or {}
  end
  local ok, err = pcall(fn)
  runner.search = saved
  if not ok then error(err, 2) end
end

-- ─── Shared setup ────────────────────────────────────────────────────────────

describe('picker', function()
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

  -- ── find_by_tag() ─────────────────────────────────────────────────────────

  describe('find_by_tag()', function()
    it('presents unique tags from zettel-cli search --by-tag output', function()
      local search_lines = {
        '#daily\t' .. notes_dir .. '/note-a.md',
        '#review\t' .. notes_dir .. '/note-a.md',
        '#daily\t' .. notes_dir .. '/note-b.md',
      }

      with_builtin_backend(function()
        with_search_mock({ ['--by-tag'] = search_lines }, function()
          local captured_tags
          local orig = vim.ui.select
          vim.ui.select = function(items, opts, cb) captured_tags = items end

          picker.find_by_tag()
          vim.ui.select = orig

          assert.is_not_nil(captured_tags)
          local tag_set = {}
          for _, t in ipairs(captured_tags) do
            tag_set[t:match('^(%S+)')] = true
          end
          assert.is_true(tag_set['daily']  or false)
          assert.is_true(tag_set['review'] or false)
        end)
      end)
    end)

    it('shows file count per tag in the format_item label', function()
      local search_lines = {
        '#daily\t' .. notes_dir .. '/note-a.md',
        '#daily\t' .. notes_dir .. '/note-b.md',
        '#review\t' .. notes_dir .. '/note-c.md',
      }

      with_builtin_backend(function()
        with_search_mock({ ['--by-tag'] = search_lines }, function()
          local captured_opts
          local orig = vim.ui.select
          vim.ui.select = function(items, opts, cb) captured_opts = opts end

          picker.find_by_tag()
          vim.ui.select = orig

          assert.is_not_nil(captured_opts)
          local label = captured_opts.format_item('daily')
          assert.truthy(label:find('2'))
        end)
      end)
    end)

    it('ignores lines that do not start with # (non-tag output)', function()
      local search_lines = {
        '#valid\t' .. notes_dir .. '/note-a.md',
        'not-a-tag\t' .. notes_dir .. '/note-b.md',  -- no # prefix → ignored
        'also bad output line',
      }

      with_builtin_backend(function()
        with_search_mock({ ['--by-tag'] = search_lines }, function()
          local captured_tags
          local orig = vim.ui.select
          vim.ui.select = function(items, opts, cb) captured_tags = items end

          picker.find_by_tag()
          vim.ui.select = orig

          assert.is_not_nil(captured_tags)
          assert.are.equal(1, #captured_tags)
          assert.truthy(captured_tags[1]:match('^valid'))
        end)
      end)
    end)

    it('deduplicates files when the same tag appears from multiple sources', function()
      -- Same file emitted twice for the same tag (frontmatter + inline)
      local file = notes_dir .. '/note-a.md'
      local search_lines = {
        '#daily\t' .. file,
        '#daily\t' .. file,  -- duplicate: same tag, same file
      }

      with_builtin_backend(function()
        with_search_mock({ ['--by-tag'] = search_lines }, function()
          local captured_opts
          local orig = vim.ui.select
          vim.ui.select = function(items, opts, cb) captured_opts = opts end

          picker.find_by_tag()
          vim.ui.select = orig

          -- File count for 'daily' must be 1, not 2
          assert.is_not_nil(captured_opts)
          local label = captured_opts.format_item('daily')
          assert.truthy(label:find('1'))
        end)
      end)
    end)

    it('notifies when zettel-cli search returns no tags', function()
      local notified = false
      local orig_notify = vim.notify
      vim.notify = function(msg, level)
        if msg:find('no tags') then notified = true end
      end

      with_builtin_backend(function()
        with_search_mock({ ['--by-tag'] = {} }, function()
          picker.find_by_tag()
        end)
      end)

      vim.notify = orig_notify
      assert.is_true(notified)
    end)
  end)

  -- ── find_links() ──────────────────────────────────────────────────────────

  describe('find_links()', function()
    it('shows files returned by zettel-cli search --by-link', function()
      local note = notes_dir .. '/current.md'
      local fh = io.open(note, 'w') ; fh:write('') ; fh:close()
      vim.cmd('edit ' .. vim.fn.fnameescape(note))

      local linked_files = {
        notes_dir .. '/note-b.md',
        notes_dir .. '/note-c.md',
      }

      with_builtin_backend(function()
        with_search_mock({ ['--by-link'] = linked_files }, function()
          local captured_items
          local orig = vim.ui.select
          vim.ui.select = function(items, opts, cb) captured_items = items end

          picker.find_links()
          vim.ui.select = orig

          assert.is_not_nil(captured_items)
          assert.are.equal(2, #captured_items)
          assert.are.equal(linked_files[1], captured_items[1])
          assert.are.equal(linked_files[2], captured_items[2])
        end)
      end)
    end)

    it('notifies when zettel-cli search returns no links', function()
      local note = notes_dir .. '/no-links.md'
      local fh = io.open(note, 'w') ; fh:write('') ; fh:close()
      vim.cmd('edit ' .. vim.fn.fnameescape(note))

      local notified = false
      local orig_notify = vim.notify
      vim.notify = function(msg, level)
        if msg:find('no outgoing links') then notified = true end
      end

      with_builtin_backend(function()
        with_search_mock({ ['--by-link'] = {} }, function()
          picker.find_links()
        end)
      end)

      vim.notify = orig_notify
      assert.is_true(notified)
    end)

    it('warns when the current buffer has no file path', function()
      vim.cmd('enew')
      vim.api.nvim_buf_set_name(0, '')

      local warned = false
      local orig_notify = vim.notify
      vim.notify = function(msg, level)
        if level == vim.log.levels.WARN then warned = true end
      end

      with_builtin_backend(function()
        picker.find_links()
      end)

      vim.notify = orig_notify
      assert.is_true(warned)
    end)
  end)

  -- ── find_backlinks() ──────────────────────────────────────────────────────

  describe('find_backlinks()', function()
    it('shows files returned by zettel-cli search --by-backlink', function()
      local note = notes_dir .. '/note-b.md'
      local fh = io.open(note, 'w') ; fh:write('') ; fh:close()
      vim.cmd('edit ' .. vim.fn.fnameescape(note))

      local backlink_files = { notes_dir .. '/note-a.md' }

      with_builtin_backend(function()
        with_search_mock({ ['--by-backlink'] = backlink_files }, function()
          local captured_items
          local orig = vim.ui.select
          vim.ui.select = function(items, opts, cb) captured_items = items end

          picker.find_backlinks()
          vim.ui.select = orig

          assert.is_not_nil(captured_items)
          assert.are.equal(1, #captured_items)
          assert.truthy(captured_items[1]:find('note%-a%.md'))
        end)
      end)
    end)

    it('notifies when zettel-cli search returns no backlinks', function()
      local note = notes_dir .. '/lonely.md'
      local fh = io.open(note, 'w') ; fh:write('') ; fh:close()
      vim.cmd('edit ' .. vim.fn.fnameescape(note))

      local notified = false
      local orig_notify = vim.notify
      vim.notify = function(msg, level)
        if msg:find('no backlinks') then notified = true end
      end

      with_builtin_backend(function()
        with_search_mock({ ['--by-backlink'] = {} }, function()
          picker.find_backlinks()
        end)
      end)

      vim.notify = orig_notify
      assert.is_true(notified)
    end)

    it('warns when the current buffer has no file path', function()
      vim.cmd('enew')
      vim.api.nvim_buf_set_name(0, '')

      local warned = false
      local orig_notify = vim.notify
      vim.notify = function(msg, level)
        if level == vim.log.levels.WARN then warned = true end
      end

      with_builtin_backend(function()
        picker.find_backlinks()
      end)

      vim.notify = orig_notify
      assert.is_true(warned)
    end)
  end)
end)
