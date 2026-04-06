--- [[wikilink]] autocomplete for markdown buffers.
-- Triggers when the user types `[[` and offers note names from
-- `zettel-cli search --by-filename`.  Uses nvim-cmp when available,
-- falls back to vim.fn.complete() via TextChangedI.
--
-- Cache: note list is fetched once per session (or after M.invalidate()).

local M = {}

local runner = require('zettel-cli.runner')
local config = require('zettel-cli.config')

-- ─── Cache ───────────────────────────────────────────────────────────────────

local _cache = nil   -- string[] of full file paths, or nil when stale

local function get_notes()
  if not _cache then
    local root = config.notes_path()
    _cache = runner.search({ '--by-filename', '--path', root })
  end
  return _cache
end

--- Invalidate the note list cache (call after creating a new note).
function M.invalidate()
  _cache = nil
end

-- ─── Matching ────────────────────────────────────────────────────────────────

--- Return stems (filename without extension) whose name contains `query`
-- (case-insensitive substring match).
local function matching_stems(query)
  local q    = query:lower()
  local hits = {}
  for _, path in ipairs(get_notes()) do
    local stem = vim.fn.fnamemodify(path, ':t:r')
    if stem:lower():find(q, 1, true) then
      table.insert(hits, stem)
    end
  end
  return hits
end

-- ─── Smart ]] insertion ───────────────────────────────────────────────────────

--- Return the text that should follow the inserted stem.
-- Appends `]]` only when the two characters after the cursor are not already `]]`.
local function closing_suffix()
  local line = vim.api.nvim_get_current_line()
  local col  = vim.api.nvim_win_get_cursor(0)[2]  -- 0-indexed byte offset
  local next2 = line:sub(col + 1, col + 2)
  return next2 == ']]' and '' or ']]'
end

-- ─── Backend detection ───────────────────────────────────────────────────────

local function has_cmp()
  return package.loaded['cmp'] ~= nil or (pcall(require, 'cmp'))
end

-- ─── nvim-cmp source ─────────────────────────────────────────────────────────

local cmp_source = {}

function cmp_source:is_available()
  local ft = vim.bo.filetype
  return ft == 'markdown' or ft == 'md'
end

function cmp_source:get_trigger_characters()
  return { '[' }
end

function cmp_source:get_debug_name()
  return 'zettel-wikilink'
end

--- Tell cmp which characters form a keyword so that note names containing
-- hyphens, underscores, and dots are treated as a single token.
-- This aligns the "keyword" cmp extracts with the `open` we capture via regex,
-- preventing cmp from splitting `my-note` into separate tokens.
function cmp_source:get_keyword_pattern()
  return [[\%(\w\|-\|_\|\.\)\+]]
end

function cmp_source:complete(params, callback)
  -- Only trigger inside `[[…`
  local line_before = params.context.cursor_before_line
  local open = line_before:match('%[%[(.*)$')
  if not open then
    callback({ items = {}, isIncomplete = false })
    return
  end

  local stems = matching_stems(open)
  local items  = {}
  for _, stem in ipairs(stems) do
    table.insert(items, {
      label      = stem,
      insertText = stem,
      -- filterText = open ensures cmp's keyword filter sees an exact match
      -- for all items we already filtered ourselves (substring match).
      filterText = open,
      kind       = require('cmp').lsp.CompletionItemKind.File,
    })
  end

  -- isIncomplete=true forces cmp to re-invoke complete() on every keystroke
  -- so our substring filter always runs against the latest query.
  callback({ items = items, isIncomplete = true })
end

function cmp_source:execute(item, callback)
  -- After nvim-cmp inserts the stem, append ]] if not already present.
  local suffix = closing_suffix()
  if suffix ~= '' then
    local row, col = unpack(vim.api.nvim_win_get_cursor(0))
    local line     = vim.api.nvim_get_current_line()
    vim.api.nvim_buf_set_lines(0, row - 1, row, false, {
      line:sub(1, col) .. ']]' .. line:sub(col + 1),
    })
    vim.api.nvim_win_set_cursor(0, { row, col + 2 })
  end
  callback()
end

-- ─── vim.fn.complete() fallback ──────────────────────────────────────────────

local function builtin_complete()
  local line = vim.api.nvim_get_current_line()
  local col  = vim.api.nvim_win_get_cursor(0)[2]  -- 0-indexed
  local before = line:sub(1, col)
  local open   = before:match('%[%[(.*)$')
  if not open then return end

  local stems  = matching_stems(open)
  if #stems == 0 then return end

  local suffix  = closing_suffix()
  local startcol = col - #open  -- 1-indexed position passed to complete()
  local items    = {}
  for _, stem in ipairs(stems) do
    table.insert(items, {
      word = stem .. suffix,
      abbr = stem,
      menu = '[zettel]',
      icase = 1,
    })
  end

  vim.fn.complete(startcol + 1, items)
end

-- ─── Setup ───────────────────────────────────────────────────────────────────

--- Register the autocomplete backend.
-- Called once from init.lua when completion = true.
function M.setup()
  if has_cmp() then
    local cmp = require('cmp')
    cmp.register_source('zettel_wikilink', cmp_source)
    -- Append source to existing markdown sources so user config is preserved.
    cmp.setup.filetype('markdown', {
      sources = cmp.config.sources(
        cmp.get_config().sources or {},
        { { name = 'zettel_wikilink' } }
      ),
    })
  else
    -- Fallback: fire vim.fn.complete() on every InsertCharPre that might be
    -- inside a wikilink.
    vim.api.nvim_create_autocmd('TextChangedI', {
      group   = vim.api.nvim_create_augroup('ZettelComplete', { clear = true }),
      pattern = { '*.md', '*.markdown' },
      callback = function()
        local line   = vim.api.nvim_get_current_line()
        local col    = vim.api.nvim_win_get_cursor(0)[2]
        local before = line:sub(1, col)
        if before:match('%[%[') then
          builtin_complete()
        end
      end,
    })
  end
end

return M
