-- nvim --clean --headless --cmd 'set rtp+=.' -l tests/run.lua
local PORT = '8791'
vim.opt.runtimepath:append('.')
vim.cmd.runtime('plugin/automatio.lua')
local server = vim.system({ 'python3', 'tests/stand_in.py', PORT })
local automatio = require('automatio')
local said = {}
---@diagnostic disable-next-line: duplicate-set-field
vim.notify = function(message)
  said[#said + 1] = message
end

local function until_true(what, check)
  assert(vim.wait(8000, check, 20), 'did not happen: ' .. what .. '\nmessages: ' .. vim.inspect(said))
end
local function was_said(part)
  return vim.iter(said):any(function(message)
    return message:find(part, 1, true) ~= nil
  end)
end
local function buffer_with(part)
  return vim.iter(vim.api.nvim_list_bufs()):find(function(buffer)
    return table.concat(vim.api.nvim_buf_get_lines(buffer, 0, -1, false), '\n'):find(part, 1, true) ~= nil
  end)
end

local tests = {
  {
    'a task with lines of a file, after a refused first try',
    function()
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'one "quoted" \\n \t tab', '```', 'three ü 日本', 'not sent' })
      vim.bo.filetype = 'lua'
      local window = vim.api.nvim_get_current_win()
      vim.cmd('1,3Automatio ask Explain "this" \\ now')
      until_true('the status', function()
        return automatio.status() == 'Automatio: 1 working'
      end)
      until_true('the result', function()
        return buffer_with('The goal was:') ~= nil
      end)
      local text = table.concat(vim.api.nvim_buf_get_lines(buffer_with('The goal was:'), 0, -1, false), '\n')
      local sent =
        'Explain "this" \\ now\n\nThe text this is about:\n\n````lua\none "quoted" \\n \t tab\n```\nthree ü 日本\n````'
      assert(text:find(sent, 1, true), text)
      assert(not text:find('not sent', 1, true))
      assert(vim.api.nvim_get_current_win() == window, 'the cursor moved')
      assert(#vim.api.nvim_list_wins() == 2, 'the result has no window')
      assert(automatio.status() == '')
      vim.cmd.only()
    end,
  },
  {
    'a task without words asks for them',
    function()
      ---@diagnostic disable-next-line: duplicate-set-field
      vim.ui.input = function(_, done)
        done('typed later')
      end
      vim.cmd('Automatio ask')
      until_true('the result', function()
        return buffer_with('# typed later') ~= nil
      end)
      vim.cmd.only()
    end,
  },
  {
    'the task list opens an old result',
    function()
      ---@diagnostic disable-next-line: duplicate-set-field
      vim.ui.select = function(items, options, done)
        assert(options.format_item(items[1]) == 'An old task (done)')
        done(items[1])
      end
      vim.cmd('Automatio tasks')
      until_true('the old result', function()
        return buffer_with('The old result') == vim.api.nvim_get_current_buf()
      end)
      vim.cmd.only()
    end,
  },
  {
    'search and read',
    function()
      vim.cmd('Automatio search standing desks | under 300')
      until_true('the results', function()
        return buffer_with('standing desks | under 300\n\n## Desks\n\n<https://example.com/desks>') ~= nil
      end)
      vim.cmd('Automatio read example.com/a?b=c#d')
      until_true('the page', function()
        return buffer_with('# Example\n\n<https://example.com/a?b=c#d>\n\nSome text') ~= nil
      end)
      vim.cmd('Automatio read example.com/long')
      until_true('the long page', function()
        return was_said('too long to be handed over whole')
      end)
    end,
  },
  {
    'refusals are told in words',
    function()
      automatio.setup({ api_key = { 'printf', 'bad-key' } })
      vim.cmd('Automatio tasks')
      until_true('the refusal', function()
        return was_said('Invalid API key. Make a new one.')
      end)
      automatio.setup({ api_key = function() end })
      vim.cmd('Automatio tasks')
      until_true('the missing key', function()
        return was_said('Set your API key first')
      end)
      automatio.setup({ api_key = 'good-key' })
      automatio.ask(('x'):rep(25001))
      assert(was_said('too long for one task'))
      vim.cmd('Automatio nothing')
      assert(was_said('has no command "nothing"'))
      vim.cmd('Automatio search')
      assert(was_said(':Automatio search needs the words'))
    end,
  },
  {
    'completion and health',
    function()
      assert(vim.deep_equal(vim.fn.getcompletion('Automatio s', 'cmdline'), { 'search' }))
      vim.cmd('checkhealth automatio')
      until_true('the health report', function()
        return buffer_with('Automatio accepts your API key') ~= nil
      end)
    end,
  },
}

automatio.setup({ api_key = 'good-key', base_url = 'http://127.0.0.1:' .. PORT, poll_ms = 60 })
vim.wait(1500, function()
  return vim.system({ 'curl', '-s', 'http://127.0.0.1:' .. PORT }):wait().code == 0
end, 50)
local failed = 0
for _, test in ipairs(tests) do
  local ok, err = xpcall(test[2], debug.traceback)
  failed = failed + (ok and 0 or 1)
  io.write(('%s %s\n%s'):format(ok and 'ok  ' or 'FAIL', test[1], ok and '' or err .. '\n'))
end
server:kill('sigterm')
io.write(('%d of %d passed\n'):format(#tests - failed, #tests))
os.exit(failed == 0 and 0 or 1)
