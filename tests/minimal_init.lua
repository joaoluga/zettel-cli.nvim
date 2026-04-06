-- Minimal Neovim config used by the headless plenary test runner.
-- Adds the plugin root and plenary to runtimepath, then loads plenary.

-- Plugin root (two directories up from this file: tests/ -> repo root)
vim.opt.rtp:prepend(vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':h:h'))

-- Plenary: check lazy.nvim data dir first, then fall back to rtp
local candidates = {
  vim.fn.stdpath('data') .. '/lazy/plenary.nvim',  -- lazy.nvim default
  vim.fn.stdpath('data') .. '/site/pack/packer/start/plenary.nvim',
}

local loaded = false
for _, p in ipairs(candidates) do
  if vim.fn.isdirectory(p) == 1 then
    vim.opt.rtp:append(p)
    loaded = true
    break
  end
end

if not loaded then
  -- Last resort: assume plenary is already on rtp (CI / nix / other)
  vim.cmd('runtime plugin/plenary.vim')
end

require('plenary')
