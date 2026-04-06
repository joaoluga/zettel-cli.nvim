--- Wikilink navigation for markdown files.
-- Overrides gf in markdown buffers so that pressing it on [[note-name]]
-- opens the referenced note in the current Neovim instance.
-- Falls back to Vim's built-in gf behaviour when the cursor is not on a wikilink.

local M = {}

local config = require('zettel-cli.config')

-- ─── Helpers ─────────────────────────────────────────────────────────────────

--- Convert a wikilink title to the slug zettel-cli would use as a filename.
-- Mirrors zettel-cli's slugify logic: lowercase, spaces → hyphens, strip
-- characters that are not alphanumeric or hyphens.
local function slugify(s)
  s = s:lower()
  s = s:gsub('%s+', '-')
  s = s:gsub('[^%w%-]', '')
  s = s:gsub('%-+', '-')
  s = s:gsub('^%-+', ''):gsub('%-+$', '')
  return s
end

--- Search notes_path for a .md file whose stem matches `text` (exact first,
-- then slugified). Returns the full path, or nil if not found.
local function resolve(text)
  local root = config.notes_path()

  local function glob(stem)
    local matches = vim.fn.globpath(root, '**/' .. stem .. '.md', false, true)
    return #matches > 0 and matches[1] or nil
  end

  return glob(text) or glob(slugify(text))
end

--- Return the [[wikilink]] text under the cursor, or nil if not on one.
local function wikilink_under_cursor()
  local line = vim.api.nvim_get_current_line()
  local col  = vim.api.nvim_win_get_cursor(0)[2] + 1  -- 1-indexed

  local pos = 1
  while true do
    local s, e, text = line:find('%[%[(.-)%]%]', pos)
    if not s then break end
    if col >= s and col <= e then return text end
    pos = e + 1
  end
  return nil
end

-- ─── Public ──────────────────────────────────────────────────────────────────

--- Follow the wikilink under the cursor.
-- If the cursor is not on a [[wikilink]], falls back to gf.
function M.follow()
  local text = wikilink_under_cursor()
  if not text then
    -- Not on a wikilink — delegate to Vim's built-in gf
    vim.cmd('normal! gf')
    return
  end

  local path = resolve(text)
  if path then
    vim.cmd('edit ' .. vim.fn.fnameescape(path))
  else
    -- Capture originating location before the prompt may change focus.
    local orig_buf  = vim.api.nvim_get_current_buf()
    local orig_lnum = vim.api.nvim_win_get_cursor(0)[1] - 1  -- 0-indexed

    -- Note doesn't exist yet — prompt to create it, pre-filled with the link text.
    require('zettel-cli.ui').prompt_title(function(title)
      require('zettel-cli.commands').new(title)

      -- Rewrite [[original text]] → [[slug]] so the link is Obsidian-compatible.
      local slug = slugify(title)
      if slug ~= text and vim.api.nvim_buf_is_valid(orig_buf) then
        local lines = vim.api.nvim_buf_get_lines(orig_buf, orig_lnum, orig_lnum + 1, false)
        if lines[1] then
          local new_line = lines[1]:gsub('%[%[' .. vim.pesc(text) .. '%]%]', '[[' .. slug .. ']]', 1)
          if new_line ~= lines[1] then
            vim.api.nvim_buf_set_lines(orig_buf, orig_lnum, orig_lnum + 1, false, { new_line })
          end
        end
      end
    end, text)
  end
end

--- Set up wikilink navigation for every markdown buffer.
-- Called once from setup(); attaches via a FileType autocmd so it applies to
-- both buffers that exist at startup and ones opened later.
function M.setup()
  vim.api.nvim_create_autocmd('FileType', {
    pattern  = 'markdown',
    group    = vim.api.nvim_create_augroup('ZettelCliWikilink', { clear = true }),
    callback = function()
      -- gf: follow file / wikilink under cursor
      vim.keymap.set('n', 'gf', M.follow, {
        buffer = true,
        silent = true,
        desc   = 'Follow wikilink (or file) under cursor',
      })
    end,
  })
end

return M
