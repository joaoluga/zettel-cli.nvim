local runner = require('zettel-cli.runner')

describe('runner', function()
  describe('make_file_reader_script', function()
    it('creates an executable shell script when servername is available', function()
      -- v:servername may be empty in a headless test session; skip gracefully.
      local path = runner.make_file_reader_script()
      if path == nil then
        pending('v:servername empty in headless mode — skipping file-reader test')
        return
      end

      assert.truthy(path:match('%.sh$'), 'script should have .sh extension')

      local f = io.open(path, 'r')
      assert.is_not_nil(f, 'script file should exist')
      local content = f:read('*a')
      f:close()

      assert.truthy(content:match('^#!/bin/sh'), 'should start with shebang')
      assert.truthy(content:match('nvim'), 'should invoke nvim')
      assert.truthy(content:match('%-%-%s*server'), 'should use --server flag')

      os.remove(path)
    end)
  end)

  describe('run', function()
    it('passes no_file_reader=true without injecting --file-reader', function()
      local captured_cmd = nil

      -- Stub vim.system to capture the command
      local original_system = vim.system
      vim.system = function(cmd, opts, cb)
        captured_cmd = vim.deepcopy(cmd)
        -- Fake an immediate zero exit
        if cb then
          cb({ code = 0, stdout = '', stderr = '' })
        end
        return {}
      end

      runner.run({ 'new', '--dry-run', 'Test' }, { no_file_reader = true })

      vim.system = original_system

      assert.is_not_nil(captured_cmd)
      assert.are.equal('zettel-cli', captured_cmd[1])
      assert.are.equal('new',        captured_cmd[2])
      assert.are.equal('--dry-run',  captured_cmd[3])
      assert.are.equal('Test',       captured_cmd[4])
      -- No --file-reader should appear
      for _, v in ipairs(captured_cmd) do
        assert.are_not.equal('--file-reader', v)
      end
    end)

    it('calls on_exit with exit code and stdout', function()
      local got_code, got_out

      local original_system = vim.system
      vim.system = function(cmd, opts, cb)
        -- Simulate stdout data then exit
        if opts.stdout then opts.stdout(nil, 'hello output') end
        if cb then cb({ code = 0, stdout = '', stderr = '' }) end
        return {}
      end

      -- vim.schedule is a no-op in tests; call handler synchronously
      local original_schedule = vim.schedule
      vim.schedule = function(fn) fn() end

      runner.run({ 'lucky' }, {
        no_file_reader = true,
        on_exit = function(code, out)
          got_code = code
          got_out  = out
        end,
      })

      vim.system   = original_system
      vim.schedule = original_schedule

      assert.are.equal(0,             got_code)
      assert.are.equal('hello output', got_out)
    end)
  end)
end)
