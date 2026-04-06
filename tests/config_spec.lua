local config = require('zettel-cli.config')

describe('config', function()
  local tmp

  before_each(function()
    config.reload()
    tmp = nil
  end)

  after_each(function()
    if tmp then os.remove(tmp) end
    vim.env.ZETTEL_CLI_CONFIG = nil
    config.reload()
  end)

  it('returns empty tables when config file is missing', function()
    vim.env.ZETTEL_CLI_CONFIG = '/nonexistent/no-such-file.toml'
    local cfg = config.get_config()
    assert.are.same({}, cfg.general)
    assert.are.same({}, cfg.preset)
  end)

  it('parses [general] string values and expands ~', function()
    tmp = vim.fn.tempname() .. '.toml'
    local f = io.open(tmp, 'w')
    f:write('[general]\n')
    f:write('notes_path = "~/notes"\n')
    f:write('file_reader = "nvim"\n')
    f:close()

    vim.env.ZETTEL_CLI_CONFIG = tmp
    local cfg = config.get_config()

    assert.are.equal(vim.fn.expand('~') .. '/notes', cfg.general.notes_path)
    assert.are.equal('nvim', cfg.general.file_reader)
  end)

  it('parses [preset.name] sections', function()
    tmp = vim.fn.tempname() .. '.toml'
    local f = io.open(tmp, 'w')
    f:write('[preset.daily]\n')
    f:write('template_path = "~/.config/zettel-cli/templates/daily.md"\n')
    f:write('target_path = "~/notes/daily"\n')
    f:write('default_title = "{{ date }}"\n')
    f:close()

    vim.env.ZETTEL_CLI_CONFIG = tmp
    local cfg = config.get_config()

    assert.is_not_nil(cfg.preset.daily)
    assert.are.equal(vim.fn.expand('~') .. '/notes/daily', cfg.preset.daily.target_path)
  end)

  it('skips comments and blank lines', function()
    tmp = vim.fn.tempname() .. '.toml'
    local f = io.open(tmp, 'w')
    f:write('# This is a comment\n\n')
    f:write('[general]\n')
    f:write('# another comment\n')
    f:write('notes_path = "~/notes"\n')
    f:close()

    vim.env.ZETTEL_CLI_CONFIG = tmp
    local cfg = config.get_config()
    assert.are.equal(vim.fn.expand('~') .. '/notes', cfg.general.notes_path)
  end)

  it('caches results across calls', function()
    vim.env.ZETTEL_CLI_CONFIG = '/nonexistent/config.toml'
    local c1 = config.get_config()
    local c2 = config.get_config()
    assert.are.equal(c1, c2)  -- same table reference
  end)

  it('reload() clears the cache', function()
    vim.env.ZETTEL_CLI_CONFIG = '/nonexistent/config.toml'
    local c1 = config.get_config()
    config.reload()
    local c2 = config.get_config()
    assert.are_not.equal(c1, c2)
  end)

  it('notes_path() falls back to cwd when config has no notes_path', function()
    vim.env.ZETTEL_CLI_CONFIG = '/nonexistent/config.toml'
    local np = config.notes_path()
    assert.are.equal(vim.fn.getcwd(), np)
  end)
end)
