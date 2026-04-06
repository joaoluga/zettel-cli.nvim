--- Builds and executes zettel-cli shell commands.
-- Always injects --file-reader so created/selected files open in the current
-- Neovim instance rather than spawning a second nvim process.

local M = {}

-- ─── File-reader script ──────────────────────────────────────────────────────

--- Create a temporary shell script that opens its first argument in the
-- current Neovim instance via `nvim --server ADDR --remote`.
-- Returns the script path, or nil when v:servername is unavailable.
function M.make_file_reader_script()
  local servername = vim.v.servername
  if not servername or servername == '' then
    vim.notify(
      '[zettel-cli] v:servername is empty; the note will not auto-open in Neovim',
      vim.log.levels.WARN
    )
    return nil
  end

  local path = vim.fn.tempname() .. '.sh'
  local f = io.open(path, 'w')
  if not f then
    vim.notify('[zettel-cli] could not create file-reader wrapper at ' .. path, vim.log.levels.ERROR)
    return nil
  end

  f:write('#!/bin/sh\n')
  -- shellescape wraps the address in single quotes, safe for the script body.
  f:write(string.format('nvim --server %s --remote "$1"\n', vim.fn.shellescape(servername)))
  f:close()
  vim.fn.setfperm(path, 'rwxr-xr-x')
  return path
end

-- ─── Command runner ──────────────────────────────────────────────────────────

--- Run a zettel-cli subcommand asynchronously.
--
-- @param args  list  CLI arguments after 'zettel-cli', e.g. {'new', 'My Title'}
-- @param opts  table
--   no_file_reader  boolean          Skip injecting --file-reader (use for --dry-run).
--   on_exit         fn(code, stdout) Called (vim.schedule'd) when the process exits.
function M.run(args, opts)
  opts = opts or {}

  local cmd    = vim.list_extend({ 'zettel-cli' }, vim.deepcopy(args))
  local script = nil

  if not opts.no_file_reader then
    script = M.make_file_reader_script()
    if script then
      vim.list_extend(cmd, { '--file-reader', script })
    end
  end

  local stdout_chunks = {}

  vim.system(cmd, {
    text = true,
    stdout = function(_, data)
      if data then table.insert(stdout_chunks, data) end
    end,
    stderr = function(_, data)
      if data and data ~= '' then
        vim.schedule(function()
          vim.notify('[zettel-cli] ' .. vim.trim(data), vim.log.levels.ERROR)
        end)
      end
    end,
  }, function(result)
    if script then os.remove(script) end

    vim.schedule(function()
      if result.code ~= 0 then
        vim.notify(
          '[zettel-cli] command failed (exit ' .. result.code .. ')',
          vim.log.levels.ERROR
        )
      end
      if opts.on_exit then
        opts.on_exit(result.code, table.concat(stdout_chunks))
      end
    end)
  end)
end

-- ─── Search runner ───────────────────────────────────────────────────────────

--- Run `zettel-cli search` synchronously and return the output as a list of lines.
-- No --file-reader is injected; search is a pure data command.
--
-- @param args  list  Arguments after 'zettel-cli search', e.g. {'--by-tag', '--path', root}
-- @return string[]   Lines of stdout (empty list on error).
function M.search(args)
  local cmd   = vim.list_extend({ 'zettel-cli', 'search' }, vim.deepcopy(args))
  local lines = vim.fn.systemlist(cmd)
  if vim.v.shell_error ~= 0 then
    vim.notify('[zettel-cli] search failed', vim.log.levels.ERROR)
    return {}
  end
  return lines
end

return M
