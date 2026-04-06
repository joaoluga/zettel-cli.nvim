--- Parses ~/.config/zettel-cli/config.toml and exposes the result.
-- Respects $ZETTEL_CLI_CONFIG for a custom config path.
-- Results are cached for the session; call reload() to invalidate.

local M = {}

local _cache = nil

-- ─── Path expansion ──────────────────────────────────────────────────────────

local function expand_path(s)
  if type(s) ~= 'string' then return s end
  s = s:gsub('^~', vim.fn.expand('~'))
  s = s:gsub('%$%{([^}]+)%}', function(v) return os.getenv(v) or ('${' .. v .. '}') end)
  s = s:gsub('%$([%w_]+)',     function(v) return os.getenv(v) or ('$'  .. v)        end)
  return s
end

-- ─── Minimal TOML parser ─────────────────────────────────────────────────────
-- Handles the subset used by zettel-cli:
--   [section] and [section.sub] headers
--   key = "string value"
--   key = ["array", "of", "strings"]
--   # comments and blank lines

local function parse_string_array(body)
  local arr = {}
  -- Quoted items: "foo" or 'foo'
  for item in body:gmatch('"([^"]*)"') do table.insert(arr, item) end
  if #arr == 0 then
    for item in body:gmatch("'([^']*)'") do table.insert(arr, item) end
  end
  return arr
end

local function parse_toml(content)
  local result  = { general = {}, preset = {} }
  local section = nil
  local preset  = nil

  -- Ensure trailing newline so last line is captured
  for line in (content .. '\n'):gmatch('([^\n]*)\n') do
    line = line:match('^(.-)%s*$')  -- rtrim

    if line == '' or line:sub(1, 1) == '#' then
      -- blank / comment

    elseif line:match('^%[preset%.([^%]]+)%]') then
      preset  = line:match('^%[preset%.([^%]]+)%]')
      section = 'preset'
      result.preset[preset] = result.preset[preset] or {}

    elseif line:match('^%[([^%]]+)%]') then
      section = line:match('^%[([^%]]+)%]')
      preset  = nil
      result[section] = result[section] or {}

    else
      local key, val = line:match('^([%w_]+)%s*=%s*(.+)$')
      if key and val then
        local parsed

        -- "string"
        local str = val:match('^"(.*)"$')
        if str then
          parsed = expand_path(str)
        end

        -- ["array"]
        if not parsed then
          local arr_body = val:match('^%[(.-)%]$')
          if arr_body then
            parsed = parse_string_array(arr_body)
          end
        end

        -- bare value (numbers, booleans)
        if parsed == nil then
          parsed = val
        end

        if section == 'preset' and preset then
          result.preset[preset][key] = parsed
        elseif section then
          result[section][key] = parsed
        end
      end
    end
  end

  return result
end

-- ─── Public API ──────────────────────────────────────────────────────────────

--- Return the parsed config table (cached after first call).
-- Shape: { general = { notes_path, file_reader, ... }, preset = { name = {...} } }
function M.get_config()
  if _cache then return _cache end

  local path = os.getenv('ZETTEL_CLI_CONFIG')
    or (vim.fn.expand('~') .. '/.config/zettel-cli/config.toml')

  local f = io.open(path, 'r')
  if not f then
    _cache = { general = {}, preset = {} }
    return _cache
  end

  local content = f:read('*a')
  f:close()
  _cache = parse_toml(content)
  return _cache
end

--- Invalidate the config cache so the next get_config() re-reads from disk.
function M.reload()
  _cache = nil
end

--- Return the notes root directory, falling back to cwd.
function M.notes_path()
  local cfg = M.get_config()
  return (cfg.general and cfg.general.notes_path) or vim.fn.getcwd()
end

return M
